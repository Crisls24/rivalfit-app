import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/features/league/domain/models/league.dart';
import 'package:rivalfit/features/league/presentation/widgets/invite_sheet.dart';

void main() {
  testWidgets('uses current occupancy and confirms copying inside the sheet', (
    tester,
  ) async {
    final clipboard =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final writes = <String>[];
    clipboard.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        writes.add((call.arguments as Map)['text'] as String);
      }
      return null;
    });
    addTearDown(() {
      clipboard.setMockMethodCallHandler(SystemChannels.platform, null);
    });
    final league = League(
      id: 'league',
      name: 'Equipo',
      code: 'ABC123',
      ownerId: 'me',
      maxMembers: 5,
      memberCount: 1,
      createdAt: DateTime.utc(2026),
    );

    Future<void> openSheet(int memberCount) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () =>
                    showInviteSheet(context, league, memberCount: memberCount),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
    }

    await openSheet(4);
    expect(find.text('Equipo · 1 lugar disponible'), findsOneWidget);
    await tester.tap(find.text('Copiar código'));
    await tester.pumpAndSettle();
    expect(writes, ['ABC123']);
    expect(find.text('Código copiado'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    await openSheet(5);
    expect(find.text('Compartir invitación'), findsNothing);
    expect(find.text('Copiar código'), findsNothing);
  });
}
