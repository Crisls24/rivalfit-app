import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';

/// Switches between the user's leagues and the weekly global ranking.
class LeagueTabs extends StatelessWidget {
  const LeagueTabs({super.key, required this.global, required this.onChanged});

  final bool global;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(
      color: global ? const Color(0x14FFFFFF) : const Color(0x0F111111),
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        for (final value in [false, true])
          Expanded(
            child: Semantics(
              selected: value == global,
              button: true,
              child: Material(
                color: value == global ? AppColors.volt : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  onTap: value == global ? null : () => onChanged(value),
                  borderRadius: BorderRadius.circular(12),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 40),
                    child: Center(
                      child: Text(
                        value ? 'Global' : 'Mis ligas',
                        style: TextStyle(
                          color: value == global
                              ? AppColors.carbon
                              : global
                              ? Colors.white70
                              : AppColors.grayMain,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
