import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../insights/data/insights_repository.dart';
import '../../insights/data/summary_repository.dart';
import '../../pantry/presentation/add_item_screen.dart';
import '../../pantry/domain/freshness.dart';
import '../../pantry/presentation/item_detail_screen.dart';
import '../../pantry/domain/pantry_item.dart';
import '../../pantry/data/pantry_repository.dart';
import '../../pantry/presentation/widgets/pantry_row.dart';
import '../../notifications/presentation/notification_bell.dart';
import '../../profile/presentation/profile_avatar.dart';
import '../../receipts/data/receipt_queue.dart';
import '../../recipes/domain/recipe.dart';
import '../../recipes/data/recipe_repository.dart';
import '../../recipes/presentation/recipe_detail_screen.dart';
import '../../recipes/presentation/recipes_screen.dart' show RecipeCache, RecipePhoto, UseChip, shortName;
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/home_money.dart';

const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];

/// What needs attention today: the month's money and the food to use first.
class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.pantry,
    required this.summary,
    required this.onOpenPantry,
    required this.onOpenInsights,
    required this.onScan,
    required this.onOpenProfile,
    this.queue,
    this.onReadQueued,
    this.recipeCache,
    this.recipes,
    this.onOpenRecipes,
    this.unread,
    this.onOpenNotifications,
    this.onOpenWasteBill,
    this.insights,
  });
  final InsightsRepository? insights; // the budget bar, last month's comparison and the 4-week chart
  final ValueListenable<int>? unread;
  final VoidCallback? onOpenNotifications;
  final VoidCallback? onOpenWasteBill;
  final RecipeCache? recipeCache;
  final RecipeRepository? recipes; // so "Cook it" can open the recipe and remember it as cooked
  final VoidCallback? onOpenRecipes;
  final ReceiptQueue? queue;
  final ValueChanged<String>? onReadQueued;
  final PantryRepository pantry;
  final SummaryRepository summary;
  final VoidCallback onOpenPantry, onOpenInsights, onScan, onOpenProfile;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<PantryItem>? _items;
  MonthTotals? _totals;
  String? _name;
  double? _budget;
  double? _prevWasted; // the same days of last month
  List<WeekBar>? _weeks;
  String? _tip;
  bool _error = false;
  List<String> _waiting = []; // receipt photos taken offline, not yet read

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await widget.pantry.activeItems();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
    // Money and name are extras: Home still works without them.
    widget.summary.monthTotals(DateTime.now()).then((t) {
      if (mounted) setState(() => _totals = t);
    }).catchError((_) {});
    widget.queue?.ids().then((w) {
      if (mounted) setState(() => _waiting = w);
    }).catchError((_) {});
    widget.summary.displayName().then((n) {
      if (mounted) setState(() => _name = n);
    }).catchError((_) {});
    if (widget.insights != null) _loadMoney(widget.insights!);
  }

  Future<void> _loadMoney(InsightsRepository repo) async {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    final month = DateTime(now.year, now.month), lastMonth = DateTime(now.year, now.month - 1);
    // Same days of last month, cut at its end when it is shorter (31 March -> all of February).
    final sameDays = DateTime(now.year, now.month - 1, now.day + 1);
    final lastEnd = sameDays.isAfter(month) ? month : sameDays;
    try {
      // Waste from the start of last month covers the comparison, the 4 weeks and this month.
      final (spend, waste, budget) =
          await (repo.spending(fourWeeksStart(now), tomorrow), repo.waste(lastMonth, tomorrow), repo.budget()).wait;
      if (!mounted) return;
      setState(() {
        _budget = budget;
        _weeks = lastFourWeeks(now, spend, waste);
        _prevWasted = waste.where((r) => r.day.isBefore(lastEnd)).fold<double>(0, (t, r) => t + r.amount);
        _tip = wasteTip(waste.where((r) => !r.day.isBefore(month)).toList());
      });
    } catch (_) {
      // Extras again: Home shows the month's totals without the chart.
    }
  }

  Future<void> _open(PantryItem item) async {
    final action = await Navigator.push<DetailAction>(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item, repo: widget.pantry)),
    );
    if (action != null && mounted) _resolve(item, action);
    await _load();
  }

  /// Used it / Threw it away from detail: hidden at once, written when the Undo message closes.
  void _resolve(PantryItem item, DetailAction a) {
    setState(() => _items = _items?.where((i) => i.id != item.id || a.qty < item.quantity).toList());
    showUndo(
      ScaffoldMessenger.of(context)..hideCurrentSnackBar(),
      message: a.waste
          ? '${item.name} logged as waste · ${formatRm(a.qty * item.unitPrice)}'
          : 'Used ${item.name}',
      icon: a.waste ? 'trash' : 'check',
      onUndo: _load,
    ).closed.then((why) async {
      if (why == SnackBarClosedReason.action) return;
      try {
        await (a.waste ? widget.pantry.discard : widget.pantry.markUsed)(item.id, a.qty);
      } catch (_) {
        // Shown again by the reload below; the user can retry from there.
      }
      await _load();
    });
  }

  Future<void> _addManually() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddItemScreen(repo: widget.pantry)),
    );
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final items = _items;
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
                        Text(
                          '${_weekdays[now.weekday - 1]}, ${now.day} ${_months[now.month - 1]}',
                          style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                        ),
                        Text(_name == null ? 'Hi there' : 'Hi, $_name', style: AppText.titleL),
                      ],
                    ),
                  ),
                  if (widget.onOpenNotifications != null) ...[
                    NotificationBell(
                      unread: widget.unread ?? ValueNotifier(0),
                      onTap: widget.onOpenNotifications!,
                    ),
                    const SizedBox(width: 10),
                  ],
                  ProfileAvatar(name: _name, onTap: widget.onOpenProfile),
                ],
              ),
              const SizedBox(height: 16),
              if (_waiting.isNotEmpty) ...[_waitingCard(), const SizedBox(height: 12)],
              if (_error)
                _note("Couldn't load your pantry. Pull down to try again.")
              else if (items == null)
                const Padding(
                  padding: EdgeInsets.only(top: 80),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (items.isEmpty)
                ..._firstRun()
              else
                ..._today(items),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _today(List<PantryItem> items) {
    final soon = items.where((i) => i.daysLeft <= 3).toList(); // already sorted, soonest first
    final atRisk = soon.fold<double>(0, (s, i) => s + i.quantity * i.unitPrice);
    final weeks = _weeks;
    return [
      _headline(items.length),
      const SizedBox(height: 20),
      _sectionHeader(soon.isEmpty ? 'Use these first' : 'Use these first · ${formatRm(atRisk)}', 'See all',
          widget.onOpenPantry),
      if (soon.isEmpty)
        _note('Nothing expires in the next 3 days. Nice.')
      else
        for (final i in soon.take(3)) PantryRow(item: i, onTap: () => _open(i)),
      if (soon.isNotEmpty && widget.onOpenRecipes != null) ...[
        const SizedBox(height: 20),
        _sectionHeader('Cook before it expires', 'See all', widget.onOpenRecipes!),
        _recipes(items, soon),
      ],
      if (weeks != null || widget.onOpenWasteBill != null) ...[
        const SizedBox(height: 20),
        _sectionHeader('Spending & waste', 'Insights', widget.onOpenInsights),
        if (weeks != null) _chart(weeks),
        if (weeks != null && widget.onOpenWasteBill != null) const SizedBox(height: 12),
        if (widget.onOpenWasteBill != null) _wasteBillLink(),
      ],
    ];
  }

  Widget _sectionHeader(String title, String action, VoidCallback onTap) => Row(
    children: [
      Expanded(child: Text(title, style: AppText.titleM)),
      TextButton(onPressed: onTap, child: Text(action)),
    ],
  );

  String _rm0(double v) => 'RM ${v.round()}';

  Widget _wasteBillLink() => AppCard(
    child: InkWell(
      onTap: widget.onOpenWasteBill,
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

  /// The month's waste in ringgit, against the same days of last month, over the budget bar.
  Widget _headline(int count) {
    final t = _totals, budget = _budget, prev = _prevWasted;
    final diff = t == null || prev == null || (t.wasted == 0 && prev == 0) ? null : t.wasted - prev;
    final secondary = AppText.bodyS.copyWith(color: AppColors.textSecondary);
    return Semantics(
      button: true,
      label: 'Open Insights',
      child: AppCard(
        child: InkWell(
          onTap: widget.onOpenInsights,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(child: Text('Lost to waste this month', style: secondary)),
                    const AppIcon('next', size: 18, color: AppColors.textSecondary),
                  ],
                ),
                const SizedBox(height: 2),
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(t == null ? '–' : formatRm(t.wasted),
                        style: AppText.display.copyWith(color: AppColors.waste)),
                    if (diff != null) _change(diff),
                  ],
                ),
                if (t != null) ...[
                  const SizedBox(height: 12),
                  if (budget != null && budget > 0) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: (t.spent / budget).clamp(0, 1).toDouble(),
                        minHeight: 6,
                        color: t.spent > budget ? AppColors.urgent : AppColors.spending,
                        backgroundColor: AppColors.spendingBg,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          budget != null && budget > 0
                              ? '${_rm0(t.spent)} of ${_rm0(budget)} budget spent'
                              : '${formatRm(t.spent)} spent this month',
                          style: secondary,
                        ),
                      ),
                      Text('$count items in pantry', style: secondary),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _change(double diff) {
    final good = diff <= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: good ? AppColors.freshBg : AppColors.urgentBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        diff == 0
            ? 'Same as last month'
            : '${formatRm(diff.abs())} ${good ? 'less' : 'more'} than last month',
        style: AppText.labelS.copyWith(color: good ? AppColors.fresh : AppColors.urgent),
      ),
    );
  }

  /// The generated recipes side by side, or a nudge to get some for what expires soon.
  Widget _recipes(List<PantryItem> items, List<PantryItem> soon) {
    final list = widget.recipeCache?.value ?? const <Recipe>[];
    if (list.isEmpty) return _nudge(soon);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    final width = (MediaQuery.sizeOf(context).width - 70).clamp(240.0, 340.0);
    return SizedBox(
      height: 110 + 104 * scale,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none, // the next card peeks in from the edge
        itemCount: list.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => SizedBox(width: width, child: _recipeCard(list[i], i, items)),
      ),
    );
  }

  void _cook(Recipe r, int index, List<PantryItem> items) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => RecipeDetailScreen(
        recipe: r,
        index: index,
        pantry: widget.pantry,
        items: items,
        onCooked: widget.recipes?.saveCooked,
      ),
    ),
  ).then((_) => _load()); // cooking may have used things up

  Widget _recipeCard(Recipe r, int index, List<PantryItem> items) {
    // The food it saves first: the one expiring soonest.
    final first = (r.uses(items)..sort((a, b) => a.daysLeft.compareTo(b.daysLeft))).firstOrNull;
    return AppCard(
      child: InkWell(
        onTap: () => _cook(r, index, items),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            RecipePhoto(r, index, height: 110),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.title, style: AppText.titleS, maxLines: 1, overflow: TextOverflow.ellipsis),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(
                          child: first == null
                              ? Text('${r.servings} servings',
                                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary))
                              : Align(alignment: Alignment.centerLeft, child: UseChip(first)),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: () => _cook(r, index, items),
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 40),
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            textStyle: AppText.labelM,
                          ),
                          child: const Text('Cook it'),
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
    );
  }

  Widget _nudge(List<PantryItem> soon) {
    // Names as the receipt wrote them ("Dutch Lady Milk"); two keep it to one line.
    final list = soon.take(2).map((i) => shortName(i.name)).join(' and ');
    return AppCard(
      child: InkWell(
        onTap: widget.onOpenRecipes,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Cook with your $list', style: AppText.labelL),
                    const SizedBox(height: 4),
                    Text('Get three recipe ideas before they go off',
                        style: AppText.bodyS.copyWith(color: AppColors.accent)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: AppColors.soonBg, borderRadius: BorderRadius.circular(14)),
                child: const Center(child: AppIcon('pot', size: 28)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Four weeks of spending, the wasted part on top of each bar, and one line about the waste.
  Widget _chart(List<WeekBar> weeks) {
    final spent = weeks.fold<double>(0, (t, w) => t + w.spent);
    final wasted = weeks.fold<double>(0, (t, w) => t + w.wasted);
    final top = weeks.fold<double>(0, (t, w) => math.max(t, math.max(w.spent, w.wasted)));
    final secondary = AppText.labelS.copyWith(color: AppColors.textSecondary);
    Widget key(Color c, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 8, height: 8, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 6),
        Text(label, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
      ],
    );
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Last 4 weeks', style: AppText.labelL),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${_rm0(spent)} spent',
                            style: AppText.labelS.copyWith(color: AppColors.spending)),
                        TextSpan(text: ' · ', style: secondary),
                        TextSpan(text: '${formatRm(wasted)} wasted',
                            style: AppText.labelS.copyWith(color: AppColors.waste)),
                        if (spent > 0) TextSpan(text: ' (${(wasted / spent * 100).round()}%)', style: secondary),
                      ]),
                    ),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [key(AppColors.spending, 'Spent'), const SizedBox(height: 4), key(AppColors.waste, 'Wasted')],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Semantics(
            container: true,
            excludeSemantics: true,
            label: weeks
                .map((w) => '${w.label}: ${formatRm(w.spent)} spent, ${formatRm(w.wasted)} wasted')
                .join('. '),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final (i, w) in weeks.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  Expanded(child: _bar(w, top)),
                ],
              ],
            ),
          ),
          if (_tip != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(color: AppColors.soonBg, borderRadius: BorderRadius.circular(12)),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(Icons.auto_awesome_outlined, size: 16, color: AppColors.soon),
                  const SizedBox(width: 8),
                  Expanded(child: Text(_tip!, style: AppText.bodyS)),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _bar(WeekBar w, double top) {
    const h = 96.0;
    final fill = top == 0 ? 0.0 : math.max(w.spent, w.wasted) / top * h;
    final red = w.wasted == 0 ? 0.0 : math.min(fill, math.max(3.0, w.wasted / top * h)); // 3px stays visible
    final strong = w.current ? AppColors.text : AppColors.textSecondary;
    return Column(
      children: [
        Text(w.wasted > 0 ? formatRm(w.wasted) : '–', style: AppText.labelS.copyWith(color: AppColors.waste)),
        const SizedBox(height: 4),
        Container(
          height: h,
          clipBehavior: Clip.antiAlias,
          alignment: Alignment.bottomCenter,
          decoration: BoxDecoration(color: AppColors.spendingBg, borderRadius: BorderRadius.circular(8)),
          child: Container(
            height: fill,
            alignment: Alignment.topCenter,
            color: w.current ? AppColors.spending : AppColors.spending.withValues(alpha: .55),
            child: Container(height: red, color: AppColors.waste),
          ),
        ),
        const SizedBox(height: 6),
        Text(_rm0(w.spent), style: AppText.labelS.copyWith(color: strong)),
        Text(w.label,
            style: (w.current ? AppText.labelS : AppText.bodyS).copyWith(color: strong),
            maxLines: 1,
            overflow: TextOverflow.ellipsis),
      ],
    );
  }

  Widget _waitingCard() {
    final n = _waiting.length;
    return Semantics(
      button: true,
      child: AppCard(
        child: InkWell(
          onTap: () => widget.onReadQueued?.call(_waiting.first),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
            child: Row(
              children: [
                const AppIcon('receipt', size: 22, color: AppColors.soon),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('$n ${n == 1 ? 'receipt' : 'receipts'} waiting to be read', style: AppText.labelL),
                      Text("Tap to read it now. If you're still offline, we'll keep it.",
                          style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                    ],
                  ),
                ),
                const AppIcon('next', size: 18, color: AppColors.textSecondary),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _note(String text) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Text(text, style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
  );

  List<Widget> _firstRun() => [
    AppCard(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
            child: const Center(child: FoodIcon('other', size: 36)),
          ),
          const SizedBox(height: 16),
          Text('Your pantry is empty', style: AppText.titleM),
          const SizedBox(height: 6),
          Text(
            "Scan your first grocery receipt and we'll track every expiry date for you.",
            textAlign: TextAlign.center,
            style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: widget.onScan, child: const Text('Scan a receipt')),
          TextButton(onPressed: _addManually, child: const Text('or add an item manually')),
        ],
      ),
    ),
    const SizedBox(height: 24),
    Text('How Simpan works', style: AppText.titleM),
    const SizedBox(height: 10),
    AppCard(
      child: Column(
        children: [
          for (final (n, title, sub) in [
            (1, 'Scan a receipt', 'We read the items, prices and store for you'),
            (2, 'Get alerts before food expires', 'A reminder 1 day before, with recipe ideas'),
            (3, 'See what waste costs you', 'Monthly spending vs waste, in ringgit'),
          ])
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                border: n < 3 ? const Border(bottom: BorderSide(color: AppColors.border)) : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: const BoxDecoration(color: AppColors.freshBg, shape: BoxShape.circle),
                    child: Center(
                      child: Text('$n', style: AppText.labelM.copyWith(color: AppColors.fresh)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: AppText.labelL),
                        Text(sub, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  ];
}
