import 'package:flutter/material.dart';

class ExercisePoseIcon extends StatelessWidget {
  const ExercisePoseIcon(
    this.exerciseId, {
    super.key,
    this.width = 42,
    this.height = 36,
    this.alignment = Alignment.center,
  });

  final String exerciseId;
  final double width;
  final double height;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/icons/pose-$exerciseId.png',
    width: width,
    height: height,
    alignment: alignment,
    fit: BoxFit.contain,
    excludeFromSemantics: true,
  );
}
