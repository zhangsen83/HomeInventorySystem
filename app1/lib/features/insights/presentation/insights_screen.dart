import 'package:flutter/material.dart';

import '../../pantry/domain/freshness.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/insights.dart';
import '../data/insights_repository.dart';
import 'waste_bill_screen.dart';

const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];

/// FR8-FR10: where the grocery money went, what was wasted, and the budget.
class InsightsScreen extends StatefulWidget {
  const InsightsScreen({
    super.key,
    required this.repo,
    required this.onScan,
    required this.onOpenRecipes,
    this.onOpenReceipts,
    this.today,
    this.trailing,
  });
  final InsightsRepository repo;
  final VoidCallback onScan, onOpenRecipes;
  final VoidCallback? onOpenReceipts; // the receipts behind "Total spent"
  final DateTime? today; // tests pin the date
  final Widget? trailing; // top right of the header: bell and profile button

  @override
  State<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends State<InsightsScreen> {
  late final DateTime _today = DateUtils.dateOnly(widget.today ?? DateTime.now());
  Span _span = Span.month;
  late DateTime _anchor = DateTime(_today.year, _today.month);
  Insights? _data;
  double? _budget;
  bool _error = false;

  bool get _isNow =>
      _anchor.year == _today.year && (_span == Span.year || _anchor.month == _today.month);

  @override
  void initState() {
    super.initState();
    _load();
    widget.repo.budget().then((b) {
      if (mounted) setState(() => _budget = b);
    }).catchError((_) {});
  }

  Future<void> _load() async {
    setState(() {
      _data = null;
      _error = false;
    });
    final span = _span, anchor = _anchor;
    try {
      final from = Insights.start(span, anchor), to = Insights.end(span, anchor);
      final prev = Insights.previous(span, anchor);
      final (spend, waste, before) = await (
        widget.repo.spending(from, to),
        widget.repo.waste(from, to),
        widget.repo.spending(Insights.start(span, prev), from),
      ).wait;
      if (!mounted || span != _span || anchor != _anchor) return;
      setState(() => _data = Insights.build(
        span: span,
        anchor: anchor,
        spend: spend,
        waste: waste,
        prevSpent: before.fold(0.0, (s, r) => s + r.amount),
      ));
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  void _step(int by) {
    setState(() => _anchor = _span == Span.month
        ? DateTime(_anchor.year, _anchor.month + by)
        : DateTime(_anchor.year + by));
    _load();
  }

  void _setSpan(Span s) {
    if (s == _span) return;
    setState(() {
      _span = s;
      _anchor = DateTime(_today.year, _today.month);
    });
    _load();
  }

  Future<void> _editBudget() async {
    final v = await showDialog<double>(
      context: context,
      builder: (_) => BudgetDialog(initial: _budget),
    );
    if (v == null) return;
    try {
      await widget.repo.setBudget(v);
      if (mounted) setState(() => _budget = v);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't save the budget. Try again.")),
        );
      }
    }
  }

  String get _periodLabel => _span == Span.month
      ? '${_monthNames[_anchor.month - 1]} ${_anchor.year}'
      : '${_anchor.year}';

  @override
  Widget build(BuildContext context) {
    final d = _data;
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Insights', style: AppText.titleL),
                        Text('Groceries & food waste', style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  ?widget.trailing,
                ],
              ),
              const SizedBox(height: 14),
              _controls(),
              const SizedBox(height: 14),
              if (_error)
                _card(child: Text("Couldn't load your figures. Pull down to try again.",
                    style: AppText.bodyM.copyWith(color: AppColors.textSecondary)))
              else if (d == null)
                const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (d.empty && d.prevSpent == 0)
                _empty()
              else ...[
                _totals(d),
                if (_span == Span.month && _isNow) ...[const SizedBox(height: 12), _budgetCard(d)],
                if (_isNow) ...[const SizedBox(height: 12), _billLink()],
                const SizedBox(height: 12),
                _chart(d),
                if (d.groups.isNotEmpty) ...[const SizedBox(height: 12), _categories(d)],
                if (d.mostWasted.isNotEmpty) ...[const SizedBox(height: 12), _wasted(d)],
              ],
            ],
          ),
        ),
      ),
    );
  }

  // Month/Year sits still on the left; the arrows hug the period label on the right, and
  // tapping the label opens a picker to jump straight to any month or year.
  Widget _controls() => Row(
    children: [
      SegmentedButton<Span>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: Span.month, label: Text('Month')),
          ButtonSegment(value: Span.year, label: Text('Year')),
        ],
        selected: {_span},
        onSelectionChanged: (s) => _setSpan(s.first),
      ),
      // The arrows and period take what's left; a long month shrinks rather than overflowing.
      Expanded(
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              tooltip: 'Earlier',
              visualDensity: VisualDensity.compact,
              onPressed: () => _step(-1),
              icon: const AppIcon('back', size: 18),
            ),
            Flexible(
              child: Semantics(
                button: true,
                label: _span == Span.month ? 'Choose month, $_periodLabel' : 'Choose year, $_periodLabel',
                excludeSemantics: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: _choosePeriod,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Flexible(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(_periodLabel, style: AppText.labelM, maxLines: 1),
                          ),
                        ),
                        const SizedBox(width: 4),
                        const AppIcon('down', size: 12, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Later',
              visualDensity: VisualDensity.compact,
              onPressed: _isNow ? null : () => _step(1),
              icon: AppIcon('next', size: 18, color: _isNow ? AppColors.border : AppColors.text),
            ),
          ],
        ),
      ),
    ],
  );

  Future<void> _choosePeriod() async {
    final picked = await showModalBottomSheet<DateTime>(
      context: context,
      showDragHandle: true,
      builder: (_) => PeriodPicker(span: _span, selected: _anchor, today: _today),
    );
    if (picked == null || !mounted || picked == _anchor) return;
    setState(() => _anchor = picked);
    _load();
  }

  Widget _card({required Widget child}) => AppCard(padding: const EdgeInsets.all(16), child: child);

  String get _prevName => _span == Span.month
      ? _monthNames[Insights.previous(_span, _anchor).month - 1]
      : '${_anchor.year - 1}';

  Widget _totals(Insights d) {
    final ch = d.change;
    Widget box(String label, String value, Color color, String sub, [VoidCallback? onTap]) => Expanded(
      child: Semantics(
        button: onTap != null,
        child: GestureDetector(
          onTap: onTap,
          behavior: HitTestBehavior.opaque,
          child: _card(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text(label, style: AppText.bodyS.copyWith(color: AppColors.textSecondary))),
                if (onTap != null) const AppIcon('next', size: 14, color: AppColors.textSecondary),
              ],
            ),
            const SizedBox(height: 4),
            Text(value, style: AppText.titleL.copyWith(color: color)),
            const SizedBox(height: 2),
            Text(sub, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
          ],
        ),
          ),
        ),
      ),
    );
    return Row(
      children: [
        box('Total spent', formatRm(d.spent), AppColors.spending,
            ch == null ? 'nothing to compare yet' : '${ch >= 0 ? '+' : '−'}${(ch.abs() * 100).round()}% vs $_prevName',
            widget.onOpenReceipts),
        const SizedBox(width: 10),
        box('Food wasted', formatRm(d.wasted), AppColors.waste,
            '${(d.wasteShare * 100).toStringAsFixed(1)}% of spending'),
      ],
    );
  }

  Widget _budgetCard(Insights d) {
    final b = _budget;
    if (b == null) {
      return _card(
        child: Row(
          children: [
            Expanded(
              child: Text('Set a monthly budget to see your pace',
                  style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
            ),
            TextButton(onPressed: _editBudget, child: const Text('Set budget')),
          ],
        ),
      );
    }
    final used = d.spent / b;
    final left = b - d.spent;
    final daysLeft = DateTime(_today.year, _today.month + 1, 0).day - _today.day;
    final pace = projectedMonthSpend(d.spent, _today);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Text('${_monthNames[_today.month - 1]} budget', style: AppText.titleS)),
              TextButton(onPressed: _editBudget, child: const Text('Edit')),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(formatRm(d.spent), style: AppText.titleL.copyWith(color: AppColors.spending)),
              const SizedBox(width: 6),
              Text('of ${formatRm(b)}', style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: used.clamp(0, 1),
              minHeight: 8,
              color: used > 1 ? AppColors.waste : AppColors.spending,
              backgroundColor: AppColors.spendingBg,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Text('${(used * 100).round()}% used',
                  style: AppText.labelS.copyWith(color: used > 1 ? AppColors.waste : AppColors.spending)),
              const Spacer(),
              Text(
                left >= 0
                    ? '${formatRm(left)} left · $daysLeft days to go'
                    : '${formatRm(-left)} over',
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
          if (pace > b && left >= 0) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.soonBg, borderRadius: BorderRadius.circular(10)),
              child: Row(
                children: [
                  const AppIcon('alert', size: 16, color: AppColors.soon),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      "At this pace you'll spend about ${formatRm(pace)} by the end of the month.",
                      style: AppText.bodyS.copyWith(color: AppColors.soon),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _billLink() => AppCard(
    child: InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => WasteBillScreen(
            repo: widget.repo,
            onPlanMeals: widget.onOpenRecipes,
            today: widget.today,
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        child: Row(
          children: [
            const AppIcon('receipt', size: 20, color: AppColors.waste),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text("This week's waste bill", style: AppText.labelL),
                  Text('What went in the bin, item by item',
                      style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                ],
              ),
            ),
            const AppIcon('next', size: 18, color: AppColors.textSecondary),
          ],
        ),
      ),
    ),
  );

  Widget _chart(Insights d) {
    final top = d.bars.fold<double>(1, (m, b) => [m, b.spent, b.wasted].reduce((a, c) => a > c ? a : c));
    Widget legend(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(t, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
      ],
    );
    Widget bar(double v, Color c) => Column(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        if (v > 0 && _span == Span.month)
          Text(v >= 10 ? v.round().toString() : v.toStringAsFixed(1),
              style: AppText.labelS.copyWith(color: c, fontSize: 11)),
        const SizedBox(height: 2),
        Container(
          width: _span == Span.month ? 18 : 8,
          height: v <= 0 ? 2 : (110 * v / top).clamp(3, 110),
          decoration: BoxDecoration(
            color: v <= 0 ? AppColors.border : c,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
          ),
        ),
      ],
    );
    return Semantics(
      label: 'Spending versus waste: ${[for (final b in d.bars) '${b.label} spent ${formatRm(b.spent)}, wasted ${formatRm(b.wasted)}'].join('; ')}',
      excludeSemantics: true,
      child: _card(
        child: Column(
          children: [
            Row(
              children: [
                Expanded(child: Text('Spending vs waste', style: AppText.titleS)),
                legend(AppColors.spending, 'Spent'),
                const SizedBox(width: 10),
                legend(AppColors.waste, 'Wasted'),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 140,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (final b in d.bars)
                    Expanded(
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [bar(b.spent, AppColors.spending), const SizedBox(width: 3), bar(b.wasted, AppColors.waste)],
                      ),
                    ),
                ],
              ),
            ),
            const Divider(height: 1, color: AppColors.border),
            const SizedBox(height: 6),
            Row(
              children: [
                for (final b in d.bars)
                  Expanded(
                    child: Text(b.label, textAlign: TextAlign.center,
                        style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _categories(Insights d) {
    final top = d.groups.map((g) => g.spent).reduce((a, b) => a > b ? a : b);
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Spending by category', style: AppText.titleS),
          const SizedBox(height: 12),
          for (final g in d.groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(child: Text(g.group, style: AppText.bodyM)),
                      Text(formatRm(g.spent), style: AppText.labelM),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(3),
                    child: LinearProgressIndicator(
                      value: g.spent / top,
                      minHeight: 6,
                      color: const Color(0xFF7A6A5C),
                      backgroundColor: const Color(0xFFF3ECE4),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _wasted(Insights d) => AppCard(
    child: Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(
            children: [
              Expanded(child: Text('Most wasted', style: AppText.titleS)),
              Text('${formatRm(d.wasted)} ${_span == Span.month ? 'this month' : 'this year'}',
                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
            ],
          ),
        ),
        for (final (n, w) in d.mostWasted.indexed) WastedRow(item: w, first: n == 0),
      ],
    ),
  );

  Widget _empty() => _card(
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(color: AppColors.spendingBg, shape: BoxShape.circle),
          child: const Center(child: AppIcon('chart', size: 30)),
        ),
        const SizedBox(height: 14),
        Text('Not enough data yet', style: AppText.titleM),
        const SizedBox(height: 6),
        Text(
          "Scan a receipt and we'll show where your grocery money goes, and how much ends up in the bin.",
          textAlign: TextAlign.center,
          style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 16),
        FilledButton(onPressed: widget.onScan, child: const Text('Scan a receipt')),
      ],
    ),
  );
}

/// Owns its text controller so it outlives the dialog's closing animation.
class BudgetDialog extends StatefulWidget {
  const BudgetDialog({super.key, required this.initial});
  final double? initial;

  @override
  State<BudgetDialog> createState() => BudgetDialogState();
}

class BudgetDialogState extends State<BudgetDialog> {
  late final _c = TextEditingController(text: widget.initial?.toStringAsFixed(0) ?? '');

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Monthly grocery budget'),
    content: TextField(
      controller: _c,
      autofocus: true,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(prefixText: 'RM ', hintText: '600'),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(
        onPressed: () {
          final n = parseAmount(_c.text);
          if (n != null && n > 0) Navigator.pop(context, round2(n));
        },
        child: const Text('Save'),
      ),
    ],
  );
}


/// Month view: a year switcher over a grid of the 12 months. Year view: the recent years.
/// Nothing after [today] can be picked.
class PeriodPicker extends StatefulWidget {
  const PeriodPicker({super.key, required this.span, required this.selected, required this.today});
  final Span span;
  final DateTime selected, today;

  @override
  State<PeriodPicker> createState() => _PeriodPickerState();
}

class _PeriodPickerState extends State<PeriodPicker> {
  static const _years = 5; // how far back the picker reaches
  late int _year = widget.selected.year;

  Widget _cell(String label, {required bool on, required bool enabled, required VoidCallback onTap}) =>
      Material(
        color: on ? AppColors.accent : (enabled ? AppColors.card : Colors.transparent),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: on ? AppColors.accent : AppColors.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: enabled ? onTap : null,
          child: Center(
            child: Text(
              label,
              style: AppText.labelM.copyWith(
                color: on ? AppColors.onBrand : (enabled ? AppColors.text : AppColors.border),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final t = widget.today, first = t.year - _years;
    final month = widget.span == Span.month;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(month ? 'Choose a month' : 'Choose a year', style: AppText.titleM),
            const SizedBox(height: 12),
            if (month) ...[
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous year',
                    onPressed: _year > first ? () => setState(() => _year--) : null,
                    icon: AppIcon('back', size: 18, color: _year > first ? AppColors.text : AppColors.border),
                  ),
                  Expanded(child: Text('$_year', textAlign: TextAlign.center, style: AppText.titleS)),
                  IconButton(
                    tooltip: 'Next year',
                    onPressed: _year < t.year ? () => setState(() => _year++) : null,
                    icon: AppIcon('next', size: 18, color: _year < t.year ? AppColors.text : AppColors.border),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            GridView.count(
              crossAxisCount: month ? 4 : 3,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: 2.2,
              children: month
                  ? [
                      for (var m = 1; m <= 12; m++)
                        _cell(
                          _monthNames[m - 1].substring(0, 3),
                          on: _year == widget.selected.year && m == widget.selected.month,
                          enabled: _year < t.year || m <= t.month,
                          onTap: () => Navigator.pop(context, DateTime(_year, m)),
                        ),
                    ]
                  : [
                      for (var y = first; y <= t.year; y++)
                        _cell(
                          '$y',
                          on: y == widget.selected.year,
                          enabled: true,
                          onTap: () => Navigator.pop(context, DateTime(y)),
                        ),
                    ],
            ),
          ],
        ),
      ),
    );
  }
}


/// One Most wasted line, written like the waste bill ("4 pcs · thrown away"). Tap to see each time.
class WastedRow extends StatefulWidget {
  const WastedRow({super.key, required this.item, this.first = false});
  final WastedItem item;
  final bool first;

  @override
  State<WastedRow> createState() => _WastedRowState();
}

class _WastedRowState extends State<WastedRow> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final w = widget.item;
    final sub = AppText.bodyS.copyWith(color: AppColors.textSecondary);
    return Container(
      decoration: BoxDecoration(
        border: widget.first ? null : const Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        children: [
          Semantics(
            button: true,
            expanded: _open,
            label: '${w.name}, ${w.line}, ${formatRm(w.lost)}. ${_open ? 'Hide' : 'Show'} each time',
            excludeSemantics: true,
            child: InkWell(
              onTap: () => setState(() => _open = !_open),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(10)),
                      child: Center(child: FoodIcon(w.category, name: w.name, size: 22)),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [Text(w.name, style: AppText.labelL), Text(w.line, style: sub)],
                      ),
                    ),
                    Text(formatRm(w.lost), style: AppText.labelL.copyWith(color: AppColors.waste)),
                    const SizedBox(width: 4),
                    AnimatedRotation(
                      turns: _open ? 0.5 : 0,
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      child: const AppIcon('down', size: 14, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
            ),
          ),
          // A timeline of each time, newest first: one dot per time on a soft red line.
          if (_open)
            Container(
              margin: const EdgeInsets.fromLTRB(66, 0, 16, 12),
              padding: const EdgeInsets.only(left: 16),
              decoration: const BoxDecoration(
                border: Border(left: BorderSide(color: AppColors.urgentBg, width: 2)),
              ),
              child: Column(
                children: [
                  for (final r in w.rows.reversed)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Transform.translate(
                            offset: const Offset(-22, 3),
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: AppColors.card,
                                shape: BoxShape.circle,
                                border: Border.all(color: AppColors.waste, width: 2),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Transform.translate(
                              offset: const Offset(-10, 0),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(_dayMonth(r.day), style: AppText.labelM),
                                  Text(wasteLine(r.qty, r.unit, wasteReason(r.reason)), style: sub),
                                ],
                              ),
                            ),
                          ),
                          Text(formatRm(r.amount), style: AppText.bodyS),
                        ],
                      ),
                    ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  static String _dayMonth(DateTime d) => '${d.day} ${_monthNames[d.month - 1].substring(0, 3)}';
}
