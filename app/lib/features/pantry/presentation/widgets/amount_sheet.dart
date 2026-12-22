import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/freshness.dart';
import '../../domain/pantry_item.dart';

/// Returns the chosen quantity, or null on Cancel.
Future<double?> showAmountSheet(
  BuildContext context, {
  required PantryItem item,
  required bool waste,
}) => showModalBottomSheet<double>(
  context: context,
  builder: (_) => _AmountSheet(item: item, waste: waste),
);

class _AmountSheet extends StatefulWidget {
  const _AmountSheet({required this.item, required this.waste});
  final PantryItem item;
  final bool waste;

  @override
  State<_AmountSheet> createState() => _AmountSheetState();
}

class _AmountSheetState extends State<_AmountSheet> {
  late double _qty = widget.item.quantity;

  @override
  Widget build(BuildContext context) {
    final q = widget.item.quantity;
    // "All of it" is exact so the server closes the item; fractions match numeric(10,2).
    final options = <String, double>{'All of it': q};
    for (final (label, f) in [('¾', .75), ('½', .5), ('¼', .25)]) {
      final v = round2(q * f);
      // Tiny quantities round to 0 or to a value already offered.
      if (v > 0 && !options.containsValue(v)) options[label] = v;
    }
    final money = formatRm(_qty * widget.item.unitPrice);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.waste
                  ? 'How much went in the bin?'
                  : 'How much did you use?',
              style: AppText.titleM,
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final e in options.entries)
                  SelectChip(
                    label: e.key,
                    selected: _qty == e.value,
                    onTap: () => setState(() => _qty = e.value),
                  ),
              ],
            ),
            if (widget.waste) ...[
              const SizedBox(height: 12),
              Text(
                '$money will be added to your waste.',
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: widget.waste
                    ? AppColors.urgent
                    : AppColors.accent,
              ),
              onPressed: () => Navigator.pop(context, _qty),
              child: Text(widget.waste ? 'Log $money as waste' : 'Save'),
            ),
            TextButton(
              style: TextButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: AppColors.textSecondary,
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }
}
