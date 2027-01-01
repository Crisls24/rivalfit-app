import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

import '../legal_details.dart';
import '../legal_permission.dart';
import '../legal_texts.dart';
import 'legal_page.dart';

/// One checkbox per [LegalPermission]. The names of both texts open them.
class LegalConsent extends ConsumerStatefulWidget {
  const LegalConsent({
    super.key,
    this.permission = LegalPermission.legal,
    required this.accepted,
    required this.onChanged,
    this.dark = false,
  });

  final LegalPermission permission;
  final bool accepted;
  final ValueChanged<bool>? onChanged;
  final bool dark;

  @override
  ConsumerState<LegalConsent> createState() => _LegalConsentState();
}

class _LegalConsentState extends ConsumerState<LegalConsent> {
  late final _links = {
    for (final document in LegalDocument.values)
      document: TapGestureRecognizer()
        ..onTap = () => openLegalDocument(context, document),
  };

  @override
  void dispose() {
    for (final link in _links.values) {
      link.dispose();
    }
    super.dispose();
  }

  void _toggle() => widget.onChanged?.call(!widget.accepted);

  @override
  Widget build(BuildContext context) {
    final color = widget.dark ? AppColors.textGray : AppColors.carbon;
    TextSpan link(LegalDocument document) => TextSpan(
      text: document.title,
      style: TextStyle(
        color: widget.dark ? AppColors.primary : AppColors.carbon,
        fontWeight: FontWeight.w700,
        decoration: TextDecoration.underline,
        decorationColor: widget.dark ? AppColors.primary : AppColors.carbon,
      ),
      recognizer: _links[document],
    );
    final pieces = widget.permission.text.split(RegExp('[{}]'));
    final label = pieces
        .map(
          (piece) => switch (piece) {
            'terms' => LegalDocument.terms.title,
            'privacy' => LegalDocument.privacy.title,
            _ => piece,
          },
        )
        .join();
    final row = Row(
      children: [
        Checkbox(
          value: widget.accepted,
          onChanged: widget.onChanged == null ? null : (_) => _toggle(),
          semanticLabel: label,
          activeColor: AppColors.primary,
          checkColor: Colors.black,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
          side: BorderSide(color: color, width: 1.5),
        ),
        Expanded(
          child: GestureDetector(
            onTap: _toggle,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    style: TextStyle(color: color, fontSize: 13, height: 1.5),
                    children: [
                      for (final piece in pieces)
                        switch (piece) {
                          'terms' => link(LegalDocument.terms),
                          'privacy' => link(LegalDocument.privacy),
                          _ => TextSpan(text: piece),
                        },
                    ],
                  ),
                ),
                if (ref.watch(legalVersionProvider) == null)
                  Text(
                    'Son borradores: tu aceptación no se guarda.',
                    style: TextStyle(
                      color: widget.dark
                          ? const Color(0xFFFFC46B)
                          : AppColors.grayMain,
                      fontSize: 12,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: row,
    );
  }
}
