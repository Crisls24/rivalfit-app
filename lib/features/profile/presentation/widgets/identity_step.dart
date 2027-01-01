import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart'
    show FigureChoice;
import 'package:rivalfit/features/home/presentation/widgets/body_figure_sheet.dart'
    show figureAudience;

import '../../domain/body_limits.dart';
import '../profile_alias.dart';
import 'avatar_selector.dart';

/// Paso 1 — Identidad en una sola pantalla: Rival Card interactiva (avatar +
/// vista previa fusionadas) y tres campos compactos. Todo el estado viene de
/// [CompleteProfilePage]; la tarjeta se actualiza en vivo al escribir.
class IdentityStep extends StatelessWidget {
  final ImageProvider? avatarImage;
  final String initials;
  final bool uploading;
  final VoidCallback onPickAvatar;

  final TextEditingController nameController;
  final FocusNode nameFocusNode;
  final bool nameFocused;
  final VoidCallback onNameChanged;
  final VoidCallback onUnfocus;

  final TextEditingController aliasController;
  final FocusNode aliasFocusNode;
  final bool aliasFocused;
  final String aliasError;
  final AliasAvailability aliasAvailability;
  final VoidCallback onRetryAliasCheck;
  final VoidCallback onAliasChanged;

  final TextEditingController ageController;
  final FocusNode ageFocusNode;
  final bool ageFocused;
  final bool hasAge;
  final VoidCallback onAgeChanged;
  final VoidCallback onAgeUnfocus;

  final FigureChoice? figure;
  final ValueChanged<FigureChoice> onFigureChanged;

  const IdentityStep({
    super.key,
    required this.avatarImage,
    required this.initials,
    required this.uploading,
    required this.onPickAvatar,
    required this.nameController,
    required this.nameFocusNode,
    required this.nameFocused,
    required this.onNameChanged,
    required this.onUnfocus,
    required this.aliasController,
    required this.aliasFocusNode,
    required this.aliasFocused,
    required this.aliasError,
    required this.aliasAvailability,
    required this.onRetryAliasCheck,
    required this.onAliasChanged,
    required this.ageController,
    required this.ageFocusNode,
    required this.ageFocused,
    required this.hasAge,
    required this.onAgeChanged,
    required this.onAgeUnfocus,
    required this.figure,
    required this.onFigureChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _RivalCard(
          image: avatarImage,
          initials: initials,
          uploading: uploading,
          onTap: onPickAvatar,
          name: nameController.text.trim(),
          alias: aliasController.text.trim(),
        )
            .animate()
            .fadeIn(duration: 260.ms, curve: Curves.easeOut)
            .slideY(begin: 0.04, end: 0, duration: 280.ms),
        const SizedBox(height: 12),
        _NameField(
          controller: nameController,
          focusNode: nameFocusNode,
          focused: nameFocused,
          onChanged: onNameChanged,
          onUnfocus: onUnfocus,
        )
            .animate(delay: 50.ms)
            .fadeIn(duration: 240.ms, curve: Curves.easeOut),
        const SizedBox(height: 9),
        _AliasField(
          controller: aliasController,
          focusNode: aliasFocusNode,
          focused: aliasFocused,
          error: aliasError,
          availability: aliasAvailability,
          onRetry: onRetryAliasCheck,
          onChanged: onAliasChanged,
          onUnfocus: onUnfocus,
        )
            .animate(delay: 90.ms)
            .fadeIn(duration: 240.ms, curve: Curves.easeOut),
        const SizedBox(height: 9),
        _AgeField(
          controller: ageController,
          focusNode: ageFocusNode,
          focused: ageFocused,
          hasAge: hasAge,
          onChanged: onAgeChanged,
          onUnfocus: onAgeUnfocus,
        )
            .animate(delay: 130.ms)
            .fadeIn(duration: 240.ms, curve: Curves.easeOut),
        const SizedBox(height: 9),
        _FigureField(selected: figure, onChanged: onFigureChanged)
            .animate(delay: 170.ms)
            .fadeIn(duration: 240.ms, curve: Curves.easeOut),
      ],
    );
  }
}

class _RivalCard extends StatelessWidget {
  final ImageProvider? image;
  final String initials;
  final bool uploading;
  final VoidCallback onTap;
  final String name;
  final String alias;

