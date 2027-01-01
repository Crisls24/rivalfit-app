import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/auth/presentation/widgets/social_login_cards.dart';

void main() {
  testWidgets('Facebook only shows when it is enabled', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: SocialLoginCards())),
    );

    expect(
      find.byIcon(Icons.facebook),
      facebookSignInEnabled ? findsOneWidget : findsNothing,
    );
  });
}
