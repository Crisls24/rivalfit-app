import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/presentation/widgets/otp_code_input.dart';
import 'package:rivalfit/features/auth/presentation/widgets/primary_button.dart';

void main() {
  final field = find.byType(TextField);
  late List<String> sent;
  setUp(() => sent = []);

  Future<void> show(
    WidgetTester tester, {
    String? initialCode,
    String? errorText,
    bool isVerifying = false,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: OtpCodeInput(
          initialCode: initialCode,
          errorText: errorText,
          isVerifying: isVerifying,
          onCompleted: sent.add,
        ),
      ),
    ),
  );

  Future<void> type(WidgetTester tester, String code) async {
    for (var end = 1; end <= code.length; end++) {
      await tester.enterText(field, code.substring(0, end));
      await tester.pump();
    }
  }

  String shown(WidgetTester tester) =>
      tester.widget<TextField>(field).controller!.text;

  bool enabled(WidgetTester tester) =>
      tester.widget<PrimaryButton>(find.byType(PrimaryButton)).onPressed !=
      null;

  testWidgets('six typed digits wait for the button', (tester) async {
    await show(tester);
    await type(tester, '12345');
    expect(enabled(tester), isFalse);

    await type(tester, '123456');
    expect(sent, isEmpty);

    await tester.tap(find.text('Verificar código'));
    expect(sent, ['123456']);
  });

  testWidgets('eight typed digits are sent once, never at six', (tester) async {
    await show(tester);
    await type(tester, '1234567');
    expect(sent, isEmpty);
    expect(enabled(tester), isFalse);

    await tester.enterText(field, '12345678');
    await tester.pump();
    expect(sent, ['12345678']);
  });

  testWidgets('the keyboard also sends a six-digit code', (tester) async {
    await show(tester);
    await type(tester, '123456');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    expect(sent, ['123456']);
  });

  for (final code in ['987654', '98765432']) {
    testWidgets('a pasted code of ${code.length} is sent at once', (
      tester,
    ) async {
      await show(tester);
      await tester.enterText(
        field,
        '${code.substring(0, 3)} ${code.substring(3)}',
      );
      await tester.pump();
      expect(sent, [code]);
    });

    testWidgets('the link fills and sends a code of ${code.length}', (
      tester,
    ) async {
      await show(tester, initialCode: code);
      await tester.pump();
      expect(shown(tester), code);
      expect(sent, [code]);
    });
  }

  testWidgets('deleting a digit sends nothing', (tester) async {
    await show(tester);
    await type(tester, '1234567');
    await tester.enterText(field, '123456');
    await tester.pump();
    expect(sent, isEmpty);
    expect(enabled(tester), isTrue);
  });

  testWidgets('an error clears the code', (tester) async {
    await show(tester);
    await type(tester, '123456');
    await show(tester, errorText: 'Código incorrecto');
    await tester.pumpAndSettle();
    expect(shown(tester), isEmpty);
    expect(enabled(tester), isFalse);

    await tester.enterText(field, '654321');
    expect(sent, ['654321']);
  });

  testWidgets('nothing can be typed or sent while it is checked', (
    tester,
  ) async {
    await show(tester, isVerifying: true);
    expect(tester.widget<TextField>(field).readOnly, isTrue);
    expect(enabled(tester), isFalse);
  });
}
