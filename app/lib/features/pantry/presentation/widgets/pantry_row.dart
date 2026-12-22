import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/freshness.dart';
import '../../domain/pantry_item.dart';

class PantryRow extends StatelessWidget {
  const PantryRow({super.key, required this.item, this.onTap, this.onLongPress, this.selected});
  final PantryItem item;
  final VoidCallback? onTap, onLongPress;
  final bool? selected; // non-null while selecting: shows a tick box

  @override
  Widget build(BuildContext context) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 72),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: const BoxDecoration(
        color: AppColors.bg,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          if (selected != null) ...[
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: selected! ? AppColors.accent : AppColors.card,
                borderRadius: BorderRadius.circular(6),
                border: selected! ? null : Border.all(color: AppColors.fieldBorder, width: 1.5),
              ),
              child: selected!
                  ? const Center(child: AppIcon('check', size: 14, color: AppColors.onBrand))
                  : null,
            ),
            const SizedBox(width: 12),
          ],
          FoodIcon(item.category, name: item.name, size: 32),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.labelL,
                ),
                const SizedBox(height: 2),
                Text(
                  '${item.storage.label} · ${formatQty(item.quantity, item.unit)} · ${formatRm(item.unitPrice * item.quantity)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // Bounded so a long label can't squeeze the name away.
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: ExpiryPill(daysLeft: item.daysLeft, estimated: item.estimated),
          ),
        ],
      ),
    );
    final tappable = onTap == null && onLongPress == null
        ? row
        : InkWell(onTap: onTap, onLongPress: onLongPress, child: row);
    return selected == null ? tappable : Semantics(checked: selected, child: tappable);
  }
}
