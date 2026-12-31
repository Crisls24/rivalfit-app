import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rivalfit/core/league_demo_mode.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/league/data/datasources/league_file_store.dart';
import 'package:rivalfit/features/league/data/datasources/league_supabase_data_source.dart';
import 'package:rivalfit/features/league/data/repositories/league_repository_impl.dart';
import 'package:rivalfit/features/league/domain/repositories/league_repository.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_controller.dart';

/// Data source de ligas sobre la instancia de Supabase activa.
final supabaseLeagueDataSourceProvider =
    Provider<LeagueSupabaseDataSource>((ref) {
  return LeagueSupabaseDataSource();
});

/// Repositorio de ligas construido sobre el data source de Supabase.
final leagueRepositoryProvider = Provider<LeagueRepository>((ref) {
  return LeagueRepositoryImpl(
    dataSource: ref.watch(supabaseLeagueDataSourceProvider),
  );
});

/// Última liga vista por cada cuenta, guardada en el teléfono. La liga de
/// demostración ya vive en el teléfono y no la necesita.
final leagueFileStoreProvider = Provider<LeagueFileStore?>(
  (_) => leagueDemoMode
      ? null
      : LeagueFileStore(root: getApplicationDocumentsDirectory),
);

/// Controlador compartido de la tab Liga (crear, unirse, ranking, salir). Se
/// reinicia solo cuando cambia la cuenta, no al renovar la sesion ni al editar
/// el perfil.
final leagueControllerProvider =
    StateNotifierProvider<LeagueController, LeagueState>((ref) {
  final controller = LeagueController(
    ref.watch(leagueRepositoryProvider),
    store: ref.watch(leagueFileStoreProvider),
    owner: () => ref.read(authControllerProvider).user?.id,
  );
  ref.listen(
    authControllerProvider.select((state) => state.user?.id),
    (previous, _) =>
        controller.resetForAccount(keepInvitation: previous == null),
  );
  return controller;
});