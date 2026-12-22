import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import 'add_item_screen.dart';
import '../domain/freshness.dart';
import '../domain/pantry_item.dart';
import '../data/pantry_repository.dart';
import 'widgets/amount_sheet.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/categories.dart';

/// Popped by [ItemDetailScreen] for Used it / Discard: the list runs them
/// through its Undo SnackBar, because the RPC must wait for Undo to expire.
typedef DetailAction = ({bool waste, double qty});

/// Writes Move / Add more / Change expiry / Edit / Remove directly. The list
/// reloads whenever it gets control back, so back needs no result.
class ItemDetailScreen extends StatefulWidget {
  const ItemDetailScreen({super.key, required this.item, required this.repo, this.askWaste = false});
  final PantryItem item;
  final PantryRepository repo;
  final bool askWaste;

  @override
  State<ItemDetailScreen> createState() => _ItemDetailScreenState();
}

class _ItemDetailScreenState extends State<ItemDetailScreen> {
  late PantryItem _item = widget.item;

  @override
  void initState() {
    super.initState();
    // From a reminder's "Threw it away…": go straight to how much.
    if (widget.askWaste) WidgetsBinding.instance.addPostFrameCallback((_) => _amount(true));
  }

  /// Runs a write, then refetches so days_left and estimated stay server-side.
  Future<void> _write(Future<void> Function() write) async {
    try {
      await write();
      final items = await widget.repo.activeItems();
      if (!mounted) return;
      setState(() => _item = items.firstWhere((i) => i.id == _item.id));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't update. Try again.")),
      );
    }
  }

  Future<void> _move() async {
    final s = await showModalBottomSheet<Storage>(
      context: context,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Move to', style: AppText.titleM),
            ),
            for (final s in Storage.values)
              ListTile(
                minTileHeight: 52,
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(s.label, style: AppText.labelL),
                trailing: s == _item.storage
                    ? const AppIcon('check', size: 20, color: AppColors.accent)
                    : null,
                onTap: () => Navigator.pop(c, s),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (s == null || s == _item.storage) return;
    await _write(() => widget.repo.update(_item.id, storage: s));
  }

  Future<void> _changeExpiry() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _item.expiryDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d == null) return;
    await _write(() => widget.repo.update(_item.id, expiryDate: d));
  }

  Future<void> _whyEstimated() async {
    final i = _item;
    int? days;
    try {
      days = (await widget.repo.shelfLifeDays())[i.category];
    } catch (_) {}
    if (!mounted) return;
    final pick = await showModalBottomSheet<bool>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Why is this date estimated?', style: AppText.titleM),
              const SizedBox(height: 8),
              Text(
                "Receipts don't show expiry dates, so we use how long each kind of food usually keeps.",
                style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  children: [
                    if (days != null)
                      _fact('${categoryLabel(i.category)} usually keeps', '$days days'),
                    _fact('You bought it', formatDate(i.purchaseDate)),
                    _fact('So we expect it to expire', formatDate(i.expiryDate)),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Use the date on the pack')),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                onPressed: () => Navigator.pop(c),
                child: const Text('Got it'),
              ),
            ],
          ),
        ),
      ),
    );
    if (pick == true) await _changeExpiry();
  }

  Widget _fact(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      children: [
        Expanded(child: Text(k, style: AppText.bodyM.copyWith(color: AppColors.textSecondary))),
        Text(v, style: AppText.labelL),
      ],
    ),
  );

  /// Past its date but fine: two more days, as a date the user set.
  Future<void> _stillGood() async {
    final now = DateTime.now();
    await _write(() => widget.repo.update(
      _item.id,
      expiryDate: DateTime(now.year, now.month, now.day + 2),
    ));
  }

  // What to check before trusting food past its date, by food group.
  static const _advice = {
    'Produce': 'Leafy greens and fruit can last a day past the date if kept cold. Check for slime, mould or a sour smell first.',
    'Dairy & eggs': 'Smell it first. Sour, lumpy or an off smell means it has gone.',
    'Meat & seafood': "Raw meat and seafood past the date aren't worth the risk. Throw it away if in doubt.",
    'Bakery': 'Bread is fine past the date unless you see mould. If any spot has mould, bin the whole loaf.',
  };

  Widget _expiredNote(PantryItem i) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: AppColors.urgentBg, borderRadius: BorderRadius.circular(14)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: AppIcon('alert', size: 18, color: AppColors.urgent),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('This expired on ${formatDate(i.expiryDate)}',
                  style: AppText.labelL.copyWith(color: AppColors.urgent)),
              const SizedBox(height: 4),
              Text(
                _advice[groupOf(i.category)] ??
                    'Check that it looks, smells and tastes normal before using it.',
                style: AppText.bodyS.copyWith(color: AppColors.text),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _edit() async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => AddItemScreen(item: _item, repo: widget.repo),
      ),
    );
    if (saved == true) await _write(() async {});
  }

  Future<void> _amount(bool waste) async {
    final qty = await showAmountSheet(context, item: _item, waste: waste);
    if (qty == null || !mounted) return;
    Navigator.pop(context, (waste: waste, qty: qty));
  }

  Future<void> _remove() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Remove ${_item.name}?'),
        content: const Text(
          'This deletes it without counting it as waste. Use it when an item '
          'was added by mistake or scanned twice.',
        ),
        actions: [
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(64, 44)),
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(64, 44),
              foregroundColor: AppColors.urgent,
            ),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.repo.remove(_item.id);
      if (mounted) Navigator.pop(context);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't remove. Try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _item;
    const date = formatDate;
    final waste = formatRm(i.quantity * i.unitPrice);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            ScreenHeader(
              title: 'Item details',
              trailing: CircleIconButton(icon: 'edit', label: 'Edit', onPressed: _edit),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 8),
                  AppCard(
                    child: SizedBox(
                      height: 140,
                      child: Center(child: FoodIcon(i.category, name: i.name, size: 72)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(i.name, style: AppText.titleL),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      ExpiryPill(daysLeft: i.daysLeft),
                      Text(
                        i.estimated ? 'Estimated' : 'Date printed on pack',
                        style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                      ),
                      if (i.estimated)
                        TextButton(
                          style: TextButton.styleFrom(
                            minimumSize: const Size(44, 32),
                            padding: const EdgeInsets.symmetric(horizontal: 4),
                          ),
                          onPressed: _whyEstimated,
                          child: const Text('Why?'),
                        ),
                    ],
                  ),
                  if (i.daysLeft < 0) ...[
                    const SizedBox(height: 16),
                    _expiredNote(i),
                  ],
                  const SizedBox(height: 20),
                  AppCard(
                    child: Column(
                      children: [
                        _row('box', 'Stored in', i.storage.label, _move),
                        _row('box', 'Quantity', formatQty(i.quantity, i.unit),
                            () => _changeQty(i)),
                        _row('receipt', 'Price paid',
                            '${formatRm(i.unitPrice)} / ${i.unit}', null),
                        _row('clock', 'Purchased', date(i.purchaseDate), null),
                        _row('alert', 'Expires', date(i.expiryDate), _changeExpiry),
                        _row('filter', 'Category', categoryLabel(i.category), null,
                            last: true),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.accentSoft,
                            foregroundColor: AppColors.accent,
                          ),
                          onPressed: i.daysLeft < 0 ? _stillGood : () => _amount(false),
                          child: Text(i.daysLeft < 0 ? "It's still good" : 'Used it'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.urgent,
                            side: const BorderSide(color: AppColors.urgent, width: 1.5),
                          ),
                          onPressed: () => _amount(true),
                          child: const Text('Threw it away'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    i.daysLeft < 0
                        ? '"It\'s still good" gives it 2 more days. Nothing counts as waste until you choose.'
                        : 'Throwing it away adds up to $waste to your waste total',
                    textAlign: TextAlign.center,
                    style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: AppColors.textSecondary),
                    onPressed: _remove,
                    child: const Text('Remove from pantry (not counted as waste)'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // A small stepper sheet: + and − move by the unit's step (1 pcs, 0.5 kg, 50 g).
  Future<void> _changeQty(PantryItem i) async {
    final u = qtyStep(i.unit);
    final low = i.quantity < u.min ? i.quantity : u.min; // a used-down 0.5 bottle can stay 0.5
    var v = i.quantity;
    final picked = await showModalBottomSheet<double>(
      context: context,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Quantity', style: AppText.titleM),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    _stepButton('minus', 'Less', v > low ? () => set(() => v = round2((v - u.step).clamp(low, 9999))) : null),
                    SizedBox(
                      width: 140,
                      child: Text(formatQty(v, i.unit), textAlign: TextAlign.center, style: AppText.titleL),
                    ),
                    _stepButton('plus', 'More', () => set(() => v = round2(v + u.step))),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: v == i.quantity ? null : () => Navigator.pop(c, v),
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (picked != null) await _write(() => widget.repo.update(i.id, quantity: picked));
  }

  Widget _stepButton(String icon, String tip, VoidCallback? onTap) => IconButton(
    tooltip: tip,
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    style: IconButton.styleFrom(backgroundColor: AppColors.accentSoft),
    onPressed: onTap,
    icon: AppIcon(icon, size: 18, color: onTap == null ? AppColors.border : AppColors.accent),
  );

  // Editable rows are tapped whole and end in the same chevron; read-only rows have none.
  Widget _row(
    String icon,
    String label,
    String value,
    VoidCallback? onTap, {
    bool last = false,
  }) {
    final row = Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: EdgeInsets.fromLTRB(16, 4, onTap == null ? 16 : 10, 4),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          AppIcon(icon, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 10),
          Text(label, style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
          const SizedBox(width: 12),
          Expanded(
            child: Text(value, textAlign: TextAlign.end, style: AppText.labelL),
          ),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const AppIcon('next', size: 16, color: AppColors.textSecondary),
          ],
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      label: '$label, $value. Change',
      excludeSemantics: true,
      child: Material(color: Colors.transparent, child: InkWell(onTap: onTap, child: row)),
    );
  }
}
