import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';
import '../../domain/pantry_item.dart';

const _icons = {Storage.fridge: 'fridge', Storage.freezer: 'snowflake', Storage.shelves: 'box'};

/// Fridge / Freezer / Shelf as one segmented control (Add item, Edit item).
/// The selected outline slides to the tapped place instead of jumping.
class StorageChips extends StatelessWidget {
  const StorageChips({super.key, required this.selected, required this.onChanged});
  final Storage selected;
  final ValueChanged<Storage> onChanged;

  @override
  Widget build(BuildContext context) {
    final n = Storage.values.length;
    final at = Storage.values.indexOf(selected);
    // Reduce motion: the outline still moves, just without the travel.
    final dur = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 260);
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: SizedBox(
        height: 40,
        child: Stack(
          children: [
            AnimatedAlign(
              duration: dur,
              curve: Curves.easeOutCubic,
              alignment: Alignment(-1 + 2 * at / (n - 1), 0),
              child: FractionallySizedBox(
                widthFactor: 1 / n,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.accent, width: 1.5),
                  ),
                ),
              ),
            ),
            // Fill the bar, so each label is centred and the whole segment is tappable.
            Positioned.fill(
              child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final s in Storage.values)
                  Expanded(
                    child: Semantics(
                      button: true,
                      selected: s == selected,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => onChanged(s),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            TweenAnimationBuilder<Color?>(
                              tween: ColorTween(end: s == selected ? AppColors.accent : AppColors.text),
                              duration: dur,
                              builder: (_, c, _) =>
                                  AppIcon(_icons[s]!, size: 14, color: c ?? AppColors.text),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: AnimatedDefaultTextStyle(
                                duration: dur,
                                style: AppText.labelM.copyWith(
                                  color: s == selected ? AppColors.accent : AppColors.text,
                                ),
                                overflow: TextOverflow.ellipsis,
                                child: Text(s.label),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            ),
          ],
        ),
      ),
    );
  }
}
