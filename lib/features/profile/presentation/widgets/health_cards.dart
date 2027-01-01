import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/features/auth/domain/entities/user.dart';

import '../../domain/healthy_weight.dart';
import '../../domain/weight_entry.dart';
import '../pages/edit_profile_page.dart';

const _ink = Color(0xFF4E6F00);
const _title = TextStyle(
  color: AppColors.carbon,
  fontSize: 16,
  fontWeight: FontWeight.w800,
);
const _body = TextStyle(color: AppColors.carbon, fontSize: 14, height: 1.35);
const _muted = TextStyle(color: AppColors.grayMain, fontSize: 13, height: 1.35);

const _under = Color(0xFF8FB8DE);
const _healthy = Color(0xFF8ABE00);
const _over = Color(0xFFF2C46D);
const _high = Color(0xFFE79A5B);

String _decimal(double value) => value.toStringAsFixed(1).replaceAll('.', ',');

/// Tells adults whether their latest weight is healthy for their height.
class HealthyWeightCard extends StatelessWidget {
  const HealthyWeightCard({
    super.key,
    required this.user,
    required this.latest,
    required this.loading,
    required this.failed,
    required this.now,
    required this.formatDate,
  });

  final User user;
  final WeightEntry? latest;
  final bool loading, failed;
  final DateTime now;
  final String Function(DateTime day) formatDate;

  @override
  Widget build(BuildContext context) {
    final age = user.ageYears;
    final result = HealthyWeight.of(kg: latest?.kg, heightCm: user.heightCm);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(child: Text('Tu IMC', style: _title)),
            // The adult ranges are not shown to anyone who may be a minor.
            if (age != null && age >= HealthyWeight.adultAge)
              IconButton(
                tooltip: 'Qué es el IMC',
                visualDensity: VisualDensity.compact,
                color: AppColors.grayMain,
                icon: const Icon(Icons.info_outline_rounded, size: 20),
                onPressed: () => _explain(context),
              ),
          ],
        ),
        if (age == null)
          ..._pending(
            context,
            'Agrega tu edad para saber si podemos calcularlo: los rangos '
            'son para personas adultas.',
            'Agregar edad',
            ProfileEditSection.age,
          )
        else if (age < HealthyWeight.adultAge)
          ..._pending(
            context,
            'Tu cuerpo sigue creciendo, así que los rangos de adultos no son '
            'para ti. Si tienes dudas sobre tu peso, habla con tu familia y '
            'con tu médico.',
            'Actualizar mi edad',
            ProfileEditSection.age,
          )
        else if (user.heightCm == null)
          ..._pending(
            context,
            'Agrega tu estatura para ver tu rango sano.',
            'Agregar estatura',
            ProfileEditSection.height,
          )
        else if (latest == null)
          Text(
            loading
                ? 'Cargando tu peso…'
                : failed
                ? 'No se pudo cargar tu peso.'
                : 'Añade tu peso para ver tu rango sano.',
            style: _muted,
          )
        else if (result == null)
          ..._pending(
            context,
            'Revisa tu peso y tu estatura: con esos datos no podemos '
            'calcularlo.',
            'Revisar estatura',
            ProfileEditSection.height,
          )
        else
          ..._result(result, latest!),
      ],
    );
  }

  List<Widget> _pending(
    BuildContext context,
    String message,
    String action,
    ProfileEditSection section,
  ) => [
    Text(message, style: _body),
    TextButton(
      style: TextButton.styleFrom(
        foregroundColor: _ink,
        padding: EdgeInsets.zero,
      ),
      onPressed: () => Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => EditProfilePage(user: user, section: section),
        ),
      ),
      child: Text(action),
    ),
  ];

  List<Widget> _result(HealthyWeight result, WeightEntry entry) {
    final distance = _decimal(result.kgToRange);
    final (status, advice) = switch (result.range) {
      BmiRange.healthy => (
        'Estás en tu rango sano',
        'Vas muy bien. Sigue moviéndote, comiendo variado y descansando.',
      ),
      BmiRange.under => (
        'Por debajo de tu rango sano',
        'Te faltan unos $distance kg para llegar. Come lo suficiente y '
            'entrena sin prisa. Un médico o nutriólogo puede ayudarte, sobre '
            'todo si bajaste de peso sin querer.',
      ),
      BmiRange.over => (
        'Por encima de tu rango sano',
        'Estás a unos $distance kg de tu rango. Si entrenas fuerza, una parte '
            'puede ser músculo. Muévete a tu ritmo y evita las dietas '
            'extremas.',
      ),
      BmiRange.high => (
        'Por encima de tu rango sano',
        'No tienes que cambiar todo de golpe: cada paso pequeño cuenta. Un '
            'médico puede ayudarte con un plan seguro para ti.',
      ),
    };
    final old = DateUtils.dateOnly(now).difference(entry.day).inDays > 60;
    return [
      Row(
        children: [
          Text(
            _decimal(result.bmi),
            style: const TextStyle(
              color: AppColors.carbon,
              fontSize: 28,
              height: 1.1,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(status, style: _title.copyWith(fontSize: 15)),
          ),
        ],
      ),
      const SizedBox(height: 8),
      _BmiScale(result.bmi),
      const SizedBox(height: 10),
      Text(advice, style: _body),
      const SizedBox(height: 6),
      Text(
        'Peso sano para tu estatura: ${_decimal(result.minKg)} a '
        '${_decimal(result.maxKg)} kg.',
        style: _body.copyWith(fontWeight: FontWeight.w700),
      ),
      const SizedBox(height: 6),
      Text(
        '${old ? 'Tu último peso es del ${formatDate(entry.day)}; registra '
                  'uno nuevo para tenerlo al día. ' : ''}'
        'Es una guía, no un diagnóstico. No aplica durante el embarazo.',
        style: _muted,
      ),
    ];
  }

  Future<void> _explain(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Qué es el IMC',
                    style: _title.copyWith(fontSize: 22),
                  ),
                ),
                IconButton(
                  tooltip: 'Cerrar',
                  color: AppColors.carbon,
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Text(
              'El índice de masa corporal compara tu peso con tu estatura. '
              'Estos son los rangos de la Organización Mundial de la Salud '
              'para personas adultas:',
              style: _body,
            ),
            const SizedBox(height: 12),
            const _RangeRow(_under, 'Menos de 18,5', 'Bajo peso'),
            const _RangeRow(_healthy, '18,5 a 24,9', 'Rango sano'),
            const _RangeRow(_over, '25 a 29,9', 'Sobrepeso'),
            const _RangeRow(_high, '30 o más', 'Obesidad'),
            const SizedBox(height: 12),
            const Text(
              'No distingue el músculo de la grasa, así que puede salir alto '
              'si tienes mucha masa muscular. Tampoco sirve durante el '
              'embarazo ni para menores de 18 años.',
              style: _body,
            ),
            const SizedBox(height: 10),
            const Text(
              'Tu cuerpo es más que un número. Si algo te preocupa, habla con '
              'un profesional de la salud.',
              style: _body,
            ),
            const SizedBox(height: 10),
            const Text(
              'Se calcula en tu teléfono y solo tú lo ves. No aparece en las '
              'ligas ni en el ranking.',
              style: _muted,
            ),
          ],
        ),
      ),
    ),
  );
}

