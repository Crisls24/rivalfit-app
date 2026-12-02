import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/exercise/data/datasources/training_session_file_store.dart';
import 'package:rivalfit/features/exercise/presentation/controllers/training_storage_providers.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  bool _busy = false;
  String? _error;

  Future<void> _run(Future<void> Function() action) async {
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
          () =>
              _error = 'No se pudo completar la solicitud. Inténtalo de nuevo.',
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
          '¿Seguro que quieres salir de tu cuenta?',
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
              backgroundColor: AppColors.danger,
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
      await _run(() async {
        await ref.read(authControllerProvider.notifier).signOut();
      });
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
        throw StateError('Cambió la cuenta');
      }
      final activeStore = ref
          .read(trainingSessionRepositoryProvider)
          .valueOrNull
          ?.store;
      final response = await client.functions
          .invoke('delete-account', body: {'confirmation': 'ELIMINAR'})
          .timeout(const Duration(seconds: 45));
      final body = response.data;
      if (response.status != 200 || body is! Map || body['deleted'] != true) {
        throw StateError('La cuenta no se eliminó');
      }
      try {
        if (client.auth.currentUser?.id == owner) {
          await client.auth.signOut(scope: SignOutScope.local);
        }
      } finally {
        final store = activeStore?.ownerId == owner
            ? activeStore!
            : TrainingSessionFileStore(
                root: await getApplicationDocumentsDirectory(),
                ownerId: owner,
              );
        await store.clear();
      }
    });
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Text(
              'Ajustes de cuenta',
              style: TextStyle(
                fontSize: 21,
                fontWeight: FontWeight.w800,
                color: AppColors.carbon,
              ),
            ),
          ),
          ListTile(
            enabled: !_busy,
            leading: const Icon(Icons.logout_rounded, color: AppColors.carbon),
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
