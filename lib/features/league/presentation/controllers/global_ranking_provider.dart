import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/core/league_demo_mode.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

import '../../data/global_ranking_repository.dart';
import '../../domain/models/global_ranking.dart';

final globalRankingRepositoryProvider = Provider<GlobalRankingRepository>(
  (_) => leagueDemoMode
      ? DemoGlobalRankingRepository()
      : SupabaseGlobalRankingRepository(),
);

/// This week's global ranking for the signed-in account.
final globalRankingProvider = FutureProvider.autoDispose<GlobalRanking>((ref) {
  ref.watch(authControllerProvider.select((state) => state.user?.id));
  return ref.watch(globalRankingRepositoryProvider).load();
});

/// The body of the person with that alias, or null when they do not show it.
final globalProfileProvider = FutureProvider.autoDispose
    .family<GlobalProfile?, String>((ref, alias) {
      ref.watch(authControllerProvider.select((state) => state.user?.id));
      return ref.watch(globalRankingRepositoryProvider).profile(alias);
    });
