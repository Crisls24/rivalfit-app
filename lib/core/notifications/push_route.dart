class PushRoute {
  const PushRoute._(this.recipientId, this.leagueId, this.noticeId);

  final String recipientId;
  final String? leagueId;
  final String noticeId;

  static PushRoute? fromData(Map<String, dynamic> data) {
    final recipient = data['recipient_user_id'];
    final league = data['league_id'];
    final notice = data['notification_id'];
    if (data['schema_version'] != '1' ||
        recipient is! String ||
        recipient.isEmpty ||
        notice is! String ||
        notice.isEmpty) {
      return null;
    }
    return switch (data['route']) {
      'league' when league is String && league.isNotEmpty => PushRoute._(
        recipient,
        league,
        notice,
      ),
      'training' when league == null => PushRoute._(recipient, null, notice),
      _ => null,
    };
  }

  Uri? locationFor({
    required String? userId,
    required Iterable<String> leagueIds,
  }) {
    if (userId != recipientId ||
        (leagueId != null && !leagueIds.contains(leagueId))) {
      return null;
    }
    return Uri(
      path: '/home',
      queryParameters: {
        'tab': leagueId == null ? 'training' : 'league',
        'notice': noticeId,
      },
    );
  }
}
