import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/images/saved_photo.dart';
import 'package:rivalfit/core/widgets/photo_editor.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

class ProfilePhotoButton extends ConsumerWidget {
  const ProfilePhotoButton({super.key, required this.user});

  final User user;

  Future<void> _previewPhoto(
    BuildContext context,
    WidgetRef ref,
    Uint8List bytes,
    String fileName,
  ) async {
    final userId = user.id;
    if (!context.mounted ||
        ref.read(authControllerProvider).user?.id != userId) {
      return;
    }
    String? uploadedUrl;
    await showPhotoPreview(
      context,
      title: 'Vista previa de tu foto',
      preview: CircleAvatar(
        radius: 57,
        backgroundColor: AppColors.carbon,
        foregroundImage: MemoryImage(bytes),
      ),
      onSave: () async {
        const sessionChanged = 'Tu sesión cambió. Vuelve a abrir Perfil.';
        if (!context.mounted ||
            ref.read(authControllerProvider).user?.id != userId) {
          return sessionChanged;
        }
        final controller = ref.read(authControllerProvider.notifier);
        if (uploadedUrl == null) {
          final result = await controller.uploadAvatar(
            bytes: bytes,
            fileName: fileName,
          );
          uploadedUrl = result.url;
          if (uploadedUrl == null) {
            return 'No se pudo subir la foto. Inténtalo de nuevo.';
          }
        }
        if (!context.mounted) return sessionChanged;
        final current = ref.read(authControllerProvider).user;
        if (current == null || current.id != userId) return sessionChanged;
        final saved = await controller.saveProfileSettings(
          displayName: current.displayName,
          avatarUrl: uploadedUrl,
        );
        return saved ? null : 'No se pudo guardar la foto. Inténtalo de nuevo.';
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = user.photoUrl;
    final image = photo == null || photo.isEmpty ? null : SavedPhoto(photo);
    final name = user.displayName.trim();
    return PhotoEditButton(
      key: ValueKey(user.id),
      tooltip: 'Cambiar foto de perfil',
      avatar: CircleAvatar(
        radius: 26,
        backgroundColor: AppColors.volt,
        child: CircleAvatar(
          radius: 24,
          backgroundColor: AppColors.carbon,
          foregroundImage: image,
          onForegroundImageError: image == null ? null : (_, _) {},
          child: Text(
            name.isEmpty ? 'R' : name.characters.first.toUpperCase(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
      ),
      onSelected: (bytes, fileName) =>
          _previewPhoto(context, ref, bytes, fileName),
    );
  }
}
