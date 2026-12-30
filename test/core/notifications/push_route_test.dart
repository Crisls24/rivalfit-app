import 'package:flutter_test/flutter_test.dart';
import 'package:rivalfit/core/notifications/push_route.dart';

void main() {
  const payload = {
    'schema_version': '1',
    'route': 'league',
    'recipient_user_id': 'member-1',
    'league_id': 'league-1',
    'notification_id': 'overtaken-1',
  };

  test('an overtaken notice opens the League tab for its member', () {
    final route = PushRoute.fromData(payload)!;
    final location = route.locationFor(
      userId: 'member-1',
      currentLeagueId: 'league-1',
    )!;
    expect(location.path, '/home');
    expect(location.queryParameters, {
      'tab': 'league',
      'notice': 'overtaken-1',
    });
  });

  test('a different session or league cannot open the notice', () {
    final route = PushRoute.fromData(payload)!;
    expect(
      route.locationFor(userId: null, currentLeagueId: 'league-1'),
      isNull,
    );
    expect(
      route.locationFor(userId: 'member-2', currentLeagueId: 'league-1'),
      isNull,
    );
    expect(
      route.locationFor(userId: 'member-1', currentLeagueId: 'league-2'),
      isNull,
    );
  });

  test('ignores general notices and invalid route data', () {
    expect(PushRoute.fromData({}), isNull);
    expect(PushRoute.fromData({...payload, 'schema_version': '2'}), isNull);
    expect(PushRoute.fromData({...payload, 'league_id': ''}), isNull);
    expect(PushRoute.fromData({...payload, 'notification_id': ''}), isNull);
  });

  test('a personal reminder opens Entrenar for the recipient', () {
    final route = PushRoute.fromData({
      'schema_version': '1',
      'route': 'training',
      'recipient_user_id': 'member-1',
      'notification_id': 'routine-1',
    })!;
    expect(route.leagueId, isNull);
    expect(
      route.locationFor(userId: 'member-1', currentLeagueId: null).toString(),
      '/home?tab=training&notice=routine-1',
    );
    expect(
      route.locationFor(userId: 'member-2', currentLeagueId: null),
      isNull,
    );
  });
}
