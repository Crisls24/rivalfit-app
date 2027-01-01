import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/images/saved_photo.dart';
import 'package:rivalfit/core/notifications/league_push.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show FitnessLevel;
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/data/datasources/training_session_file_store.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:rivalfit/features/home/presentation/widgets/body_figure_sheet.dart';
import 'package:rivalfit/features/league/presentation/controllers/league_providers.dart';
import 'package:rivalfit/features/legal/legal_texts.dart';
import 'package:rivalfit/features/legal/presentation/legal_page.dart';
import 'package:rivalfit/features/profile/data/weight_file_store.dart';
import 'package:rivalfit/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  bool _busy = false;
  String? _error;

  Future<void> _run(
    Future<void> Function() action, {
    String? failureMessage,
  }) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
      if (mounted) Navigator.pop(context);
    } on Exception {
      if (mounted) {
        setState(
          () => _error =
              failureMessage ??
              'No se pudo completar la solicitud. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: const Text(
          'Cerrar sesión',
          style: TextStyle(
            color: AppColors.carbon,
            fontSize: 18,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: const Text(
          'Tendrás que iniciar sesión de nuevo para acceder a tu cuenta.',
          style: TextStyle(
            color: AppColors.grayMain,
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            style: TextButton.styleFrom(foregroundColor: AppColors.grayMain),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.carbon,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Cerrar sesión'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      final signOut = ref.read(authControllerProvider.notifier).signOut;
      final push = ref.read(leaguePushProvider);
      await _run(
        () => push == null ? signOut() : push.signOut(signOut),
        failureMessage: 'No se pudo cerrar sesión. Comprueba tu conexión y vuelve a intentarlo.',
      );
    }
  }

  Future<void> _confirmDelete() async {
    final client = Supabase.instance.client;
    final owner = client.auth.currentUser?.id;
    if (owner == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const _DeleteConfirmation(),
    );
    if (confirmed != true || !mounted) return;
    await _run(() async {
      if (client.auth.currentUser?.id != owner) {
        throw Exception('Cambió la cuenta');
      }
      final leagueStore = ref.read(leagueFileStoreProvider);
      final activeStore = ref
          .read(trainingSessionRepositoryProvider)
          .valueOrNull
          ?.store;
      final response = await client.functions
          .invoke('delete-account', body: {'confirmation': 'ELIMINAR'})
          .timeout(const Duration(seconds: 45));
      final body = response.data;
      if (response.status != 200 || body is! Map || body['deleted'] != true) {
        throw Exception('La cuenta no se eliminó');
      }
      try {
        if (client.auth.currentUser?.id == owner) {
          await client.auth.signOut(scope: SignOutScope.local);
        }
      } finally {
        final root = await getApplicationDocumentsDirectory();
        final store = activeStore?.ownerId == owner
            ? activeStore!
            : TrainingSessionFileStore(root: root, ownerId: owner);
        await store.clear();
        await WeightFileStore(root: root, ownerId: owner).clear();
        await leagueStore?.clear(owner);
        await PhotoStore.shared.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authControllerProvider).user;
    final alias =
        user?.alias ??
        (user == null
            ? null
            : ref.watch(publicProfileAliasProvider(user.id)).valueOrNull);
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Scaffold(
        backgroundColor: AppColors.base,
        appBar: AppBar(
          backgroundColor: AppColors.base,
          title: const Text(
            'Ajustes de cuenta',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
            children: [
              if (user != null) ...[
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.carbon,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.displayName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      if (user.email.isNotEmpty)
                        Text(
                          user.email,
                          style: const TextStyle(color: Colors.white70),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                _SettingsGroup(
                  children: [
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.alternate_email),
                      title: const Text('Alias de Liga'),
                      subtitle: Text(
                        alias == null || alias.isEmpty
                            ? 'Agrega el alias que verán en el ranking'
                            : '@$alias · Visible en el ranking',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => EditProfilePage(
                            user: user,
                            currentAlias: alias,
                            section: ProfileEditSection.alias,
                          ),
                        ),
                      ),
                    ),
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.fitness_center_rounded),
                      title: const Text('Nivel de actividad'),
                      subtitle: Text(
                        (user.fitnessLevel ?? FitnessLevel.beginner).label,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => EditProfilePage(
                            user: user,
                            section: ProfileEditSection.fitnessLevel,
                          ),
                        ),
                      ),
                    ),
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.accessibility_new_rounded),
                      title: const Text('Figura del mapa muscular'),
                      subtitle: Text(
                        user.figureChoice?.label ?? 'Elegir figura',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => showBodyFigureSheet(context),
                    ),
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.straighten_rounded),
                      title: const Text('Estatura'),
                      subtitle: Text(
                        user.heightCm == null
                            ? 'Agregar medida'
                            : '${user.heightCm} cm',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => EditProfilePage(
                            user: user,
                            section: ProfileEditSection.height,
                          ),
                        ),
                      ),
                    ),
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.cake_outlined),
                      title: const Text('Edad'),
                      subtitle: Text(
                        user.ageYears == null
                            ? 'Agregar edad'
                            : '${user.ageYears} años',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => Navigator.of(context).push<void>(
                        MaterialPageRoute(
                          builder: (_) => EditProfilePage(
                            user: user,
                            section: ProfileEditSection.age,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
              ],
              if (Theme.of(context).platform == TargetPlatform.android)
                _SettingsGroup(
                  children: [
                    ListTile(
                      enabled: !_busy,
                      leading: const Icon(Icons.directions_walk_rounded),
                      title: const Text('Conexión de pasos'),
                      subtitle: const Text(
                        'Gestiona el acceso desde Health Connect',
                      ),
                      trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                      onTap: _openStepSettings,
                    ),
                  ],
                ),
              const SizedBox(height: 14),
              _SettingsGroup(
                children: [
                  for (final document in LegalDocument.values)
                    ListTile(
                      enabled: !_busy,
                      leading: Icon(switch (document) {
                        LegalDocument.terms => Icons.description_outlined,
                        LegalDocument.privacy => Icons.lock_outline_rounded,
                      }),
                      title: Text(document.title),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => openLegalDocument(context, document),
                    ),
                ],
              ),
              const SizedBox(height: 24),
              _SettingsGroup(
                children: [
                  ListTile(
                    enabled: !_busy,
                    leading: const Icon(
                      Icons.logout_rounded,
                      color: AppColors.carbon,
                    ),
                    title: const Text(
                      'Cerrar sesión',
                      style: TextStyle(color: AppColors.carbon),
                    ),
                    onTap: () => _confirmSignOut(context),
                  ),
                  ListTile(
                    enabled: !_busy,
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: AppColors.danger,
                    ),
                    title: const Text(
                      'Eliminar cuenta',
                      style: TextStyle(color: AppColors.danger),
                    ),
                    onTap: _confirmDelete,
                  ),
                ],
              ),
              if (_busy) const LinearProgressIndicator(),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    error,
                    style: const TextStyle(color: AppColors.danger),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openStepSettings() async {
    try {
      final result = await const MethodChannel('rivalfit/daily_steps')
          .invokeMapMethod<String, Object?>('openSettings');
      if (mounted && result?['status'] == 'unsupported') {
        setState(
          () =>
              _error = 'La conexión de pasos requiere Android 14 o posterior.',
        );
      }
    } on Exception {
      if (mounted) {
        setState(() => _error = 'No se pudieron abrir los ajustes de pasos.');
      }
    }
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    margin: EdgeInsets.zero,
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    child: Column(children: children),
  );
}

class _DeleteConfirmation extends StatefulWidget {
  const _DeleteConfirmation();
  @override
  State<_DeleteConfirmation> createState() => _DeleteConfirmationState();
}

class _DeleteConfirmationState extends State<_DeleteConfirmation> {
  bool _confirmed = false;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Eliminar cuenta'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Se eliminarán tu perfil, tus entrenamientos y tus registros de peso. Escribe ELIMINAR para confirmar.',
        ),
        const SizedBox(height: 12),
        TextField(
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Confirmación'),
          onChanged: (value) => setState(
            () => _confirmed = value.trim().toUpperCase() == 'ELIMINAR',
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, false),
        child: const Text('Cancelar'),
      ),
      FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.danger,
          foregroundColor: Colors.white,
        ),
        onPressed: _confirmed ? () => Navigator.pop(context, true) : null,
        child: const Text('Eliminar para siempre'),
      ),
    ],
  );
}
