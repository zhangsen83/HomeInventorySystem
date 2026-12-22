import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';

/// The bell at the top right of a tab, with a rust dot while anything is unread.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key, required this.unread, required this.onTap});
  final ValueListenable<int> unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
    valueListenable: unread,
    builder: (_, n, _) => Stack(
      clipBehavior: Clip.none,
      children: [
        CircleIconButton(
          icon: 'bell',
          label: n > 0 ? 'Notifications, $n unread' : 'Notifications',
          onPressed: onTap,
        ),
        if (n > 0)
          Positioned(
            right: 10,
            top: 10,
            child: Container(
              width: 8,
              height: 8,
              decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
            ),
          ),
      ],
    ),
  );
}
