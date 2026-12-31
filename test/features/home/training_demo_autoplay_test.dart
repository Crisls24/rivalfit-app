import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/exercise/domain/models/training_session.dart';
import 'package:rivalfit/features/exercise/presentation/widgets/training_setup_guide.dart';
// ignore: depend_on_referenced_packages
import 'package:video_player_platform_interface/video_player_platform_interface.dart';

class _FakePlayer extends VideoPlayerPlatform {
  final calls = <String>[];

  @override
  Future<void> init() async {}

  @override
  Future<int?> createWithOptions(VideoCreationOptions options) async => 1;

  @override
  Stream<VideoEvent> videoEventsFor(int playerId) => Stream.value(
    VideoEvent(
      eventType: VideoEventType.initialized,
      duration: const Duration(seconds: 8),
      size: const Size(90, 160),
    ),
  );

  @override
  Future<void> setMixWithOthers(bool mixWithOthers) async =>
      calls.add('mix $mixWithOthers');

  @override
  Future<void> setLooping(int playerId, bool looping) async =>
      calls.add('loop $looping');

  @override
  Future<void> setVolume(int playerId, double volume) async =>
      calls.add('volume $volume');

  @override
  Future<void> setPlaybackSpeed(int playerId, double speed) async {}

  @override
  Future<void> play(int playerId) async => calls.add('play');

  @override
  Future<void> pause(int playerId) async => calls.add('pause');

  @override
  Future<Duration> getPosition(int playerId) async => Duration.zero;

  @override
  Future<void> dispose(int playerId) async {}

  @override
  Widget buildViewWithOptions(VideoViewOptions options) => const SizedBox();
}

void main() {
  testWidgets('the demo plays by itself in a loop with its voice', (
    tester,
  ) async {
    final previous = VideoPlayerPlatform.instance;
    final player = _FakePlayer();
    VideoPlayerPlatform.instance = player;
    addTearDown(() => VideoPlayerPlatform.instance = previous);

    Widget app({bool audioEnabled = true}) => MaterialApp(
      home: Scaffold(
        body: TrainingSetupGuide(
          audioEnabled: audioEnabled,
          movement: TrainingMovement.pushUp,
          onStart: () {},
        ),
      ),
    );
    await tester.pumpWidget(app());
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    expect(player.calls, contains('mix true'));
    expect(player.calls, contains('loop true'));
    expect(player.calls, contains('play'));
    expect(
      player.calls.lastWhere((call) => call.startsWith('volume')),
      'volume 1.0',
    );

    // The sound button also silences a demo that is already playing.
    await tester.pumpWidget(app(audioEnabled: false));
    await tester.pump();
    expect(player.calls.last, 'volume 0.0');
    expect(find.byTooltip('Pausar demostración'), findsOneWidget);

    // A manual pause is respected when the app returns to the foreground.
    await tester.tap(find.byTooltip('Pausar demostración'));
    await tester.pump();
    player.calls.clear();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    expect(player.calls, isNot(contains('play')));

    await tester.pumpWidget(const SizedBox());
  });
}
