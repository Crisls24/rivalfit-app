import 'package:flutter/material.dart';
import 'package:rivalfit/app/theme/app_colors.dart';
import 'package:rivalfit/core/images/saved_photo.dart';

import '../../domain/models/league.dart';

class LeagueMemberAvatar extends StatelessWidget {
  const LeagueMemberAvatar({
    super.key,
    required this.member,
    required this.size,
  });
  final LeagueMember member;
  final double size;
  @override
  Widget build(BuildContext context) {
    final words = member.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((s) => s.isNotEmpty)
        .take(2);
    final initials = words.map((w) => w.characters.first.toUpperCase()).join();
    final photo = member.photoUrl?.trim();
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: const Color(0xffe3e7dc),
      foregroundColor: AppColors.carbon,
      foregroundImage: photo == null || photo.isEmpty
          ? null
          : SavedPhoto(photo),
      onForegroundImageError: photo == null || photo.isEmpty ? null : (_, _) {},
      child: Text(
        initials.isEmpty ? '?' : initials,
        textScaler: TextScaler.noScaling,
        style: TextStyle(fontSize: size * .36, fontWeight: FontWeight.w800),
      ),
    );
  }
}
