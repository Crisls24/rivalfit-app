import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/legal/legal_details.dart';
import 'package:rivalfit/features/legal/legal_permission.dart';

import '../../domain/body_limits.dart';
import '../profile_alias.dart';
import '../profile_welcome.dart';
import '../weight_history.dart';
import '../widgets/identity_step.dart';
import '../widgets/metrics_step.dart';
import '../widgets/step_indicator.dart';
import '../widgets/volt_button.dart';

class CompleteProfilePage extends ConsumerStatefulWidget {
  const CompleteProfilePage({super.key});

  @override
  ConsumerState<CompleteProfilePage> createState() =>
      _CompleteProfilePageState();
}

class _CompleteProfilePageState extends ConsumerState<CompleteProfilePage> {
  final _nameController = TextEditingController();
  final _nameFocusNode = FocusNode();
  bool _nameFocused = false;

  final _aliasController = TextEditingController();
  final _aliasFocusNode = FocusNode();
  bool _aliasFocused = false;
  bool _aliasTouched = false;
  String? _debouncedAlias;
  Timer? _aliasDebounce;

  final _ageController = TextEditingController();
  final _ageFocusNode = FocusNode();
  bool _ageFocused = false;
  FigureChoice? _figure;
  bool _healthAllowed = false;

  int _step = 1;
  final _weightController = TextEditingController();
  final _heightController = TextEditingController();
  FitnessLevel _fitnessLevel = FitnessLevel.beginner;

