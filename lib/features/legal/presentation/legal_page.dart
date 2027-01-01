import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

import '../legal_details.dart';
import '../legal_texts.dart';

Future<void> openLegalDocument(BuildContext context, LegalDocument document) =>
    Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => LegalPage(document: document)),
    );

/// Shows the Terms or the Privacy Notice, with a warning while it is a draft.
class LegalPage extends ConsumerWidget {
  const LegalPage({super.key, required this.document});

  final LegalDocument document;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(legalVersionProvider) == null;
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Scaffold(
        backgroundColor: AppColors.base,
        appBar: AppBar(
          backgroundColor: AppColors.base,
          title: Text(
            document.title,
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            children: [
              if (draft)
                Container(
                  margin: const EdgeInsets.only(bottom: 16),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFE9C7),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Text(
                    'Borrador. Todavía no es válido y nadie puede aceptarlo.',
                    style: TextStyle(
                      color: AppColors.carbon,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              for (final block in document.text.trim().split('\n\n'))
                for (final line in block.split('\n')) _Line(line),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line(this.line);
  final String line;

  static const _body = TextStyle(
    color: AppColors.carbon,
    fontSize: 15,
    height: 1.5,
  );

  @override
  Widget build(BuildContext context) {
    if (line.startsWith('## ')) {
      return Padding(
        padding: const EdgeInsets.only(top: 16, bottom: 6),
        child: Semantics(
          header: true,
          child: Text(
            line.substring(3),
            style: _body.copyWith(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
      );
    }
    if (line.startsWith('- ')) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 4, right: 10),
              child: Text('•', style: _body),
            ),
            Expanded(child: _rich(line.substring(2))),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _rich(line),
    );
  }

  /// Every second piece between ** is bold.
  Widget _rich(String text) => Text.rich(
    TextSpan(
      style: _body,
      children: [
        for (final (index, piece) in text.split('**').indexed)
          TextSpan(
            text: piece,
            style: index.isOdd
                ? const TextStyle(fontWeight: FontWeight.w700)
                : null,
          ),
      ],
    ),
  );
}
