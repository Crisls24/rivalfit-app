import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:rivalfit/features/profile/presentation/profile_alias.dart';

import '../training_progress.dart';

class ProfileView extends ConsumerWidget {
  const ProfileView({super.key});

  Future<void> _confirmSignOut(BuildContext context, WidgetRef ref) async {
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
      await ref.read(authControllerProvider.notifier).signOut();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    final progress = ref.watch(trainingProgressProvider).valueOrNull;
    final name = user.displayName.trim();
    final alias =
        user.alias ??
        ref.watch(publicProfileAliasProvider(user.id)).valueOrNull;
    final photo = user.photoUrl;
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
        children: [
          const Text(
            'Perfil',
            style: TextStyle(
              color: AppColors.carbon,
              fontSize: 26,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 20),
          DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.carbon,
              borderRadius: BorderRadius.circular(22),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: AppColors.panelSoft,
                    foregroundImage: photo == null || photo.isEmpty
                        ? null
                        : NetworkImage(photo),
                    onForegroundImageError: photo == null || photo.isEmpty
                        ? null
                        : (_, _) {},
                    child: Text(
                      name.isEmpty ? 'R' : name.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: AppColors.carbon,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          alias == null || alias.isEmpty ? name : '@$alias',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (progress != null)
                          Text(
                            '${progress.rank} · Nv. ${progress.level}',
                            style: const TextStyle(color: Colors.white70),
                          ),
                      ],
                    ),
                  ),
                  IconButton.filled(
                    tooltip: 'Editar perfil',
                    style: IconButton.styleFrom(
                      backgroundColor: AppColors.volt,
                      foregroundColor: AppColors.carbon,
                    ),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute(
                        builder: (_) =>
                            EditProfilePage(user: user, currentAlias: alias),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ListTile(
            onTap: () => _confirmSignOut(context, ref),
            leading: const Icon(Icons.logout_rounded, color: AppColors.danger),
            title: const Text(
              'Cerrar sesión',
              style: TextStyle(
                color: AppColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
