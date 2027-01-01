import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/home/presentation/tabs/settings_view.dart';

import '../legal_details.dart';
import 'legal_consent.dart';

/// Shown by the router to anyone signed in who has not accepted the current
/// version: with Google or Facebook, or from an older account.
class AcceptTermsPage extends ConsumerStatefulWidget {
  const AcceptTermsPage({super.key});

  @override
  ConsumerState<AcceptTermsPage> createState() => _AcceptTermsPageState();
}

class _AcceptTermsPageState extends ConsumerState<AcceptTermsPage> {
  bool _accepted = false;
  bool _saving = false;
  String? _error;

  Future<void> _accept() async {
    final version = ref.read(legalVersionProvider);
    if (version == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    // Once it is saved, the router leaves this page.
    final saved = await ref
        .read(authControllerProvider.notifier)
        .acceptLegal(version);
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (!saved) {
        _error =
            'No pudimos guardar tu respuesta. Revisa tu conexión e '
            'inténtalo de nuevo.';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final updated = ref.watch(
      authControllerProvider.select((s) => s.user?.legalVersion != null),
    );
    return Theme(
      data: ThemeData.light(useMaterial3: true),
      child: Scaffold(
        backgroundColor: AppColors.base,
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.description_outlined,
                    size: 52,
                    color: AppColors.carbon,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    updated ? 'Actualizamos los términos' : 'Antes de seguir',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: AppColors.carbon,
                      fontSize: 25,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Lee las reglas de Retaly y cómo cuidamos tus datos. '
                    'Necesitamos que las aceptes para usar la app.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.grayMain,
                      fontSize: 15,
                      height: 1.45,
                    ),
                  ),
                  const SizedBox(height: 24),
                  LegalConsent(
                    accepted: _accepted,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _accepted = value),
                  ),
                  if (_error case final error?) ...[
                    const SizedBox(height: 12),
                    Text(
                      error,
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ],
                  const SizedBox(height: 20),
                  FilledButton(
                    onPressed: _accepted && !_saving ? _accept : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.carbon,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                    ),
                    child: Text(_saving ? 'Guardando…' : 'Aceptar y seguir'),
                  ),
                  TextButton(
                    onPressed: _saving
                        ? null
                        : () => Navigator.of(context).push<void>(
                            MaterialPageRoute(
                              builder: (_) => const SettingsView(),
                            ),
                          ),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.grayMain,
                    ),
                    child: const Text(
                      'Cerrar sesión o eliminar mi cuenta',
                      textAlign: TextAlign.center,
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
}
