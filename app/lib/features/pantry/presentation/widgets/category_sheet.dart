import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';
import '../../domain/categories.dart';

/// Grid of the 18 categories with a search box. Returns the chosen key, or null.
Future<String?> showCategorySheet(BuildContext context, {required String selected}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _CategorySheet(selected: selected),
    );

class _CategorySheet extends StatefulWidget {
  const _CategorySheet({required this.selected});
  final String selected;

  @override
  State<_CategorySheet> createState() => _CategorySheetState();
}

class _CategorySheetState extends State<_CategorySheet> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final shown = categoryLabels.entries
        .where((e) => e.value.toLowerCase().contains(_q.trim().toLowerCase()))
        .toList();
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16, 0, 16, 16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Category', style: AppText.titleM),
            const SizedBox(height: 4),
            Text(
              'Sets the expiry estimate and the Insights group',
              style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (v) => setState(() => _q = v),
              style: AppText.bodyM,
              decoration: InputDecoration(
                hintText: 'Search categories',
                hintStyle: AppText.bodyM.copyWith(color: AppColors.textSecondary),
                prefixIcon: const Padding(
                  padding: EdgeInsets.only(left: 14, right: 8),
                  child: AppIcon('search', size: 18, color: AppColors.textSecondary),
                ),
                prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: GridView.count(
                shrinkWrap: true,
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                childAspectRatio: 1.6,
                children: [
                  for (final e in shown) _tile(e.key, e.value),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tile(String key, String label) {
    final on = key == widget.selected;
    return Semantics(
      selected: on,
      button: true,
      child: Material(
        color: on ? AppColors.accentSoft : AppColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: on ? AppColors.accent : AppColors.border,
            width: on ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(context, key),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              FoodIcon(key, size: 22),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.labelS.copyWith(color: on ? AppColors.accent : AppColors.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
