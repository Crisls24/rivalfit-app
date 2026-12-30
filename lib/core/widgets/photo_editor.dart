import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

Future<XFile?> pickPhotoFromGallery() => ImagePicker().pickImage(
  source: ImageSource.gallery,
  maxWidth: 1024,
  maxHeight: 1024,
  imageQuality: 85,
);

class PhotoEditButton extends StatefulWidget {
  const PhotoEditButton({
    super.key,
    required this.tooltip,
    required this.avatar,
    required this.onSelected,
  });

  final String tooltip;
  final Widget avatar;
  final Future<void> Function(Uint8List bytes, String fileName) onSelected;

  @override
  State<PhotoEditButton> createState() => _PhotoEditButtonState();
}

class _PhotoEditButtonState extends State<PhotoEditButton> {
  bool _choosing = false;

  Future<void> _choosePhoto() async {
    if (_choosing) return;
    final onSelected = widget.onSelected;
    setState(() => _choosing = true);
    try {
      final file = await pickPhotoFromGallery();
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (mounted) await onSelected(bytes, file.name);
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(content: Text('No se pudo abrir la foto.')),
        );
      }
    } finally {
      if (mounted) setState(() => _choosing = false);
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: widget.tooltip,
    onPressed: _choosing ? null : _choosePhoto,
    padding: EdgeInsets.zero,
    icon: Stack(
      alignment: Alignment.bottomRight,
      children: [
        widget.avatar,
        const CircleAvatar(
          radius: 10,
          backgroundColor: AppColors.volt,
          child: Icon(
            Icons.photo_camera_outlined,
            size: 13,
            color: AppColors.carbon,
          ),
        ),
      ],
    ),
  );
}

Future<void> showPhotoPreview(
  BuildContext context, {
  required String title,
  required Widget preview,
  required Future<String?> Function() onSave,
  String successMessage = 'Foto actualizada.',
}) async {
  final saved = await showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    isDismissible: false,
    enableDrag: false,
    backgroundColor: Colors.white,
    builder: (_) =>
        _PhotoPreview(title: title, preview: preview, onSave: onSave),
  );
  if (saved == true && context.mounted) {
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(successMessage)));
  }
}

class _PhotoPreview extends StatefulWidget {
  const _PhotoPreview({
    required this.title,
    required this.preview,
    required this.onSave,
  });

  final String title;
  final Widget preview;
  final Future<String?> Function() onSave;

  @override
  State<_PhotoPreview> createState() => _PhotoPreviewState();
}

class _PhotoPreviewState extends State<_PhotoPreview> {
  bool _saving = false;
  String? _error;

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.onSave();
    } on Exception {
      error = 'No se pudo guardar la foto. Inténtalo de nuevo.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.title,
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                color: AppColors.carbon,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 16),
            Center(child: widget.preview),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  style: const TextStyle(color: AppColors.danger),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _saving ? null : () => Navigator.pop(context),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.carbon,
                      side: const BorderSide(color: AppColors.subtleBorder),
                    ),
                    child: const Text('Cancelar'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.volt,
                      foregroundColor: AppColors.carbon,
                    ),
                    child: Text(_saving ? 'Guardando…' : 'Guardar foto'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
