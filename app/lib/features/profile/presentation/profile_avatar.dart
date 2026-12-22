import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import 'profile_screen.dart' show initials;

/// The round initials button at the top right of a tab: opens Profile and settings.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({super.key, required this.name, required this.onTap});
  final String? name;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Profile and settings',
    button: true,
    excludeSemantics: true,
    child: InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap,
      child: CircleAvatar(
        radius: 22,
        backgroundColor: AppColors.accentSoft,
        child: Text(initials(name, ''), style: AppText.labelL.copyWith(color: AppColors.accent)),
      ),
    ),
  );
}
