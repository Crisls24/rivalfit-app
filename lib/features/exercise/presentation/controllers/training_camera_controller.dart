import 'dart:async';
import 'dart:developer';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../../domain/models/posture_readiness.dart';
import '../../domain/models/squat_observation.dart';
import '../../domain/models/training_observation.dart';
import '../../domain/models/training_session.dart';
import '../../domain/services/push_up_counter.dart';
import '../../domain/services/core_counter.dart';
import '../../domain/services/pose_log.dart';

enum TrainingCameraStatus {
  idle,
  loading,
  ready,
  denied,
  restricted,
  error,
  unsupported,
}

/// Android-only stream. At most one frame is processed at a time, without
/// recording files, audio or sending images over the network.
class TrainingCameraController extends ChangeNotifier {
  TrainingCameraController({
    this.onObservation,
    this.repInProgress,
    this.movement = TrainingMovement.squat,
  });

  final ValueChanged<TrainingObservation>? onObservation;
  final TrainingMovement movement;

  /// Kept after the camera closes, so it can be shared from the result.
  late final poseLog = PoseLog(movement: movement.name);

  /// While it returns true, the measured side of the body does not change.
  final bool Function()? repInProgress;

  /// Time between two frames that reach the counters, as each one was
  /// calibrated. The skeleton is updated with every processed frame.
  Duration get _sampleInterval => switch (movement) {
    TrainingMovement.squat ||
    TrainingMovement.crunch => const Duration(milliseconds: 60),
    _ => const Duration(milliseconds: 90),
  };

  /// Without a limit, one unanswered frame would freeze the skeleton for good.
  static const _detectionLimit = Duration(seconds: 4);

  /// The Android plugin frees the image buffers on dispose even if its own
  /// thread is still converting the last frame, which closes the whole app.
  /// Once the stream stops, this lets that frame finish.
  static const _streamDrain = Duration(milliseconds: 600);
  final _gate = PostureReadinessGate();
  final _pushUpGate = PushUpPoseGate();
  final _coreGate = CorePoseGate();
  final _clock = Stopwatch()..start();
  final _poseFrame = ValueNotifier<Map<PoseLandmarkType, BodyPoint>>(const {});
  CameraController? _camera;
  PoseDetector? _detector;
  Future<void> _operations = Future.value();
  Future<void>? _processing;
  bool _closed = false;
  bool _wanted = false;
  Timer? _watchdog;
  Duration? _lastSample;
  Duration _lastResult = Duration.zero;

  /// A slow frame may be older than the loss reported while it was processed.
  Duration _lastLoss = Duration.zero;
  TrainingCameraStatus _status = TrainingCameraStatus.idle;
  PostureReadiness _readiness = const PostureReadiness(
    false,
    false,
    'Colócate frente a la cámara con todo el cuerpo visible.',
  );
  String? _error;

  CameraController? get camera => _camera;
  TrainingCameraStatus get status => _status;
  PostureReadiness get readiness => _readiness;
  String? get error => _error;
  ValueListenable<Map<PoseLandmarkType, BodyPoint>> get poseFrame => _poseFrame;

  static const _loggedLandmarks = [
    PoseLandmarkType.nose,
    PoseLandmarkType.leftShoulder,
    PoseLandmarkType.leftElbow,
    PoseLandmarkType.leftWrist,
    PoseLandmarkType.leftHip,
    PoseLandmarkType.leftKnee,
    PoseLandmarkType.leftAnkle,
    PoseLandmarkType.rightShoulder,
    PoseLandmarkType.rightElbow,
    PoseLandmarkType.rightWrist,
    PoseLandmarkType.rightHip,
    PoseLandmarkType.rightKnee,
    PoseLandmarkType.rightAnkle,
  ];

  void _log(
    TrainingObservation observation,
    double aspectRatio,
    Duration detection,
  ) {
    if (!poseLogEnabled) return;
    poseLog.add(
      timestamp: observation.timestamp,
      aspectRatio: aspectRatio,
      detection: detection,
      landmarks: {
        for (final type in _loggedLandmarks) type.name: ?_poseFrame.value[type],
      },
      readiness: observation.readiness,
      repInProgress: repInProgress?.call() ?? false,
    );
  }

