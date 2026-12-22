import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';
import '../../../../core/widgets/widgets.dart';
import '../../domain/categories.dart';
import '../../domain/pantry_item.dart';

enum PantrySort {
  expiry('Expiry date · soonest first'),
  bought('Recently bought'),
  price('Price · highest first'),
  name('Name · A–Z');

  const PantrySort(this.label);
  final String label;
}

/// Pantry sort and filters. Storage stays on the chips above the list.
class PantryFilter {
  const PantryFilter({
    this.sort = PantrySort.expiry,
    this.groups = const {},
    this.fresh = true,
    this.expired = true,
  });
  final PantrySort sort;
  final Set<String> groups; // empty = every food group
  final bool fresh, expired;

  bool get isDefault => sort == PantrySort.expiry && groups.isEmpty && fresh && expired;

  bool keeps(PantryItem i) =>
      (groups.isEmpty || groups.contains(groupOf(i.category))) &&
      (i.daysLeft < 0 ? expired : fresh);

  List<PantryItem> apply(List<PantryItem> items) {
    final kept = items.where(keeps).toList();
    switch (sort) {
      case PantrySort.expiry:
        break; // the server already sends soonest first
      case PantrySort.bought:
        kept.sort((a, b) => b.purchaseDate.compareTo(a.purchaseDate));
      case PantrySort.price:
        kept.sort((a, b) => (b.quantity * b.unitPrice).compareTo(a.quantity * a.unitPrice));
      case PantrySort.name:
        kept.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    }
    return kept;
  }

  PantryFilter copyWith({PantrySort? sort, Set<String>? groups, bool? fresh, bool? expired}) =>
      PantryFilter(
        sort: sort ?? this.sort,
        groups: groups ?? this.groups,
        fresh: fresh ?? this.fresh,
        expired: expired ?? this.expired,
      );
}

/// Returns the chosen filter, or null if closed without "Show".
Future<PantryFilter?> showFilterSheet(
  BuildContext context, {
  required PantryFilter current,
  required List<PantryItem> items,
}) => showModalBottomSheet<PantryFilter>(
  context: context,
  isScrollControlled: true,
  builder: (_) => _FilterSheet(current: current, items: items),
);

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({required this.current, required this.items});
  final PantryFilter current;
  final List<PantryItem> items;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late PantryFilter _f = widget.current;

  Widget _label(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(0, 16, 0, 8),
    child: Text(t, style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
  );

  @override
  Widget build(BuildContext context) {
    final n = widget.items.where(_f.keeps).length;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('Filter & sort', style: AppText.titleM)),
                  TextButton(
                    onPressed: () => setState(() => _f = const PantryFilter()),
                    child: const Text('Reset'),
                  ),
                ],
              ),
              _label('SORT BY'),
              AppCard(
                child: Column(
                  children: [
                    for (final s in PantrySort.values)
                      InkWell(
                        onTap: () => setState(() => _f = _f.copyWith(sort: s)),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            border: s == PantrySort.values.last
                                ? null
                                : const Border(bottom: BorderSide(color: AppColors.border)),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  s.label,
                                  style: _f.sort == s ? AppText.labelL : AppText.bodyM,
                                ),
                              ),
                              if (_f.sort == s)
                                const AppIcon('check', size: 18, color: AppColors.accent),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              _label('FOOD GROUP'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final g in categoryGroups.keys)
                    SelectChip(
                      label: g,
                      selected: _f.groups.contains(g),
                      onTap: () => setState(() {
                        final gs = {..._f.groups};
                        gs.contains(g) ? gs.remove(g) : gs.add(g);
                        _f = _f.copyWith(groups: gs);
                      }),
                    ),
                ],
              ),
              _label('STATUS'),
              Wrap(
                spacing: 8,
                children: [
                  SelectChip(
                    label: 'Not expired',
                    selected: _f.fresh,
                    onTap: () => setState(() => _f = _f.copyWith(fresh: !_f.fresh)),
                  ),
                  SelectChip(
                    label: 'Expired',
                    selected: _f.expired,
                    onTap: () => setState(() => _f = _f.copyWith(expired: !_f.expired)),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: () => Navigator.pop(context, _f),
                child: Text('Show $n ${n == 1 ? 'item' : 'items'}'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
