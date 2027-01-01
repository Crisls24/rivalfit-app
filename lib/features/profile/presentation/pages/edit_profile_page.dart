import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/app/widgets/app_card.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/legal/legal_details.dart';
import 'package:rivalfit/features/legal/legal_permission.dart';
import 'package:rivalfit/features/legal/presentation/legal_consent.dart';

import '../../domain/body_limits.dart';
import '../profile_alias.dart';

enum ProfileEditSection {
  alias('Cambiar alias de Liga'),
  fitnessLevel('Cambiar nivel de actividad'),
  height('Corregir estatura'),
  age('Actualizar edad');

  const ProfileEditSection(this.title);
  final String title;
}

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({
    super.key,
    required this.user,
    required this.section,
    this.currentAlias,
  });

  final User user;
  final String? currentAlias;
  final ProfileEditSection section;

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _form = GlobalKey<FormState>();
  late final _alias = TextEditingController(text: widget.currentAlias ?? '');
  late final _height = TextEditingController(
    text: widget.user.heightCm?.toString(),
  );
  late final _age = TextEditingController(
    text: widget.user.ageYears?.toString(),
  );
  late FitnessLevel _fitnessLevel =
      widget.user.fitnessLevel ?? FitnessLevel.beginner;
  bool _allowed = false;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _alias.dispose();
    _height.dispose();
    _age.dispose();
    super.dispose();
  }

  /// The height needs a permission that is not on record yet.
  bool get _needsPermission =>
      widget.section == ProfileEditSection.height &&
      ref.read(legalVersionProvider) != null &&
      ref.read(authControllerProvider).user?.healthVersion == null;

  Future<void> _save() async {
    if (_busy || !_form.currentState!.validate()) return;
    final user = ref.read(authControllerProvider).user;
    if (user == null || user.id != widget.user.id) {
      setState(
        () => _error = 'La cuenta activa cambió. Vuelve a abrir Ajustes.',
      );
      return;
    }
    final needsPermission = _needsPermission;
    if (needsPermission && !_allowed) {
      setState(() => _error = 'Marca la casilla para guardar.');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
    });
    final controller = ref.read(authControllerProvider.notifier);
    try {
      if (needsPermission &&
          !await controller.acceptLegal(
            ref.read(legalVersionProvider)!,
            permissions: const {LegalPermission.health},
          )) {
        if (mounted) {
          setState(
            () => _error = 'No se pudo guardar tu permiso. Inténtalo de nuevo.',
          );
        }
        return;
      }
      final saved = await controller.saveProfileSettings(
        displayName: user.displayName,
        alias: widget.section == ProfileEditSection.alias
            ? normalizeProfileAlias(_alias.text)
            : null,
        fitnessLevel: widget.section == ProfileEditSection.fitnessLevel
            ? _fitnessLevel
            : null,
        heightCm: widget.section == ProfileEditSection.height
            ? BodyLimits.parseHeight(_height.text)
            : null,
        ageYears: widget.section == ProfileEditSection.age
            ? BodyLimits.parseAge(_age.text)
            : null,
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
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: PopScope(
        canPop: !_busy,
        child: Scaffold(
          backgroundColor: AppColors.iceBackground,
          appBar: AppBar(
            backgroundColor: AppColors.iceBackground,
            title: Text(widget.section.title),
          ),
          body: SafeArea(
            child: Form(
              key: _form,
              child: Column(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: AppCard(
                        showShadow: false,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.section == ProfileEditSection.alias) ...[
                              const Text(
                                'Tu alias es público y aparece en el ranking de Liga.',
                              ),
                              const SizedBox(height: 12),
                              _field(
                                _alias,
                                'Alias',
                                maxLength: 30,
                                validator: validateProfileAlias,
                              ),
                            ] else if (widget.section ==
                                ProfileEditSection.fitnessLevel) ...[
                              const Text(
                                'Ajusta las metas de tu Rutina de hoy.',
                              ),
                              const SizedBox(height: 12),
                              for (final level in FitnessLevel.values)
                                ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  enabled: !_busy,
                                  selected: level == _fitnessLevel,
                                  selectedColor: AppColors.carbon,
                                  title: Text(level.label),
                                  subtitle: Text(level.description),
                                  trailing: level == _fitnessLevel
                                      ? const Icon(Icons.check_rounded)
                                      : null,
                                  onTap: () =>
                                      setState(() => _fitnessLevel = level),
                                ),
                            ] else if (widget.section ==
                                ProfileEditSection.age) ...[
                              const Text(
                                'Tu edad es privada. La usamos para darte consejos de salud adecuados.',
                              ),
                              const SizedBox(height: 12),
                              _field(
                                _age,
                                'Edad',
                                unit: 'años',
                                keyboard: TextInputType.number,
                                validator: (value) =>
                                    BodyLimits.parseAge(value ?? '') == null
                                    ? BodyLimits.ageError
                                    : null,
                              ),
                            ] else ...[
                              const Text(
                                'Corrige tu estatura si la capturaste mal o agrega tu medida si falta.',
                              ),
                              const SizedBox(height: 12),
                              _field(
                                _height,
                                'Estatura',
                                unit: 'cm',
                                keyboard: TextInputType.number,
                                validator: (value) =>
                                    BodyLimits.parseHeight(value ?? '') == null
                                    ? BodyLimits.heightError
                                    : null,
                              ),
                            ],
                            if (_needsPermission) ...[
                              const SizedBox(height: 12),
                              LegalConsent(
                                permission: LegalPermission.health,
                                accepted: _allowed,
                                onChanged: _busy
                                    ? null
                                    : (value) =>
                                          setState(() => _allowed = value),
                              ),
                            ],
                          ],
                        ),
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
                          onPressed: _busy ? null : _save,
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
    buildCounter: maxLength == null
        ? null
        : (
            context, {
            required currentLength,
            required isFocused,
            required maxLength,
          }) => Text(
            '$currentLength/$maxLength',
            semanticsLabel: '$currentLength de $maxLength caracteres',
            style: Theme.of(context).textTheme.bodySmall,
          ),
    validator: validator,
    decoration: InputDecoration(
      labelText: label,
      suffixText: unit,
      border: const OutlineInputBorder(),
    ),
  );
}
