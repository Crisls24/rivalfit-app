import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

/// Unidad visual de Retaly: cuadrado lima + R inclinada en tres cortes.
/// Es el mismo dibujo que el icono de la app (docs/brand/retaly-logo.svg).
class BrandMark extends StatelessWidget {
  final double size;

  const BrandMark({super.key, this.size = 28});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.circular(size * 0.24),
      ),
      child: const CustomPaint(painter: _BrandMarkPainter()),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  const _BrandMarkPainter();

  /// La R sin inclinar, en un lienzo de 100 x 100.
  static final Path _letter = Path()
    ..addRect(const Rect.fromLTRB(26, 22, 39, 78))
    ..moveTo(45, 22)
    ..lineTo(58, 22)
    ..arcToPoint(const Offset(58, 56), radius: const Radius.circular(17))
    ..lineTo(45, 56)
    ..lineTo(45, 44)
    ..lineTo(57, 44)
    ..arcToPoint(
      const Offset(57, 34),
      radius: const Radius.circular(5),
      clockwise: false,
    )
    ..lineTo(45, 34)
    ..close()
    ..addPolygon(const [
      Offset(45, 62),
      Offset(60, 62),
      Offset(75, 78),
      Offset(59, 78),
    ], true);

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..save()
      ..scale(size.width / 100, size.height / 100)
      ..translate(12, 0)
      ..skew(-math.tan(12 * math.pi / 180), 0)
      ..drawPath(_letter, Paint()..color = AppColors.carbon)
      ..restore();
  }

  @override
  bool shouldRepaint(_BrandMarkPainter oldDelegate) => false;
}
