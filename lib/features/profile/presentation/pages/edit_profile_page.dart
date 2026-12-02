import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/app/widgets/app_card.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

import '../widgets/avatar_selector.dart';
import '../profile_alias.dart';

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key, required this.user, this.currentAlias});

  final User user;
  final String? currentAlias;

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.user.displayName);
  late final _alias = TextEditingController(text: widget.currentAlias ?? '');
  late final _height = TextEditingController(
    text: widget.user.heightCm?.toString(),
  );
  Uint8List? _photo;
  String? _fileName;
  String? _uploadedUrl;
  bool _busy = false;
  bool _picking = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _alias.dispose();
    _height.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    if (_busy || _picking) return;
    setState(() => _picking = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _photo = bytes;
        _fileName = file.name;
        _uploadedUrl = null;
        _error = null;
      });
    } on Exception {
      if (mounted) setState(() => _error = 'No se pudo abrir la foto.');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _save() async {
    if (_busy || _picking || !_form.currentState!.validate()) return;
    if (ref.read(authControllerProvider).user?.id != widget.user.id) {
      setState(
        () => _error = 'La cuenta activa cambió. Vuelve a abrir Ajustes.',
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = ref.read(authControllerProvider.notifier);
    try {
      if (_photo case final bytes? when _uploadedUrl == null) {
        final result = await controller.uploadAvatar(
          bytes: bytes,
          fileName: _fileName!,
        );
        if (!mounted) return;
        if (result.url == null) {
          setState(
            () => _error = 'No se pudo subir la foto. Inténtalo de nuevo.',
          );
          return;
        }
        _uploadedUrl = result.url;
      }
      if (ref.read(authControllerProvider).user?.id != widget.user.id) return;
      final saved = await controller.saveProfileSettings(
        displayName: _name.text.trim(),
        alias:
            _alias.text.trim().isEmpty ||
                _alias.text.trim() == widget.currentAlias
            ? null
            : normalizeProfileAlias(_alias.text),
        heightCm: int.tryParse(_height.text.trim()),
        avatarUrl: _uploadedUrl,
      );
      if (!mounted) return;
      if (saved) {
        Navigator.pop(context, true);
      } else {
        setState(() => _error = 'No se pudieron guardar los cambios.');
      }
    } on Exception {
      if (mounted) {
        setState(
          () => _error =
              'No se pudieron guardar los cambios. Inténtalo de nuevo.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final photoUrl = widget.user.photoUrl;
    final name = widget.user.displayName.trim();
    final ImageProvider? image = _photo != null
        ? MemoryImage(_photo!)
        : photoUrl == null || photoUrl.isEmpty
        ? null
        : NetworkImage(photoUrl);
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: PopScope(
        canPop: !_busy && !_picking,
        child: Scaffold(
          backgroundColor: AppColors.iceBackground,
          appBar: AppBar(
            backgroundColor: AppColors.iceBackground,
            title: const Text('Editar perfil'),
          ),
          body: SafeArea(
            child: Form(
              key: _form,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Center(
                            child: Semantics(
                              button: true,
                              label: 'Cambiar foto de perfil',
                              child: AvatarSelector(
                                image: image,
                                initials: name.isEmpty
                                    ? 'R'
                                    : name.characters.first.toUpperCase(),
                                uploading: _busy && _photo != null,
                                onTap: _pickPhoto,
                                radius: 46,
                              ),
                            ),
                          ),
                          Center(
                            child: TextButton(
                              onPressed: _busy || _picking ? null : _pickPhoto,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.carbon,
                              ),
                              child: const Text('Cambiar foto'),
                            ),
                          ),
                          const SizedBox(height: 20),
                          AppCard(
                            showShadow: false,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _field(
                                  _name,
                                  'Nombre',
                                  maxLength: 50,
                                  validator: (value) =>
                                      value == null || value.trim().isEmpty
                                      ? 'Escribe tu nombre'
                                      : null,
                                ),
                                const SizedBox(height: 16),
                                _field(
                                  _alias,
                                  'Alias',
                                  maxLength: 30,
                                  validator: (value) =>
                                      (value ?? '').trim().isEmpty ||
                                          value?.trim() == widget.currentAlias
                                      ? null
                                      : validateProfileAlias(value),
                                ),
                                const SizedBox(height: 16),
                                _field(
                                  _height,
                                  'Estatura',
                                  unit: 'cm',
                                  keyboard: TextInputType.number,
                                  validator: (value) {
                                    if (value == null || value.trim().isEmpty) {
                                      return null;
                                    }
                                    final height = int.tryParse(value.trim());
                                    return height == null || height <= 0
                                        ? 'Escribe una estatura válida'
                                        : null;
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (_error case final error?)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              error,
                              style: const TextStyle(color: AppColors.danger),
                            ),
                          ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            backgroundColor: AppColors.volt,
                            foregroundColor: AppColors.carbon,
                          ),
                          onPressed: _busy || _picking ? null : _save,
                          child: Text(_busy ? 'Guardando…' : 'Guardar cambios'),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field(
    TextEditingController controller,
    String label, {
    String? unit,
    int? maxLength,
    TextInputType? keyboard,
    required FormFieldValidator<String> validator,
  }) => TextFormField(
    controller: controller,
    enabled: !_busy,
    keyboardType: keyboard,
    maxLength: maxLength,
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      border: const OutlineInputBorder(),
    ),
  );
}