  Uint8List? _avatarBytes;
  String? _avatarUrl;
  bool _uploadingAvatar = false;
  bool _saving = false;
  AliasAvailability _aliasAvailability = AliasAvailability.checking;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authControllerProvider).user;
    _nameController.text = user?.displayName ?? '';
    _aliasController.text = user?.alias ?? _suggestAlias(_nameController.text);
    _fitnessLevel = user?.fitnessLevel ?? FitnessLevel.beginner;
    _figure = user?.figureChoice;
    _debouncedAlias = normalizeProfileAlias(_aliasController.text);
    _nameFocusNode.addListener(_onFocusChange);
    _aliasFocusNode.addListener(_onFocusChange);
    _ageFocusNode.addListener(_onFocusChange);
  }

  void _onFocusChange() {
    final name = _nameFocusNode.hasFocus;
    final alias = _aliasFocusNode.hasFocus;
    final age = _ageFocusNode.hasFocus;
    if (name != _nameFocused || alias != _aliasFocused || age != _ageFocused) {
      setState(() {
        _nameFocused = name;
        _aliasFocused = alias;
        _ageFocused = age;
      });
    }
  }

  @override
  void dispose() {
    _aliasDebounce?.cancel();
    _nameFocusNode.removeListener(_onFocusChange);
    _aliasFocusNode.removeListener(_onFocusChange);
    _ageFocusNode.removeListener(_onFocusChange);
    _nameFocusNode.dispose();
    _aliasFocusNode.dispose();
    _ageFocusNode.dispose();
    _nameController.dispose();
    _aliasController.dispose();
    _ageController.dispose();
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

  bool get _hasName {
    final name = _nameController.text.trim();
    return name.isNotEmpty && name.length <= 25;
  }

  int? get _age => BodyLimits.parseAge(_ageController.text);
  bool get _hasValidAge => _age != null;

  String get _alias => normalizeProfileAlias(
    _aliasController.text.isEmpty
        ? _nameController.text
        : _aliasController.text,
  );

  String? get _aliasFormatError =>
      _hasName ? validateProfileAlias(_alias) : null;

  bool get _step1Valid =>
      _hasName &&
      _hasValidAge &&
      _figure != null &&
      _aliasFormatError == null &&
      _aliasAvailability == AliasAvailability.available;

  bool get _hasMeasures =>
      _weightController.text.trim().isNotEmpty ||
      _heightController.text.trim().isNotEmpty;

  bool get _measuresValid =>
      (!_hasMeasures || _healthAllowed) &&
      BodyLimits.optionalWeightError(_weightController.text) == null &&
      BodyLimits.optionalHeightError(_heightController.text) == null;

  static String _suggestAlias(String name) {
    final cleaned = normalizeProfileAlias(name)
        .replaceAll(RegExp(r'[^a-z0-9_]'), '');
    if (cleaned.length < 3) return '';
    return cleaned.length > 30 ? cleaned.substring(0, 30) : cleaned;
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
    if (photo != null && photo.isNotEmpty) return NetworkImage(photo);
    return null;
  }

  void _goTo(int step) => setState(() => _step = step);

  void _scheduleAliasCheck() {
    _aliasDebounce?.cancel();
    final alias = normalizeProfileAlias(_aliasController.text);
    if (validateProfileAlias(alias) != null) {
      if (_debouncedAlias != alias) {
        setState(() => _debouncedAlias = alias);
      }
      return;
    }
    _aliasDebounce = Timer(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      setState(() => _debouncedAlias = alias);
    });
  }

  void _retryAliasCheck() {
    _aliasDebounce?.cancel();
    setState(() {
      _debouncedAlias = normalizeProfileAlias(_aliasController.text);
    });
    ref.invalidate(aliasAvailabilityProvider);
  }

  Future<void> _pickAvatar() async {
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
      _uploadingAvatar = true;
    });
    final result = await ref
        .read(authControllerProvider.notifier)
        .uploadAvatar(bytes: bytes, fileName: file.name);
    if (!mounted) return;
    setState(() {
      _uploadingAvatar = false;
      if (result.url != null) _avatarUrl = result.url;
    });
    if (result.url != null) {
      _showSnack('Foto de perfil actualizada', bg: AppColors.success);
    } else {
      _showSnack(
        'No se pudo subir la foto. ${result.error ?? 'Inténtalo de nuevo.'}',
      );
    }
  }

  Future<void> _handleContinue() async {
    FocusScope.of(context).unfocus();
    if (_step1Valid) _goTo(2);
  }

  Future<void> _handleFinish({bool omitMeasures = false}) async {
    if (_saving) return;
    FocusScope.of(context).unfocus();
    if (!_step1Valid) {
      _goTo(1);
      return;
    }
    if (!omitMeasures && !_measuresValid) return;
    setState(() => _saving = true);
    final notifier = ref.read(authControllerProvider.notifier);
    final userId = ref.read(authControllerProvider).user?.id;
    final weight = omitMeasures
        ? null
        : BodyLimits.parseWeight(_weightController.text);
    final height = omitMeasures
        ? null
        : BodyLimits.parseHeight(_heightController.text);
    final version = ref.read(legalVersionProvider);
    // The permission is on record before the data it allows.
    if (version != null && (weight != null || height != null)) {
      final saved = await notifier.acceptLegal(
        version,
        permissions: const {LegalPermission.health},
      );
      if (!mounted) return;
      if (!saved) {
        setState(() => _saving = false);
        _showSnack(
          'No se pudo guardar tu permiso. Inténtalo de nuevo.',
          bg: AppColors.danger,
        );
        return;
      }
    }
    if (weight != null) {
      try {
        if (userId == null) throw StateError('Sin sesión activa');
        await saveInitialWeight(userId, weight);
      } on Exception {
        if (!mounted) return;
        setState(() => _saving = false);
        _showSnack(
          'No se pudo guardar tu peso. Inténtalo de nuevo.',
          bg: AppColors.danger,
        );
        return;
      } on StateError {
        if (!mounted) return;
        setState(() => _saving = false);
        _showSnack(
          'Tu sesión cambió. Vuelve a iniciar sesión.',
          bg: AppColors.danger,
        );
        return;
      }
    }
    if (!mounted) return;
    if (userId == null || ref.read(authControllerProvider).user?.id != userId) {
      setState(() => _saving = false);
      _showSnack(
        'Tu sesión cambió. Vuelve a iniciar sesión.',
        bg: AppColors.danger,
      );
      return;
    }
    ref.read(newProfileWelcomeProvider.notifier).state = userId;
    await notifier.completeProfile(
      displayName: _nameController.text.trim(),
      ageYears: _age!,
      alias: _alias,
      fitnessLevel: _fitnessLevel,
      weightKg: weight,
      heightCm: height,
      avatarUrl: _avatarUrl,
      figureChoice: _figure,
    );
    if (!mounted) return;
    final state = ref.read(authControllerProvider);
    if (state.status == AuthStatus.authenticated &&
        state.user?.isProfileComplete == true) {
      setState(() => _saving = false);
      context.go('/home');
    } else {
      ref.read(newProfileWelcomeProvider.notifier).state = null;
      setState(() => _saving = false);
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

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authControllerProvider);
    final aliasAsync = ref.watch(
      aliasAvailabilityProvider((
        alias: _debouncedAlias ?? '',
        userId: auth.user?.id,
      )),
    );
    final normalizedAlias = normalizeProfileAlias(_alias);
    _aliasAvailability = _aliasFormatError != null
        ? AliasAvailability.checking
        : _debouncedAlias != normalizedAlias || aliasAsync.isLoading
        ? AliasAvailability.checking
        : aliasAsync.valueOrNull ?? AliasAvailability.checking;

    return PopScope(
      canPop: !_saving && _step == 1,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop || _saving) return;
        if (_step > 1) _goTo(_step - 1);
      },
      child: Scaffold(
        backgroundColor: Colors.white,
        resizeToAvoidBottomInset: true,
        body: _fetching
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.volt),
              )
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (_step == 2) _buildTopBar(),
                      StepIndicator(
                        currentStep: _step,
                        accent: AppColors.volt,
                        totalSteps: 2,
                      ),
                      const SizedBox(height: 14),
                      _buildStepHeader(),
                      const SizedBox(height: 14),
                      Expanded(
                        child: SingleChildScrollView(
                          physics: const ClampingScrollPhysics(),
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          child: _buildStepContent(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _buildCta(),
                    ],
                  ),
                ),
              ),
      ),
    );
  }

  Widget _buildStepHeader() {
    final (title, subtitle) = _step == 1
        ? ('Tu identidad', 'Configura cómo te verán en la liga.')
        : (
            'Tu punto de partida',
            'El peso inicia tu historial y ayuda a estimar las calorías. Puedes dejar las medidas en blanco.',
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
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
        const SizedBox(height: 5),
        Text(
          subtitle,
          style: TextStyle(
            color: AppColors.grayMain.withValues(alpha: 0.9),
            fontSize: 12.5,
            height: 1.35,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }

  Widget _buildStepContent() => switch (_step) {
    1 => IdentityStep(
      avatarImage: _avatarProvider(),
      initials: _initials,
      uploading: _uploadingAvatar,
      onPickAvatar: _pickAvatar,
      nameController: _nameController,
      nameFocusNode: _nameFocusNode,
      nameFocused: _nameFocused,
      onNameChanged: () {
        if (!_aliasTouched) {
          final suggested = _suggestAlias(_nameController.text);
          if (suggested.isNotEmpty) _aliasController.text = suggested;
        }
        _scheduleAliasCheck();
        setState(() {});
      },
      onUnfocus: () => FocusScope.of(context).unfocus(),
      aliasController: _aliasController,
      aliasFocusNode: _aliasFocusNode,
      aliasFocused: _aliasFocused,
      aliasError: _aliasFormatError ?? '',
      aliasAvailability: _aliasAvailability,
      onRetryAliasCheck: _retryAliasCheck,
      onAliasChanged: () {
        _aliasTouched = true;
        _scheduleAliasCheck();
        setState(() {});
      },
      ageController: _ageController,
      ageFocusNode: _ageFocusNode,
      ageFocused: _ageFocused,
      hasAge: _hasValidAge,
      onAgeChanged: () => setState(() {}),
      onAgeUnfocus: () => FocusScope.of(context).unfocus(),
      figure: _figure,
      onFigureChanged: (figure) => setState(() => _figure = figure),
    ),
    _ => MetricsStep(
      weightController: _weightController,
      heightController: _heightController,
      enabled: !_saving,
      healthAllowed: _healthAllowed,
      permissionMissing: _hasMeasures && !_healthAllowed,
      onHealthChanged: (value) => setState(() => _healthAllowed = value),
      fitnessLevel: _fitnessLevel,
      onMeasuresChanged: () => setState(() {}),
      onFitnessLevelChanged: (level) {
        if (!_saving) setState(() => _fitnessLevel = level);
      },
    ),
  };

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          IconButton(
            onPressed: _saving ? null : () => _goTo(1),
            icon: const Icon(Icons.arrow_back_rounded, color: AppColors.carbon),
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
          ),
          const Spacer(),
          TextButton(
            onPressed: _saving ? null : () => _handleFinish(omitMeasures: true),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.grayMain,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text(
              'Continuar sin medidas',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCta() {
    if (_step == 1) {
      return VoltButton(
        text: 'Continuar',
        backgroundColor: AppColors.carbon,
        textColor: Colors.white,
        icon: Icons.arrow_forward_rounded,
        iconColor: AppColors.volt,
        onPressed: _step1Valid ? _handleContinue : null,
      );
    }
    return VoltButton(
      text: 'Entrar a Retaly',
      backgroundColor: AppColors.carbon,
      textColor: Colors.white,
      icon: Icons.arrow_forward_rounded,
      iconColor: AppColors.volt,
      isLoading: _saving,
      onPressed: _measuresValid ? () => _handleFinish() : null,
    );
  }
}