  Future<void> activate() {
    if (_closed) return Future.value();
    _wanted = true;
    return _enqueue(_open);
  }

  Future<void> deactivate() {
    _wanted = false;
    return _enqueue(_release);
  }

  Future<void> _enqueue(Future<void> Function() operation) {
    _operations = _operations.then((_) => operation()).catchError((Object e) {
      if (!_closed) {
        _status = TrainingCameraStatus.error;
        _error = 'No se pudo preparar la cámara. Inténtalo de nuevo.';
        _emit();
      }
    });
    return _operations;
  }

  void _emit() {
    if (!_closed) notifyListeners();
  }

  /// The base model tends to lose a person who lies down and rises quickly, so
  /// crunches use the accurate one.
  PoseDetector _createDetector() => PoseDetector(
    options: PoseDetectorOptions(
      mode: PoseDetectionMode.stream,
      model: movement == TrainingMovement.crunch
          ? PoseDetectionModel.accurate
          : PoseDetectionModel.base,
    ),
  );

  Future<void> _open() async {
    if (_closed || !_wanted || _camera != null) return;
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      _status = TrainingCameraStatus.unsupported;
      _emit();
      return;
    }
    _status = TrainingCameraStatus.loading;
    _error = null;
    _emit();
    CameraController? candidate;
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('NoCamera', 'No camera');
      final description = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );
      candidate = CameraController(
        description,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.nv21,
      );
      await candidate.initialize();
      await candidate.lockCaptureOrientation(DeviceOrientation.portraitUp);
      if (_closed || !_wanted) {
        await candidate.dispose();
        return;
      }
      _camera = candidate;
      _detector = _createDetector();
      _resetPoseGate();
      _lastResult = _clock.elapsed;
      await candidate.startImageStream(_onImage);
      _status = TrainingCameraStatus.ready;
      _watchdog = Timer.periodic(const Duration(milliseconds: 500), (_) {
        if (_clock.elapsed - _lastResult > const Duration(seconds: 1)) {
          _reportTrackingLoss(
            const PostureReadiness(
              false,
              false,
              'No vemos tu postura. Vuelve a colocarte frente a la cámara.',
            ),
          );
          _resetPoseGate();
        }
      });
      _emit();
    } on CameraException catch (e) {
      if (_camera == null) await candidate?.dispose();
      await _release();
      _status = switch (e.code) {
        'CameraAccessDenied' ||
        'CameraAccessDeniedWithoutPrompt' => TrainingCameraStatus.denied,
        'CameraAccessRestricted' => TrainingCameraStatus.restricted,
        _ => TrainingCameraStatus.error,
      };
      _error = _status == TrainingCameraStatus.denied
          ? 'Permite el acceso a la cámara para preparar tu entrenamiento.'
          : 'No se pudo abrir la cámara. Cierra otras apps que puedan estar usándola.';
      _emit();
    } catch (_) {
      if (_camera == null) await candidate?.dispose();
      await _release();
      _status = TrainingCameraStatus.error;
      _error =
          'No se pudo iniciar la detección de postura. Inténtalo de nuevo.';
      _emit();
    }
  }

  void _onImage(CameraImage image) {
    if (_closed || !_wanted || _processing != null) return;
    final timing = kProfileMode
        ? (TimelineTask()..start('${movement.name} pose'))
        : null;
    _processing = _process(image).whenComplete(() {
      timing?.finish();
      _processing = null;
    });
  }

  Future<void> _process(CameraImage image) async {
    final controller = _camera;
    final detector = _detector;
    if (controller == null || detector == null) return;
    final captured = _clock.elapsed;
    try {
      const orientations = {
        DeviceOrientation.portraitUp: 0,
        DeviceOrientation.landscapeLeft: 90,
        DeviceOrientation.portraitDown: 180,
        DeviceOrientation.landscapeRight: 270,
      };
      final orientation =
          controller.value.lockedCaptureOrientation ??
          controller.value.deviceOrientation;
      final deviceRotation = orientations[orientation]!;
      final description = controller.description;
      final degrees = description.lensDirection == CameraLensDirection.front
          ? (description.sensorOrientation + deviceRotation) % 360
          : (description.sensorOrientation - deviceRotation + 360) % 360;
      final rotation = InputImageRotationValue.fromRawValue(degrees);
      final format = InputImageFormatValue.fromRawValue(image.format.raw);
      if (rotation == null ||
          format == null ||
          format != InputImageFormat.nv21 ||
          image.planes.length != 1) {
        throw StateError('Unsupported camera image format');
      }
      final poses = await detector
          .processImage(
            InputImage.fromBytes(
              bytes: image.planes.first.bytes,
              metadata: InputImageMetadata(
                size: Size(image.width.toDouble(), image.height.toDouble()),
                rotation: rotation,
                format: format,
                bytesPerRow: image.planes.first.bytesPerRow,
              ),
            ),
          )
          .timeout(_detectionLimit);
      if (_closed || !_wanted || controller != _camera) return;
      _lastResult = _clock.elapsed;
      final last = _lastSample;
      final sampled = last == null || captured - last >= _sampleInterval;
      if (sampled) {
        _lastSample = captured;
      } else if (poses.length != 1) {
        return;
      }
      // The other movements tolerate a short gap, so their gate must see the
      // empty frame instead of starting over.
      if (poses.length != 1 && movement == TrainingMovement.squat) {
        _resetPoseGate();
        _reportTrackingLoss(
          const PostureReadiness(
            false,
            false,
            'Colócate con el cuerpo completo dentro de la cámara.',
          ),
        );
        return;
      }
      // Landmarks use the input image coordinate system. Normalize with its
      // rotated dimensions so edge checks match the portrait camera feed.
      final sideways =
          rotation == InputImageRotation.rotation90deg ||
          rotation == InputImageRotation.rotation270deg;
      final width = (sideways ? image.height : image.width).toDouble();
      final height = (sideways ? image.width : image.height).toDouble();
      final landmarks = {
        if (poses.length == 1)
          for (final p in poses.single.landmarks.values)
            p.type: BodyPoint(
              p.x / width,
              p.y / height,
              p.likelihood,
              p.z / width,
            ),
      };
      _poseFrame.value = Map.unmodifiable(landmarks);
      if (!sampled) return;
      List<BodyPoint> points(List<PoseLandmarkType> types) => [
        for (final type in types) ?landmarks[type],
      ];
      // When the image was taken, not when the detector answered: its delay
      // varies and would distort how long each position was held.
      final timestamp = captured > _lastLoss ? captured : _lastLoss;
      final aspectRatio = width / height;
      if (movement == TrainingMovement.crunch ||
          movement == TrainingMovement.plank) {
        final plank = movement == TrainingMovement.plank;
        final observation = _coreGate.evaluate(
          left: points([
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.leftAnkle,
            if (plank) PoseLandmarkType.leftElbow,
          ]),
          right: points([
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.rightKnee,
            PoseLandmarkType.rightAnkle,
            if (plank) PoseLandmarkType.rightElbow,
          ]),
          timestamp: timestamp,
          aspectRatio: aspectRatio,
          plank: plank,
          repInProgress: repInProgress?.call() ?? false,
        );
        onObservation?.call(observation);
        _log(observation, aspectRatio, _lastResult - captured);
        _update(observation.readiness);
        return;
      }
      if (movement == TrainingMovement.pushUp) {
        final observation = _pushUpGate.evaluate(
          left: points([
            PoseLandmarkType.leftShoulder,
            PoseLandmarkType.leftElbow,
            PoseLandmarkType.leftWrist,
            PoseLandmarkType.leftHip,
            PoseLandmarkType.leftKnee,
            PoseLandmarkType.leftAnkle,
          ]),
          right: points([
            PoseLandmarkType.rightShoulder,
            PoseLandmarkType.rightElbow,
            PoseLandmarkType.rightWrist,
            PoseLandmarkType.rightHip,
            PoseLandmarkType.rightKnee,
            PoseLandmarkType.rightAnkle,
          ]),
          timestamp: timestamp,
          aspectRatio: aspectRatio,
          repInProgress: repInProgress?.call() ?? false,
        );
        onObservation?.call(observation);
        _log(observation, aspectRatio, _lastResult - captured);
        _update(observation.readiness);
        return;
      }
      final leftLeg = points([
        PoseLandmarkType.leftHip,
        PoseLandmarkType.leftKnee,
        PoseLandmarkType.leftAnkle,
      ]);
      final rightLeg = points([
        PoseLandmarkType.rightHip,
        PoseLandmarkType.rightKnee,
        PoseLandmarkType.rightAnkle,
      ]);
      final readiness = _gate.evaluate(
        leftLeg: leftLeg,
        rightLeg: rightLeg,
        shoulders: points([
          PoseLandmarkType.leftShoulder,
          PoseLandmarkType.rightShoulder,
        ]),
        timestamp: timestamp,
        aspectRatio: aspectRatio,
      );
      // Every processed frame reaches the counter, even when the instruction
      // has not changed. UI listeners remain limited to meaningful changes.
      onObservation?.call(
        SquatObservation(
          timestamp: timestamp,
          readiness: readiness,
          leftKneeAngle: jointAngle(leftLeg, aspectRatio),
          rightKneeAngle: jointAngle(rightLeg, aspectRatio),
          hipHeight: readiness.bodyVisible
              ? ((leftLeg[2].y - leftLeg[0].y) +
                        (rightLeg[2].y - rightLeg[0].y)) /
                    2
              : double.nan,
          leftThighRise: readiness.bodyVisible ? _thighRise(leftLeg) : null,
          rightThighRise: readiness.bodyVisible ? _thighRise(rightLeg) : null,
        ),
      );
      _update(readiness);
    } on TimeoutException {
      if (!identical(_detector, detector)) return;
      _detector = _createDetector();
      detector.close().ignore();
    } catch (_) {
      if (!_closed && _wanted) {
        _resetPoseGate();
        _poseFrame.value = const {};
        _update(
          const PostureReadiness(
            false,
            false,
            'No se pudo leer la postura. Reintenta la cámara.',
          ),
        );
        _status = TrainingCameraStatus.error;
        _error = 'La cámara no entregó imágenes compatibles con la detección.';
        _emit();
        unawaited(deactivate());
      }
    }
  }

  static double _thighRise(List<BodyPoint> leg) =>
      (leg[1].y - leg[0].y) / (leg[2].y - leg[1].y);

  void _reportTrackingLoss(PostureReadiness readiness) {
    _poseFrame.value = const {};
    _lastLoss = _clock.elapsed;
    onObservation?.call(
      TrainingObservation(timestamp: _lastLoss, readiness: readiness),
    );
    _update(readiness);
  }

  void _update(PostureReadiness value) {
    if (_readiness.bodyVisible == value.bodyVisible &&
        _readiness.initialPostureReady == value.initialPostureReady &&
        _readiness.instruction == value.instruction) {
      return;
    }
    _readiness = value;
    _emit();
  }

  void _resetPoseGate() {
    _gate.reset();
    _pushUpGate.reset();
    _coreGate.reset();
  }

  Future<void> _release() async {
    _watchdog?.cancel();
    _watchdog = null;
    _resetPoseGate();
    if (!_closed) _poseFrame.value = const {};
    _readiness = const PostureReadiness(
      false,
      false,
      'Prepara la cámara para continuar.',
    );
    final camera = _camera;
    _camera = null;
    if (camera != null) {
      try {
        if (camera.value.isStreamingImages) {
          await camera.stopImageStream();
          await Future<void>.delayed(_streamDrain);
        }
      } finally {
        await _processing;
        await camera.dispose();
      }
    }
    final detector = _detector;
    _detector = null;
    await detector?.close();
    if (_status == TrainingCameraStatus.ready ||
        _status == TrainingCameraStatus.loading) {
      _status = TrainingCameraStatus.idle;
    }
    _emit();
  }

  @override
  void dispose() {
    _closed = true;
    _wanted = false;
    _clock.stop();
    _watchdog?.cancel();
    _poseFrame.dispose();
    unawaited(_enqueue(_release));
    super.dispose();
  }
}
