import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/app/widgets/app_card.dart';
import 'package:rivalfit/features/auth/presentation/controllers/auth_controller.dart';
import 'package:rivalfit/features/profile/presentation/weight_history.dart';

class WeightHistoryCard extends ConsumerWidget {
  const WeightHistoryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final history = ref.watch(weightHistoryProvider);
    final user = ref.watch(authControllerProvider).user;
    if (user == null) return const SizedBox.shrink();
    return AppCard(
      showShadow: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Historial de peso',
            style: TextStyle(
              color: AppColors.carbon,
              fontWeight: FontWeight.w800,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          history.when(
            loading: () => const LinearProgressIndicator(),
            error: (_, _) => TextButton(
              onPressed: () => ref.invalidate(weightHistoryProvider),
              child: const Text('Reintentar carga del historial'),
            ),
            data: (entries) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (entries.isEmpty)
                  const Text(
                    'Aún no tienes registros.',
                    style: TextStyle(color: AppColors.grayMain),
                  )
                else
                  for (final entry in entries.take(3)) _WeightRow(entry: entry),
                if (entries.length > 3)
                  TextButton(
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      showDragHandle: true,
                      backgroundColor: Colors.white,
                      builder: (_) => SafeArea(
                        child: ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          itemCount: entries.length,
                          itemBuilder: (_, index) =>
                              _WeightRow(entry: entries[index]),
                        ),
                      ),
                    ),
                    child: const Text(
                      'Ver historial',
                      style: TextStyle(color: AppColors.carbon),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.carbon,
                  ),
                  onPressed: () async {
                    final saved = await showDialog<bool>(
                      context: context,
                      builder: (_) => _RegisterWeight(userId: user.id),
                    );
                    if (saved == true && context.mounted) {
                      ref.invalidate(weightHistoryProvider);
                    }
                  },
                  icon: const Icon(Icons.add),
                  label: Text(
                    entries.isEmpty
                        ? 'Agregar primer registro'
                        : 'Registrar peso',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeightRow extends StatelessWidget {
  const _WeightRow({required this.entry});
  final WeightEntry entry;

  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(
      '${entry.kg} kg',
      style: const TextStyle(
        color: AppColors.carbon,
        fontWeight: FontWeight.w700,
      ),
    ),
    trailing: Text(
      MaterialLocalizations.of(context).formatShortDate(entry.day),
      style: const TextStyle(color: AppColors.grayMain),
    ),
  );
}

class _RegisterWeight extends StatefulWidget {
  const _RegisterWeight({required this.userId});
  final String userId;

  @override
  State<_RegisterWeight> createState() => _RegisterWeightState();
}

class _RegisterWeightState extends State<_RegisterWeight> {
  String _input = '';
  String? _error;
  bool _saving = false;

  Future<void> _save() async {
    final kg = parseWeightEntry(_input);
    if (kg == null) {
      setState(() => _error = 'Escribe un peso válido');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await saveWeightEntry(widget.userId, kg);
      if (mounted) Navigator.pop(context, true);
    } on Exception {
      if (mounted) {
        setState(() => _error = 'No se pudo guardar. Inténtalo de nuevo.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: const Text('Registrar peso de hoy'),
      content: TextField(
        autofocus: true,
        enabled: !_saving,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        onChanged: (value) => _input = value,
        decoration: InputDecoration(
          labelText: 'Peso',
          suffixText: 'kg',
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.volt,
            foregroundColor: AppColors.carbon,
            minimumSize: const Size(88, 44),
          ),
          onPressed: _saving ? null : _save,
          child: Text(_saving ? 'Guardando…' : 'Guardar'),
        ),
      ],
    ),
  );
}
