import 'dart:async';

import 'package:video_player/video_player.dart';

import '../../domain/models/training_session.dart';

/// A guide that can be initialized before its widget is mounted.
class TrainingDemo {
  TrainingDemo(this.movement)
    : controller = VideoPlayerController.asset(
        'assets/videos/${switch (movement) {
          TrainingMovement.squat => 'sentadillas.mp4',
          TrainingMovement.pushUp => 'Video_Lagartijas.mp4',
          TrainingMovement.crunch => 'Video_Abdominal.mp4',
          TrainingMovement.plank => 'Video_Plancha.mp4',
        }}',
        // The demo starts by itself, so it must not stop the user's music.
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      ) {
    ready = controller.initialize().then(
      (_) => true,
      onError: (Object _, StackTrace _) => false,
    );
  }

  final TrainingMovement movement;
  final VideoPlayerController controller;
  late final Future<bool> ready;

  void dispose() => unawaited(controller.dispose().catchError((Object _) {}));
}
