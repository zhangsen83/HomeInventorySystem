import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/pantry/domain/freshness.dart';
import '../theme/theme.dart';
import 'icons.dart';

/// The one expiry badge used everywhere: red <= 1 day, amber 2-5 days, green later.
/// Estimated dates read "~2 days".
class ExpiryPill extends StatelessWidget {
  const ExpiryPill({super.key, required this.daysLeft, this.estimated = false});
  final int daysLeft;
  final bool estimated;

  @override
  Widget build(BuildContext context) {
    final d = daysLeft;
    final (fg, bg) = d <= 1
        ? (AppColors.urgent, AppColors.urgentBg)
        : d <= 5
        ? (AppColors.soon, AppColors.soonBg)
        : (AppColors.fresh, AppColors.freshBg);
    final label = '${estimated && d >= 2 ? '~' : ''}${labelFor(d)}';
    return Semantics(
      label: estimated ? '$label, estimated' : label,
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: fg, shape: BoxShape.circle),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.labelS.copyWith(color: fg),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 44pt round icon button on a white disc, as used in screen headers.
class CircleIconButton extends StatelessWidget {
  const CircleIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onPressed,
  });
  final String icon, label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    excludeSemantics: true,
    child: Material(
      color: AppColors.card,
      shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: SizedBox.square(dimension: 44, child: Center(child: AppIcon(icon, size: 20))),
      ),
    ),
  );
}

/// Rust round "+" used for adding.
class AddButton extends StatelessWidget {
  const AddButton({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    button: true,
    excludeSemantics: true,
    child: Material(
      color: AppColors.accent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onPressed,
        child: const SizedBox.square(
          dimension: 44,
          child: Center(child: AppIcon('plus', size: 22, color: AppColors.onBrand)),
        ),
      ),
    ),
  );
}

/// Back/close button, title and an optional trailing action: the standard sub-screen header.
class ScreenHeader extends StatelessWidget {
  const ScreenHeader({
    super.key,
    required this.title,
    this.close = false,
    this.trailing,
  });
  final String title;
  final bool close;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
    child: Row(
      children: [
        CircleIconButton(
          icon: close ? 'close' : 'back',
          label: close ? 'Close' : 'Back',
          onPressed: () => Navigator.maybePop(context),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(title, style: AppText.titleM)),
        ?trailing,
      ],
    ),
  );
}

/// White rounded card with the default hairline.
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = EdgeInsets.zero});
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: AppColors.border),
    ),
    child: child,
  );
}

/// Pill chip: rust outline and tick when selected, as in the Pantry and filter chips.
class SelectChip extends StatelessWidget {
  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: AppColors.card,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? AppColors.accent : AppColors.border,
          width: selected ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const AppIcon('check', size: 14, color: AppColors.accent),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: AppText.labelM.copyWith(
                  color: selected ? AppColors.accent : AppColors.text,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Shows the dark Undo message. Returns the SnackBar controller so callers can
/// commit when it closes without Undo.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showUndo(
  ScaffoldMessengerState messenger, {
  required String message,
  required String icon,
  required VoidCallback onUndo,
}) => messenger.showSnackBar(
  SnackBar(
    content: Row(
      children: [
        AppIcon(icon, size: 18, color: AppColors.onBrand),
        const SizedBox(width: 10),
        Expanded(child: Text(message)),
      ],
    ),
    duration: const Duration(seconds: 5),
    persist: false, // Flutter 3.41 keeps action SnackBars forever otherwise.
    action: SnackBarAction(label: 'Undo', onPressed: onUndo),
  ),
);

/// Amount fields take digits and one decimal mark, at most 2 decimals. A keystroke or paste
/// that would break that is refused, so text like "-0.e" can never be typed.
final amountFormatters = <TextInputFormatter>[
  TextInputFormatter.withFunction(
    (old, next) => RegExp(r'^\d*[.,]?\d{0,2}$').hasMatch(next.text) ? next : old,
  ),
];

/// Quantity fields: whole numbers for things you count, up to 2 decimals for things you measure.
List<TextInputFormatter> quantityFormatters({required bool decimals}) =>
    decimals ? amountFormatters : [FilteringTextInputFormatter.digitsOnly];

TextInputType quantityKeyboard({required bool decimals}) =>
    decimals ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number;