class _RangeRow extends StatelessWidget {
  const _RangeRow(this.color, this.values, this.name);
  final Color color;
  final String values, name;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        CircleAvatar(radius: 5, backgroundColor: color),
        const SizedBox(width: 10),
        Expanded(child: Text(name, style: _body)),
        Text(values, style: _body.copyWith(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _BmiScale extends StatelessWidget {
  const _BmiScale(this.bmi);
  final double bmi;

  static const _from = 15.0, _to = 35.0;
  static const _parts = [
    (_from, 18.5, _under),
    (18.5, 25.0, _healthy),
    (25.0, 30.0, _over),
    (30.0, _to, _high),
  ];

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'IMC ${_decimal(bmi)}. El rango sano va de 18,5 a 24,9.',
    child: ExcludeSemantics(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          double at(double value) =>
              (value.clamp(_from, _to) - _from) / (_to - _from) * width;
          return Column(
            children: [
              SizedBox(
                height: 18,
                child: Stack(
                  children: [
                    Positioned.fill(
                      top: 4,
                      bottom: 4,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(5),
                        child: Row(
                          children: [
                            for (final (from, to, color) in _parts)
                              Expanded(
                                flex: ((to - from) * 10).round(),
                                child: ColoredBox(
                                  color: color,
                                  child: const SizedBox.expand(),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    Positioned(
                      left: (at(bmi) - 9).clamp(0.0, width - 18),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.carbon,
                            width: 4,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: MediaQuery.textScalerOf(context).scale(11) * 1.6,
                child: Stack(
                  children: [
                    for (final (value, label) in const [
                      (18.5, '18,5'),
                      (25.0, '25'),
                      (30.0, '30'),
                    ])
                      Positioned(
                        left: at(value),
                        child: FractionalTranslation(
                          translation: const Offset(-.5, 0),
                          child: Text(
                            label,
                            style: _muted.copyWith(fontSize: 11),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

/// A kind word next to the charts, based on the days trained lately. Resting
/// is praised too, so the app never pushes someone to train every day.
class HealthCareCard extends StatelessWidget {
  const HealthCareCard({
    super.key,
    required this.trainedDays,
    required this.ageYears,
  });

  /// Days with a workout in the last seven; null while they are not known.
  final int? trainedDays;
  final int? ageYears;

  @override
  Widget build(BuildContext context) {
    final message = switch (trainedDays) {
      null => 'Queremos que entrenes bien y te sientas bien.',
      0 => 'Empieza a tu ritmo. Unos minutos hoy ya le hacen bien a tu cuerpo.',
      1 => 'Entrenaste 1 día de los últimos 7. Buen comienzo, sigue a tu ritmo.',
      final days when days < 6 =>
        'Entrenaste $days días de los últimos 7. ¡Muy bien! Descansar también '
            'es parte de avanzar.',
      final days =>
        'Entrenaste $days días de los últimos 7. ¡Qué constancia! Date un día '
            'suave para que tu cuerpo se recupere.',
    };
    final goal = switch (ageYears) {
      null => null,
      < HealthyWeight.adultAge =>
        'A tu edad, la OMS recomienda moverte unos 60 minutos al día. Jugar y '
            'caminar también cuentan.',
      _ =>
        'La OMS recomienda al menos 150 minutos de actividad a la semana. '
            'Caminar a buen paso también cuenta.',
    };
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const CircleAvatar(
          radius: 18,
          backgroundColor: Color(0xFFEAF6CE),
          child: Icon(Icons.favorite_rounded, color: _ink, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Tu salud nos importa', style: _title),
              const SizedBox(height: 2),
              Text(message, style: _body),
              if (goal != null) ...[
                const SizedBox(height: 6),
                Text(goal, style: _muted),
              ],
              const SizedBox(height: 6),
              const Text(
                'Si sientes dolor, mareo o te falta el aire, para y descansa. '
                'Si no se te pasa, busca atención médica.',
                style: _muted,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
