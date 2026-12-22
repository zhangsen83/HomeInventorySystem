import 'package:flutter/material.dart';

import '../../pantry/domain/freshness.dart';
import '../../pantry/domain/pantry_item.dart';
import '../../pantry/data/pantry_repository.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/recipe.dart';
import 'recipes_screen.dart';

class RecipeDetailScreen extends StatelessWidget {
  const RecipeDetailScreen({
    super.key,
    required this.recipe,
    required this.index,
    required this.pantry,
    required this.items,
    this.onCooked,
  });
  final Future<void> Function(Recipe)? onCooked; // remembers it for "Or cook one you made before"
  final Recipe recipe;
  final int index; // keeps the same tile colour as the list
  final PantryRepository pantry;
  final List<PantryItem> items;

  PantryItem? _item(Ingredient i) => items.where((p) => p.id == i.pantryItemId).firstOrNull;

  Future<void> _cooked(BuildContext context) async {
    final used = await showModalBottomSheet<List<(PantryItem, double)>>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CookedSheet(recipe: recipe, items: items),
    );
    if (used == null || used.isEmpty || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      for (final (item, qty) in used) {
        await pantry.markUsed(item.id, qty);
      }
      // A missed history entry shouldn't undo a pantry update that worked.
      await onCooked?.call(recipe).catchError((_) {});
      messenger.showSnackBar(const SnackBar(content: Text('Pantry updated')));
      if (context.mounted) Navigator.pop(context);
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't update everything. Check your pantry and try again.")),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = recipe;
    final (tint, _) = recipeArt(r, index);
    final (_, art) = recipeArt(r, index, size: 96);
    final inPantry = r.ingredients.where((i) => _item(i) != null).length;
    final atRisk = r.uses(items).where((p) => p.daysLeft <= 2).toSet()
        .fold<double>(0, (s, p) => s + p.quantity * p.unitPrice);
    return Scaffold(
      body: SafeArea(
        top: false,
        child: ListView(
          padding: EdgeInsets.zero,
          children: [
            Container(
              height: 220,
              color: tint,
              child: Stack(
                children: [
                  Positioned.fill(child: recipePicture(r, art)),
                  // Wikipedia photos are free to use with credit.
                  if (r.photoUrl != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.dark.withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text('Photo: Wikipedia', style: AppText.labelS.copyWith(color: AppColors.onBrand)),
                      ),
                    ),
                  Positioned(
                    left: 16,
                    top: MediaQuery.paddingOf(context).top + 8,
                    child: CircleIconButton(
                      icon: 'back',
                      label: 'Back',
                      onPressed: () => Navigator.pop(context),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title, style: AppText.titleL),
                  if (r.summary.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(r.summary, style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
                  ],
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    children: [
                      _chip('clock', 'Ready in ${r.minutes} min'),
                      _chip('user', '${r.servings} servings'),
                    ],
                  ),
                  if (atRisk > 0) ...[
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.freshBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const AppIcon('clock', size: 16, color: AppColors.fresh),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Uses ${formatRm(atRisk)} of food expiring in the next 2 days',
                              style: AppText.bodyS.copyWith(color: AppColors.fresh),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      Expanded(child: Text('Ingredients', style: AppText.titleM)),
                      Text(
                        '$inPantry of ${r.ingredients.length} in pantry',
                        style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  AppCard(
                    child: Column(
                      children: [
                        for (final (n, i) in r.ingredients.indexed)
                          _ingredient(i, last: n == r.ingredients.length - 1),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Steps', style: AppText.titleM),
                  const SizedBox(height: 10),
                  for (final (n, step) in r.steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            decoration: const BoxDecoration(
                              color: AppColors.accentSoft,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${n + 1}',
                                style: AppText.labelS.copyWith(color: AppColors.accent),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Text(step, style: AppText.bodyL)),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          decoration: const BoxDecoration(
            color: AppColors.card,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: FilledButton(
            onPressed: inPantry == 0 ? null : () => _cooked(context),
            child: const Text('I cooked this · update pantry'),
          ),
        ),
      ),
    );
  }

  Widget _chip(String icon, String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    decoration: BoxDecoration(
      color: AppColors.card,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: AppColors.border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        AppIcon(icon, size: 14),
        const SizedBox(width: 6),
        Text(text, style: AppText.labelM),
      ],
    ),
  );

  Widget _ingredient(Ingredient i, {required bool last}) {
    final item = _item(i);
    return Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: item == null ? AppColors.bg : AppColors.freshBg,
              shape: BoxShape.circle,
            ),
            child: item == null
                ? null
                : const Center(child: AppIcon('check', size: 13, color: AppColors.fresh)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              i.amount.isEmpty ? i.name : '${i.name} · ${i.amount}',
              style: AppText.bodyM,
            ),
          ),
          if (item != null)
            ExpiryPill(daysLeft: item.daysLeft, estimated: item.estimated)
          else
            Text('Not in pantry', style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}

/// What cooking takes out of the pantry. Nothing is written until "Update pantry".
class _CookedSheet extends StatefulWidget {
  const _CookedSheet({required this.recipe, required this.items});
  final Recipe recipe;
  final List<PantryItem> items;

  @override
  State<_CookedSheet> createState() => _CookedSheetState();
}

class _CookedSheetState extends State<_CookedSheet> {
  // One row per pantry item, even if two ingredients name it, so it is never deducted twice.
  late final List<(PantryItem, double)> _rows = {
    for (final i in widget.recipe.ingredients.reversed)
      if (widget.items.where((p) => p.id == i.pantryItemId).firstOrNull case final p?)
        p.id: (p, round2(usedQuantity(i.amount, p))),
  }.values.toList().reversed.toList();
  late final Set<String> _on = {for (final (p, _) in _rows) p.id};

  @override
  Widget build(BuildContext context) {
    final chosen = _rows.where((r) => _on.contains(r.$1.id)).toList();
    final saved = chosen
        .where((r) => r.$1.daysLeft <= 3)
        .fold<double>(0, (s, r) => s + r.$2 * r.$1.unitPrice);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(color: AppColors.freshBg, shape: BoxShape.circle),
                child: const Center(child: AppIcon('check', size: 28, color: AppColors.fresh)),
              ),
            ),
            const SizedBox(height: 12),
            Text('Nice cooking!', textAlign: TextAlign.center, style: AppText.titleM),
            Text(
              "We'll take these out of your pantry. Untick anything you didn't use.",
              textAlign: TextAlign.center,
              style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 14),
            AppCard(
              child: Column(
                children: [
                  for (final (n, (p, qty)) in _rows.indexed)
                    InkWell(
                      onTap: () => setState(() => _on.contains(p.id) ? _on.remove(p.id) : _on.add(p.id)),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(12, 10, 14, 10),
                        decoration: BoxDecoration(
                          border: n == _rows.length - 1
                              ? null
                              : const Border(bottom: BorderSide(color: AppColors.border)),
                        ),
                        child: Row(
                          children: [
                            Semantics(
                              checked: _on.contains(p.id),
                              child: Icon(
                                _on.contains(p.id) ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                color: _on.contains(p.id) ? AppColors.accent : AppColors.fieldBorder,
                              ),
                            ),
                            const SizedBox(width: 10),
                            FoodIcon(p.category, name: p.name, size: 22),
                            const SizedBox(width: 10),
                            Expanded(child: Text(p.name, style: AppText.bodyM)),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text('−${formatQty(qty, p.unit)}', style: AppText.labelM),
                                Text(
                                  qty >= p.quantity
                                      ? 'used up'
                                      : '${formatQty(round2(p.quantity - qty), p.unit)} left',
                                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
            if (saved > 0) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.freshBg, borderRadius: BorderRadius.circular(12)),
                child: Text(
                  'You saved ${formatRm(saved)} of food from going to waste',
                  style: AppText.bodyS.copyWith(color: AppColors.fresh),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: chosen.isEmpty ? null : () => Navigator.pop(context, chosen),
              child: const Text('Update pantry'),
            ),
            TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
          ],
        ),
      ),
    );
  }
}