  const _RivalCard({
    required this.image,
    required this.initials,
    required this.uploading,
    required this.onTap,
    required this.name,
    required this.alias,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.subtleBorder),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 14,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        children: [
          AvatarSelector(
            image: image,
            initials: initials,
            uploading: uploading,
            onTap: onTap,
            radius: 30,
            initialsBackground: AppColors.volt.withValues(alpha: 0.28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'ASÍ TE VERÁN TUS RIVALES',
                  style: TextStyle(
                    color: AppColors.grayMain.withValues(alpha: 0.75),
                    fontSize: 8.5,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  name.isEmpty ? 'Tu nombre' : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.carbon,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  '@${alias.isEmpty ? 'tu_alias' : alias}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.grayMain,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            decoration: BoxDecoration(
              color: AppColors.volt,
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Text(
              'RIVAL',
              style: TextStyle(
                color: Colors.black,
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactField extends StatelessWidget {
  final String label;
  final String? trailing;
  final Color? trailingColor;
  final VoidCallback? onTrailingTap;
  final bool focused;
  final bool error;
  final Widget leading;
  final Widget field;
  final Widget? status;
  final CrossAxisAlignment alignment;

  const _CompactField({
    required this.label,
    this.trailing,
    this.trailingColor,
    this.onTrailingTap,
    required this.focused,
    this.error = false,
    required this.leading,
    required this.field,
    this.status,
    this.alignment = CrossAxisAlignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: error
              ? AppColors.danger
              : focused
                  ? AppColors.carbon
                  : AppColors.subtleBorder,
          width: error || focused ? 1.6 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: error ? AppColors.danger : AppColors.carbon,
                  fontSize: 9.5,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.1,
                ),
              ),
              const Spacer(),
              if (trailing != null)
                GestureDetector(
                  onTap: onTrailingTap,
                  child: Text(
                    trailing!,
                    style: TextStyle(
                      color: trailingColor ??
                          AppColors.grayMain.withValues(alpha: 0.75),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: alignment,
            children: [
              leading,
              const SizedBox(width: 10),
              Expanded(child: field),
              if (status != null) ...[
                const SizedBox(width: 6),
                status!,
              ],
            ],
          ),
        ],
      ),
    );
  }
}

Widget _fieldIcon(IconData icon, {bool error = false}) => Container(
      width: 28,
      height: 28,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: (error ? AppColors.danger : AppColors.carbon)
            .withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(
        icon,
        color: error ? AppColors.danger : AppColors.carbon,
        size: 16,
      ),
    );

class _NameField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final VoidCallback onChanged;
  final VoidCallback onUnfocus;

  const _NameField({
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.onChanged,
    required this.onUnfocus,
  });

  @override
  Widget build(BuildContext context) {
    return _CompactField(
      label: 'NOMBRE',
      trailing: '${controller.text.length} / 25',
      focused: focused,
      leading: _fieldIcon(Icons.person_outline),
      field: TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.next,
        maxLength: 25,
        onChanged: (_) => onChanged(),
        onTapOutside: (_) => onUnfocus(),
        style: const TextStyle(
          color: AppColors.carbon,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
        cursorColor: AppColors.carbon,
        decoration: InputDecoration(
          counterText: '',
          hintText: 'Tu nombre',
          hintStyle: TextStyle(
            color: AppColors.carbon.withValues(alpha: 0.25),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
      ),
    );
  }
}

class _AliasField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final String error;
  final AliasAvailability availability;
  final VoidCallback onRetry;
  final VoidCallback onChanged;
  final VoidCallback onUnfocus;

  const _AliasField({
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.error,
    required this.availability,
    required this.onRetry,
    required this.onChanged,
    required this.onUnfocus,
  });

  @override
  Widget build(BuildContext context) {
    final taken = availability == AliasAvailability.taken;
    final checkError = availability == AliasAvailability.error;
    final hasFormatError = error.isNotEmpty && !taken;
    final isError = taken || checkError || hasFormatError;

    String? feedbackText;
    Color? feedbackColor;
    IconData? feedbackIcon;
    if (taken) {
      feedbackText = 'En uso';
      feedbackColor = AppColors.danger;
      feedbackIcon = Icons.error_outline_rounded;
    } else if (hasFormatError) {
      feedbackText = 'Inválido';
      feedbackColor = AppColors.danger;
      feedbackIcon = Icons.error_outline_rounded;
    } else if (checkError) {
      feedbackText = 'Reintentar';
      feedbackColor = AppColors.danger;
      feedbackIcon = Icons.refresh_rounded;
    } else if (availability == AliasAvailability.available) {
      feedbackText = 'Disponible';
      feedbackColor = AppColors.success;
      feedbackIcon = Icons.check_circle_rounded;
    }

    return _CompactField(
      label: '@USUARIO',
      trailing: '${controller.text.length} / 30',
      focused: focused,
      error: isError,
      onTrailingTap: checkError ? onRetry : null,
      leading: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.carbon.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(9),
        ),
        child: const Text(
          '@',
          style: TextStyle(
            color: AppColors.carbon,
            fontSize: 16,
            fontWeight: FontWeight.w900,
          ),
        ),
      ),
      field: TextField(
        controller: controller,
        focusNode: focusNode,
        textInputAction: TextInputAction.next,
        maxLength: 30,
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[a-zA-Z0-9_]')),
        ],
        onChanged: (_) => onChanged(),
        onTapOutside: (_) => onUnfocus(),
        style: const TextStyle(
          color: AppColors.carbon,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
        cursorColor: AppColors.carbon,
        decoration: InputDecoration(
          counterText: '',
          hintText: 'tu_alias',
          hintStyle: TextStyle(
            color: AppColors.carbon.withValues(alpha: 0.25),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
      ),
      status: feedbackText == null
          ? null
          : GestureDetector(
              onTap: checkError ? onRetry : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    feedbackIcon,
                    size: 13,
                    color: feedbackColor,
                  ),
                  const SizedBox(width: 3),
                  Text(
                    feedbackText,
                    style: TextStyle(
                      color: feedbackColor,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}

class _FigureField extends StatelessWidget {
  final FigureChoice? selected;
  final ValueChanged<FigureChoice> onChanged;

  const _FigureField({required this.selected, required this.onChanged});

  @override
  Widget build(BuildContext context) => _CompactField(
    label: 'ERES',
    trailing: 'Requerido',
    focused: false,
    alignment: CrossAxisAlignment.start,
    leading: Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _fieldIcon(Icons.accessibility_new_rounded),
    ),
    field: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final choice in FigureChoice.values)
              ChoiceChip(
                label: Text(choice.label),
                selected: choice == selected,
                onSelected: (_) => onChanged(choice),
                showCheckmark: false,
                selectedColor: AppColors.carbon,
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: choice == selected
                      ? AppColors.carbon
                      : AppColors.subtleBorder,
                ),
                labelStyle: TextStyle(
                  color: choice == selected ? Colors.white : AppColors.carbon,
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
          ],
        ),
        const SizedBox(height: 2),
        const Text(
          'Es para el dibujo de tu mapa muscular. $figureAudience '
          'Puedes cambiarla en Ajustes.',
          style: TextStyle(
            color: AppColors.grayMain,
            fontSize: 11.5,
            height: 1.35,
          ),
        ),
      ],
    ),
  );
}

class _AgeField extends StatelessWidget {
  final TextEditingController controller;
  final FocusNode focusNode;
  final bool focused;
  final bool hasAge;
  final VoidCallback onChanged;
  final VoidCallback onUnfocus;

  const _AgeField({
    required this.controller,
    required this.focusNode,
    required this.focused,
    required this.hasAge,
    required this.onChanged,
    required this.onUnfocus,
  });

  @override
  Widget build(BuildContext context) {
    final hasText = controller.text.trim().isNotEmpty;
    final error = hasText && !hasAge;

    return _CompactField(
      label: 'EDAD',
      trailing: error
          ? 'Ingresa ${BodyLimits.minAge}+'
          : 'Requerido (${BodyLimits.minAge}+) • Privado',
      trailingColor: error ? AppColors.danger : null,
      focused: focused,
      error: error,
      leading: _fieldIcon(Icons.cake_outlined, error: error),
      field: TextField(
        controller: controller,
        focusNode: focusNode,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        maxLength: 3,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        onChanged: (_) => onChanged(),
        onTapOutside: (_) => onUnfocus(),
        style: const TextStyle(
          color: AppColors.carbon,
          fontSize: 17,
          fontWeight: FontWeight.w800,
        ),
        cursorColor: AppColors.carbon,
        decoration: InputDecoration(
          counterText: '',
          hintText: 'Tu edad',
          hintStyle: TextStyle(
            color: AppColors.carbon.withValues(alpha: 0.25),
            fontSize: 17,
            fontWeight: FontWeight.w700,
          ),
          border: InputBorder.none,
          enabledBorder: InputBorder.none,
          focusedBorder: InputBorder.none,
          contentPadding: EdgeInsets.zero,
          isDense: true,
        ),
      ),
    );
  }
}
