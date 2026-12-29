import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/steps/daily_steps.dart';
import 'package:rivalfit/features/home/presentation/widgets/daily_steps_card.dart';

void main() {
  const channel = MethodChannel('rivalfit/daily_steps');
  const control = MethodChannel('rivalfit/cardio');
  const events = MethodChannel('rivalfit/cardio_steps');

  setUp(() {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(control, (_) async => 'denied');
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final methodChannel in [channel, control, events]) {
      messenger.setMockMethodCallHandler(methodChannel, null);
    }
  });

  Future<void> showCard(
    WidgetTester tester, {
    double width = 320,
    double textScale = 1,
  }) async {
    await tester.binding.setSurfaceSize(const Size(320, 600));
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: width,
                child: MediaQuery(
                  data: MediaQueryData(
                    textScaler: TextScaler.linear(textScale),
                  ),
                  child: const SingleChildScrollView(child: DailyStepsCard()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  int? sharedSteps(WidgetTester tester) => ProviderScope.containerOf(
    tester.element(find.byType(DailyStepsCard)),
  ).read(todayStepsProvider)?.steps;

  Future<void> hideCard(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.binding.setSurfaceSize(null);
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('requests access after a tap and rereads steps on resume', (
    tester,
  ) async {
    final calls = <String>[];
    var allowed = false;
    var count = 432;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      if (call.method == 'requestAccess') {
        allowed = true;
        return {'status': 'granted'};
      }
      return allowed
          ? {'status': 'ready', 'steps': count}
          : {'status': 'permission'};
    });

    await showCard(tester, width: 118, textScale: 1.3);
    expect(calls, ['today']);
    final connect = find.widgetWithText(OutlinedButton, 'Conectar pasos');
    expect(connect, findsOneWidget);
    expect(
      tester.widget<OutlinedButton>(connect).style?.side?.resolve({})?.color,
      AppColors.grayMain,
    );
    expect(tester.getSize(connect).height, greaterThanOrEqualTo(48));
    await tester.tap(connect);
    await tester.pumpAndSettle();
    expect(find.text('432'), findsOneWidget);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    count = 768;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(find.text('768'), findsOneWidget);
    expect(calls, ['today', 'requestAccess', 'today', 'today']);
    expect(sharedSteps(tester), 768);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    allowed = false;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pumpAndSettle();
    expect(sharedSteps(tester), isNull);
    await hideCard(tester);
  });

  testWidgets('shows the missing data source instead of a zero total', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return call.method == 'openSettings'
          ? {'status': 'settingsOpened'}
          : {'status': 'needsSource', 'steps': 0};
    });
    await showCard(tester);
    expect(find.text('Abrir Health Connect'), findsOneWidget);
    expect(find.text('0'), findsNothing);
    await tester.tap(find.text('Abrir Health Connect'));
    await tester.pumpAndSettle();
    expect(calls, ['today', 'openSettings']);
    await hideCard(tester);
  });

  testWidgets('offers to review permission after the user denies access', (
    tester,
  ) async {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      calls.add(call.method);
      return {
        'status': switch (call.method) {
          'requestAccess' => 'denied',
          'openSettings' => 'error',
          _ => 'permission',
        },
      };
    });

    await showCard(tester);
    await tester.tap(find.text('Conectar pasos'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Revisar permiso'));
    await tester.pumpAndSettle();
    expect(calls, ['today', 'requestAccess', 'openSettings']);
    expect(find.text('Revisar permiso'), findsOneWidget);
    expect(
      find.text('Abre Health Connect desde Ajustes de Android.'),
      findsOneWidget,
    );
    await hideCard(tester);
  });

  testWidgets(
    'updates one total automatically and reconciles Health Connect batches',
    (tester) async {
      final messenger = tester.binding.defaultBinaryMessenger;
      final streamCalls = <String>[];
      final controlCalls = <String>[];
      var count = 432;
      messenger.setMockMethodCallHandler(
        channel,
        (_) async => {'status': 'ready', 'steps': count},
      );
      messenger.setMockMethodCallHandler(control, (call) async {
        controlCalls.add(call.method);
        return 'ready';
      });
      messenger.setMockMethodCallHandler(events, (call) async {
        streamCalls.add(call.method);
        return null;
      });

      await showCard(tester);
      expect(find.text('432'), findsOneWidget);
      expect(find.text('Ver en vivo'), findsNothing);
      expect(find.byTooltip('Actualizar pasos'), findsNothing);
      expect(streamCalls, ['listen']);
      Future<void> emitSteps([int count = 1]) async {
        await messenger.handlePlatformMessage(
          events.name,
          const StandardMethodCodec().encodeSuccessEnvelope(count),
          (_) {},
        );
        await tester.pump();
      }

      await emitSteps(3);
      expect(find.text('435'), findsOneWidget);
      count = 435;
      await tester.pump(const Duration(seconds: 20));
      await tester.pumpAndSettle();
      expect(find.text('435'), findsOneWidget);
      await emitSteps();
      expect(find.text('436'), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump();
      expect(streamCalls, ['listen', 'cancel']);
      count = 440;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text('440'), findsOneWidget);
      await tester.pump();
      expect(streamCalls, ['listen', 'cancel', 'listen']);
      expect(controlCalls, ['prepareDaily', 'prepareDaily']);
      await emitSteps();
      expect(find.text('441'), findsOneWidget);
      expect(sharedSteps(tester), 441);
      await hideCard(tester);
    },
  );
}
