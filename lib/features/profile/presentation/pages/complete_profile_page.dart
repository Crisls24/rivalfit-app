import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';

import '../widgets/avatar_selector.dart';
import '../profile_alias.dart';
import '../weight_history.dart';
import '../../../home/presentation/widgets/weekly_progress_card.dart';
import '../widgets/step_indicator.dart';
import '../widgets/volt_button.dart';

/// Configuración inicial de identidad, métricas y objetivo semanal.
class CompleteProfilePage extends ConsumerStatefulWidget {
  const CompleteProfilePage({super.key});

  @override
  ConsumerState<CompleteProfilePage> createState() =>
      _CompleteProfilePageState();
}

class _CompleteProfilePageState extends ConsumerState<CompleteProfilePage> {
  // ─────────────────────── Estado ───────────────────────
  final _nameController = TextEditingController();
  final _aliasController = TextEditingController();
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  final _identity = GlobalKey<FormState>();
  final _metrics = GlobalKey<FormState>();
  int _step = 1;

  Uint8List? _avatarBytes;
  String? _avatarUrl;
  String? _avatarFileName;
  bool _uploadingAvatar = false;
  bool _saving = false;

  // ─────────────────────── Init / Dispose ───────────────────────

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    _nameController.text = user?.displayName ?? '';
    _aliasController.text = user?.alias ?? '';
  }

  @override
  void dispose() {
    _nameController.dispose();
    _aliasController.dispose();
    _weightController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  bool get _fetching {
    final state = ref.read(authControllerProvider);
    return (state.status == AuthStatus.initial ||
            state.status == AuthStatus.loading) &&
        state.user == null;
  }

  String get _initials {
    final name = _nameController.text.trim();
    if (name.isEmpty) return 'R';
    final parts = name.split(' ').where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return 'R';
    return parts.take(2).map((p) => p[0]).join().toUpperCase();
  }

  ImageProvider? _avatarProvider() {
    if (_avatarBytes != null) return MemoryImage(_avatarBytes!);
    final photo = ref.read(authControllerProvider).user?.photoUrl;
    if (photo != null) return NetworkImage(photo);
    return null;
  }

  // ─────────────────────── Acciones ───────────────────────

  void _goTo(int step) {
    if (_saving || _uploadingAvatar || step == _step) return;
    if (step > _step) {
      if (step != _step + 1) return;
      final form = _step == 1 ? _identity : _metrics;
      if (form.currentState?.validate() != true) return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _step = step);
  }

  Future<void> _handleSkip() async {
    await ref.read(authControllerProvider.notifier).skipProfile();
    if (!mounted) return;
    context.go('/home');
  }

  Future<void> _pickAvatar() async {
    if (_uploadingAvatar || _saving) return;
    setState(() => _uploadingAvatar = true);
    try {
      final file = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1024,
        maxHeight: 1024,
        imageQuality: 85,
      );
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() {
        _avatarBytes = bytes;
        _avatarFileName = file.name;
        _avatarUrl = null;
      });
    } on Exception {
      _showSnack('No se pudo abrir la foto.', bg: AppColors.danger);
    } finally {
      if (mounted) setState(() => _uploadingAvatar = false);
    }
  }

  Future<void> _handleSave() async {
    if (_saving || _uploadingAvatar) return;
    final owner = ref.read(authControllerProvider).user?.id;
    if (owner == null) return;
    FocusScope.of(context).unfocus();
    setState(() => _saving = true);
    final notifier = ref.read(authControllerProvider.notifier);
    try {
      if (_avatarBytes case final bytes? when _avatarUrl == null) {
        final result = await notifier.uploadAvatar(
          bytes: bytes,
          fileName: _avatarFileName!,
        );
        if (!mounted) return;
        if (result.url == null) {
          _showSnack(
            'No se pudo guardar la foto. Inténtalo de nuevo.',
            bg: AppColors.danger,
          );
          return;
        }
        _avatarUrl = result.url;
      }
      if (parseWeightEntry(_weightController.text) case final weight?) {
        await saveWeightEntry(owner, weight);
      }
      if (!mounted || ref.read(authControllerProvider).user?.id != owner) {
        return;
      }
      await notifier.completeProfile(
        displayName: _nameController.text.trim(),
        alias: normalizeProfileAlias(_aliasController.text),
        heightCm: int.tryParse(_heightController.text.trim()),
        avatarUrl: _avatarUrl,
      );
    } on Exception {
      _showSnack(
        'No se pudieron guardar tus datos. Inténtalo de nuevo.',
        bg: AppColors.danger,
      );
      return;
    } finally {
      if (mounted) setState(() => _saving = false);
    }
    if (!mounted) return;
    final state = ref.read(authControllerProvider);
    if (state.status == AuthStatus.authenticated &&
        state.user?.isProfileComplete == true) {
      _showSnack(
        'Perfil completado. Bienvenido a RivalFit!',
        bg: AppColors.success,
      );
      context.go('/home');
    } else {
      _showSnack(
        state.errorMessage ?? 'Error al guardar el perfil',
        bg: AppColors.danger,
      );
      notifier.clearError();
    }
  }

  void _showSnack(String message, {Color bg = AppColors.carbon}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: bg,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  // ─────────────────────── Build ───────────────────────

  @override
  Widget build(BuildContext context) {
    // watch dispara rebuild cuando el estado de auth cambia
    // (ej. loading → authenticated) para que _fetching se recalcule.
    ref.watch(authControllerProvider);
    return PopScope(
      canPop: _step == 1 && !_saving && !_uploadingAvatar,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (_step > 1 && !_saving) _goTo(_step - 1);
      },
      child: Scaffold(
        backgroundColor: AppColors.iceBackground,
        resizeToAvoidBottomInset: true,
        body: _fetching
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.volt),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  // Fondo limpio con gradiente extremadamente sutil
                  const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [Colors.white, AppColors.iceBackground],
                      ),
                    ),
                  ),
                  SafeArea(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildTopBar(),
                          const SizedBox(height: 10),

                          // Stepper numerado (tap para ir al paso)
                          StepIndicator(
                            currentStep: _step,
                            accent: AppColors.volt,
                            onStepTap: (step) => _goTo(step),
                          ),
                          SizedBox(height: _step > 1 ? 28 : 16),

                          // Header con número ghost + título
                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder: (child, anim) => FadeTransition(
                              opacity: CurvedAnimation(
                                parent: anim,
                                curve: Curves.easeOut,
                              ),
                              child: child,
                            ),
                            child: KeyedSubtree(
                              key: ValueKey('h$_step'),
                              child: _buildStepHeader(),
                            ),
                          ),
                          const SizedBox(height: 4),

                          // Contenido del paso
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 300),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              transitionBuilder: (child, anim) {
                                final curved = CurvedAnimation(
                                  parent: anim,
                                  curve: Curves.easeOutCubic,
                                );
                                return FadeTransition(
                                  opacity: curved,
                                  child: SlideTransition(
                                    position: Tween<Offset>(
                                      begin: const Offset(0.04, 0.03),
                                      end: Offset.zero,
                                    ).animate(curved),
                                    child: child,
                                  ),
                                );
                              },
                              child: KeyedSubtree(
                                key: ValueKey(_step),
                                child: _buildStepContent(),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),

                          // CTA
                          _buildCta(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  // ─────────────────────── Header ───────────────────────

  /// Número de paso en ghosting grande (02) + título bold + subtítulo.
  Widget _buildStepHeader() {
    const headers = [
      ('Tu perfil', 'Tu nombre, alias y foto aparecerán en tu perfil.'),
      (
        'Tus métricas',
        'Puedes agregar tu estatura o registrar tu primer peso en Progreso.',
      ),
      (
        'Tu objetivo semanal',
        'Completa $weeklySessionGoal sesiones y sigue tu avance en Progreso.',
      ),
    ];
    final (title, subtitle) = headers[_step - 1];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            color: AppColors.carbon,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            height: 1.1,
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: AppColors.grayMain.withValues(alpha: 0.9),
            fontSize: 13,
            height: 1.4,
          ),
        ),
      ],
    );
  }

  // ─────────────────────── Contenido por paso ───────────────────────

  Widget _buildStepContent() => switch (_step) {
    1 => Form(
      key: _identity,
      child: ListView(
        children: [
          Center(
            child: AvatarSelector(
              image: _avatarProvider(),
              initials: _initials,
              uploading: _uploadingAvatar,
              onTap: _pickAvatar,
              radius: 46,
            ),
          ),
          Center(
            child: TextButton(
              onPressed: _pickAvatar,
              child: const Text('Elegir foto'),
            ),
          ),
          _field(
            _nameController,
            'Nombre',
            maxLength: 50,
            validator: (value) =>
                (value ?? '').trim().isEmpty ? 'Escribe tu nombre' : null,
          ),
          const SizedBox(height: 12),
          _field(
            _aliasController,
            'Alias',
            maxLength: 30,
            validator: validateProfileAlias,
          ),
        ],
      ),
    ),
    2 => Form(
      key: _metrics,
      child: ListView(
        children: [
          _field(
            _heightController,
            'Estatura (cm)',
            keyboard: TextInputType.number,
            validator: (value) =>
                (value ?? '').trim().isEmpty ||
                    (int.tryParse(value!.trim()) ?? 0) > 0
                ? null
                : 'Escribe una estatura válida',
          ),
          const SizedBox(height: 16),
          _field(
            _weightController,
            'Peso inicial (kg)',
            keyboard: const TextInputType.numberWithOptions(decimal: true),
            validator: (value) =>
                (value ?? '').trim().isEmpty || parseWeightEntry(value!) != null
                ? null
                : 'Escribe un peso válido',
          ),
        ],
      ),
    ),
    _ => const Align(
      alignment: Alignment.topCenter,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 28),
        child: Icon(
          Icons.calendar_today_rounded,
          color: AppColors.carbon,
          size: 64,
        ),
      ),
    ),
  };

  Widget _field(
    TextEditingController controller,
    String label, {
    int? maxLength,
    TextInputType? keyboard,
    required FormFieldValidator<String> validator,
  }) => TextFormField(
    controller: controller,
    maxLength: maxLength,
    keyboardType: keyboard,
    validator: validator,
    style: const TextStyle(color: AppColors.carbon),
    decoration: InputDecoration(
      labelText: label,
      labelStyle: const TextStyle(color: AppColors.grayMain),
      filled: true,
      fillColor: Colors.white,
      border: const OutlineInputBorder(),
    ),
  );

  Widget _buildTopBar() {
    return Row(
      children: [
        const Spacer(),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.subtleBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.04),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: TextButton(
            onPressed: _saving || _uploadingAvatar ? null : _handleSkip,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.grayMain,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Omitir',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ),
        ),
      ],
    );
  }

  // ─────────────────────── CTA ───────────────────────

  Widget _buildCta() {
    if (_step == 1) {
      return VoltButton(
        text: 'Continuar',
        backgroundColor: AppColors.carbon,
        textColor: Colors.white,
        icon: Icons.arrow_forward,
        onPressed: _uploadingAvatar ? null : () => _goTo(2),
      );
    }
    if (_step == 2) {
      return VoltButton(
        text: 'Continuar',
        backgroundColor: AppColors.carbon,
        textColor: Colors.white,
        icon: Icons.arrow_forward,
        onPressed: () => _goTo(3),
      );
    }
    return VoltButton(
      text: 'Empezar a entrenar',
      backgroundColor: AppColors.carbon,
      textColor: Colors.white,
      icon: Icons.arrow_forward,
      iconColor: AppColors.volt,
      isLoading: _saving,
      onPressed: _saving ? null : _handleSave,
    );
  }
}
