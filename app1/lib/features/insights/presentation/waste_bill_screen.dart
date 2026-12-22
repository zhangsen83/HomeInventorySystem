import 'package:flutter/material.dart';

import '../../pantry/domain/freshness.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/insights.dart';
import '../data/insights_repository.dart';

const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

/// Monday of the week containing [d].
DateTime weekStart(DateTime d) => DateUtils.dateOnly(d).subtract(Duration(days: d.weekday - 1));

/// "13–19 Oct 2026", or "27 Oct – 2 Nov 2026" across months.
String weekRange(DateTime monday) {
  final sun = monday.add(const Duration(days: 6));
  return monday.month == sun.month
      ? '${monday.day}–${sun.day} ${_mon[sun.month - 1]} ${sun.year}'
      : '${monday.day} ${_mon[monday.month - 1]} – ${sun.day} ${_mon[sun.month - 1]} ${sun.year}';
}

/// The week's waste as a till receipt (FR9): what went in the bin and what it cost.
class WasteBillScreen extends StatefulWidget {
  const WasteBillScreen({super.key, required this.repo, required this.onPlanMeals, this.today});
  final InsightsRepository repo;
  final VoidCallback onPlanMeals;
  final DateTime? today;

  @override
  State<WasteBillScreen> createState() => _WasteBillScreenState();
}

class _WasteBillScreenState extends State<WasteBillScreen> {
  late final DateTime _monday = weekStart(widget.today ?? DateTime.now());
  List<WasteRow>? _rows;
  double _lastWeek = 0;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    final next = _monday.add(const Duration(days: 7)), prev = _monday.subtract(const Duration(days: 7));
    (widget.repo.waste(_monday, next), widget.repo.waste(prev, _monday)).wait.then((r) {
      if (!mounted) return;
      setState(() {
        _rows = r.$1..sort((a, b) => b.amount.compareTo(a.amount));
        _lastWeek = r.$2.fold(0, (s, x) => s + x.amount);
      });
    }).catchError((_) {
      if (mounted) setState(() => _error = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  CircleIconButton(icon: 'back', label: 'Back', onPressed: () => Navigator.pop(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('This week', style: AppText.titleM),
                        Text(weekRange(_monday),
                            style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _error
                  ? Center(
                      child: Text("Couldn't load this week's waste.",
                          style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
                    )
                  : rows == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [_bill(rows)],
                    ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  widget.onPlanMeals();
                },
                child: const Text("Plan next week's meals"),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _bill(List<WasteRow> rows) {
    final total = round2(rows.fold(0.0, (s, r) => s + r.amount));
    final change = _lastWeek == 0 ? null : (total - _lastWeek) / _lastWeek;
    final footer = rows.isEmpty
        ? 'Nothing in the bin this week. Thank you, come again!'
        : change == null
        ? 'Thank you, come again!'
        : change <= 0
        ? '${(-change * 100).round()}% less than last week. Thank you, come again!'
        : '${(change * 100).round()}% more than last week. Use-first items are on Home.';
    Widget dashes() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (_, c) => Row(
          children: [
            for (var i = 0; i < c.maxWidth ~/ 8; i++)
              Container(width: 4, height: 1, margin: const EdgeInsets.only(right: 4), color: AppColors.border),
          ],
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(color: Color(0x14000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Your waste bill', textAlign: TextAlign.center, style: AppText.titleS),
          Text('What went in the bin this week',
              textAlign: TextAlign.center, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
          dashes(),
          if (rows.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text('No waste logged', textAlign: TextAlign.center,
                  style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
            ),
          for (final r in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FoodIcon(r.category, name: r.name, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(r.name, style: AppText.bodyL),
                        Text(wasteLine(r.qty, r.unit, wasteReason(r.reason)),
                            style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Text(formatRm(r.amount), style: AppText.labelL),
                ],
              ),
            ),
          dashes(),
          Row(
            children: [
              Expanded(child: Text('Total wasted', style: AppText.labelL)),
              Text(formatRm(total), style: AppText.titleM.copyWith(color: AppColors.waste)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(child: Text('Last week', style: AppText.bodyL.copyWith(color: AppColors.textSecondary))),
              Text(formatRm(_lastWeek), style: AppText.labelL.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          dashes(),
          Text(footer, textAlign: TextAlign.center,
              style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}
