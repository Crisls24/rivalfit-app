import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

import 'primary_button.dart';

/// The server sends 6 digits today and may send 8 later.
bool isOtpLength(int length) => length == 6 || length == 8;

/// One field for the code of the email, with its button.
///
/// A code that arrives whole (pasted, suggested by the keyboard or from the
/// link of the email) is checked at once, and so is the eighth digit. Six typed
/// digits wait for the button, because two more may be coming.
class OtpCodeInput extends StatefulWidget {
  const OtpCodeInput({
    super.key,
    this.isVerifying = false,
    this.errorText,
    this.initialCode,
    this.onChanged,
    this.onCompleted,
  });

  /// Locks the field while the server answers.
  final bool isVerifying;

  /// When it appears, the field shakes and is cleared.
  final String? errorText;

  /// Code of the link in the email. It is checked as soon as it is shown.
  final String? initialCode;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onCompleted;

  @override
  State<OtpCodeInput> createState() => _OtpCodeInputState();
}

class _OtpCodeInputState extends State<OtpCodeInput>
    with SingleTickerProviderStateMixin {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  late final _shake = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 400),
    lowerBound: -1,
    upperBound: 1,
    value: 0,
  );
  int _typed = 0;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialCode;
    final arrived = initial != null && isOtpLength(initial.length);
    if (arrived) {
      _controller.text = initial;
      _typed = initial.length;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      arrived ? _submit() : _focusNode.requestFocus();
    });
  }

  @override
  void didUpdateWidget(covariant OtpCodeInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.errorText == null && widget.errorText != null) {
      _controller.clear();
      _typed = 0;
      _shake.forward(from: 0).whenComplete(() {
        if (mounted) _focusNode.requestFocus();
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _focusNode.dispose();
    _shake.dispose();
    super.dispose();
  }

  void _onChanged(String code) {
    final arrivedWhole = code.length - _typed > 1 && isOtpLength(code.length);
    final grew = code.length > _typed;
    setState(() => _typed = code.length);
    widget.onChanged?.call(code);
    if (arrivedWhole || (grew && code.length == 8)) _submit();
  }

  void _submit() {
    if (widget.isVerifying || !isOtpLength(_controller.text.length)) return;
    widget.onCompleted?.call(_controller.text);
  }

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );
    final isError = widget.errorText != null;

    return Column(
      children: [
        AnimatedBuilder(
          animation: _shake,
          builder: (context, child) => Transform.translate(
            offset: Offset(_shake.value * 6, 0),
            child: child,
          ),
          child: TextField(
            controller: _controller,
            focusNode: _focusNode,
            onChanged: _onChanged,
            onSubmitted: (_) => _submit(),
            readOnly: widget.isVerifying,
            textAlign: TextAlign.center,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(8),
            ],
            cursorColor: AppColors.primary,
            style: const TextStyle(
              color: AppColors.textWhite,
              fontSize: 26,
              fontWeight: FontWeight.w700,
              letterSpacing: 8,
            ),
            decoration: InputDecoration(
              hintText: 'Código',
              hintStyle: const TextStyle(
                color: AppColors.textGray,
                fontSize: 16,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
              ),
              filled: true,
              fillColor: AppColors.inputBackground,
              enabledBorder: border(
                isError ? AppColors.danger : AppColors.inputBorder,
              ),
              focusedBorder: border(
                isError ? AppColors.danger : AppColors.primary,
                1.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        PrimaryButton(
          text: 'Verificar código',
          isLoading: widget.isVerifying,
          onPressed: widget.isVerifying || !isOtpLength(_typed)
              ? null
              : _submit,
        ),
      ],
    );
  }
}
