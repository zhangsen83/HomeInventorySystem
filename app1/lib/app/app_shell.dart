import 'dart:math' as math;

import 'dart:async';

import 'package:flutter/material.dart';

import '../features/home/presentation/home_screen.dart';
import '../features/insights/data/insights_repository.dart';
import '../features/insights/presentation/insights_screen.dart';
import '../features/insights/data/summary_repository.dart';
import '../features/insights/presentation/waste_bill_screen.dart';
import '../features/notifications/domain/inbox.dart';
import '../features/notifications/presentation/notifications_screen.dart';
import '../features/notifications/data/reminders.dart';
import '../features/pantry/domain/freshness.dart';
import '../features/pantry/presentation/item_detail_screen.dart';
import '../features/pantry/domain/pantry_item.dart';
import '../features/pantry/data/pantry_repository.dart';
import '../features/pantry/presentation/history_screen.dart';
import '../features/pantry/presentation/pantry_screen.dart';
import '../features/profile/data/profile_repository.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/recipes/data/recipe_repository.dart';
import '../features/notifications/presentation/notification_bell.dart';
import '../features/profile/presentation/profile_avatar.dart';
import '../features/recipes/presentation/recipes_screen.dart';
import '../features/receipts/data/receipt_queue.dart';
import '../features/receipts/data/receipt_repository.dart';
import '../features/receipts/presentation/receipts_screen.dart';
import '../features/receipts/presentation/scan_flow.dart';
import '../features/receipts/data/speech_input.dart';
import '../core/theme/theme.dart';
import '../core/widgets/icons.dart';
import '../core/widgets/widgets.dart';

enum AppTab { home, pantry, scan, recipes, insights }

/// The signed-in app: four tabs plus the raised Scan button in the middle.
class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.repo,
    required this.receipts,
    required this.summary,
    required this.recipes,
    required this.insights,
    required this.profile,
    this.pick,
    this.speech,
    required this.queue,
    required this.reminders,
    this.reminderSettings,
  });
  final Reminders reminders;
  final ReminderSettings? reminderSettings; // null where reminders can't run (web)
  final PantryRepository repo;
  final ReceiptRepository receipts;
  final SummaryRepository summary;
  final RecipeRepository recipes;
  final InsightsRepository insights;
  final ProfileRepository profile;
  final PickPhoto? pick; // previews and tests skip the real camera
  final SpeechInput? speech; // ...and the real microphone
  final ReceiptQueue queue; // receipts photographed with no signal

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  AppTab _tab = AppTab.home;
  // Home and Pantry show the same items; bumping a version rebuilds that tab so it reloads.
  int _homeVersion = 0, _pantryVersion = 0, _recipesVersion = 0, _insightsVersion = 0;
  final _recipeCache = RecipeCache();
  bool _goRecipes = false; // "Plan meals" on Receipt saved
  bool _pantryEmpty = false; // the Pantry's welcome points at Scan, which pulses with it

  final _unread = ValueNotifier<int>(0);
  final _name = ValueNotifier<String?>(null); // for the profile button on Recipes and Insights
  final _seen = InboxSeen();
  StreamSubscription<ReminderTap>? _tapSub;

  @override
  void initState() {
    super.initState();
    _tapSub = widget.reminders.taps.listen(_onReminder);
    _loadName();
    widget.reminders.start().then((_) => _refresh()).catchError((e) => debugPrint('Reminders failed to start: $e'));
  }

  Future<void> _openHistory() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => HistoryScreen(repo: widget.repo)),
    );
    // Something came back: the pantry, Home's money and Insights' waste all moved.
    if (changed == true && mounted) {
      setState(() {
        _pantryVersion++;
        _homeVersion++;
        _insightsVersion++;
      });
      unawaited(_refresh());
    }
  }

  void _openReceipts() => Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => ReceiptsScreen(repo: widget.receipts)),
  );

  /// Reschedules reminders and recounts unread notifications after anything may have changed.
  Future<void> _refresh() async {
    try {
      final items = await widget.repo.activeItems();
      unawaited(widget.reminders.schedule(items).catchError((_) {}));
      final (inbox, seen) = await (_loadInbox(items), _seen.load()).wait;
      if (mounted) _unread.value = inbox.where((i) => !seen.contains(i.key)).length;
    } catch (_) {}
  }

  Future<List<InboxItem>> _loadInbox([List<PantryItem>? known]) async {
    final now = DateTime.now();
    final monday = weekStart(now);
    final items = known ?? await widget.repo.activeItems();
    double? spent, budget;
    var lastWeek = 0.0;
    try {
      final r = await (
        widget.summary.monthTotals(now),
        widget.insights.budget(),
        widget.insights.waste(monday.subtract(const Duration(days: 7)), monday),
      ).wait;
      spent = r.$1.spent;
      budget = r.$2;
      lastWeek = r.$3.fold(0.0, (s, w) => s + w.amount);
    } catch (_) {} // the money lines are extras; expiry still shows
    return buildInbox(items: items, today: now, spentThisMonth: spent, budget: budget, lastWeekWaste: lastWeek);
  }

  void _bump() => setState(() {
    _homeVersion++;
    _pantryVersion++;
  });

  Future<void> _openItem(String id, {bool waste = false}) async {
    final item = (await widget.repo.activeItems()).where((i) => i.id == id).firstOrNull;
    if (!mounted) return;
    if (item == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("That item isn't in your pantry any more.")),
      );
      return;
    }
    final action = await Navigator.push<DetailAction>(
      context,
      MaterialPageRoute(builder: (_) => ItemDetailScreen(item: item, repo: widget.repo, askWaste: waste)),
    );
    if (action != null && mounted) _resolve(item, action.qty, waste: action.waste);
    if (mounted) _bump();
  }

  /// Used it / Threw it away from outside the lists: written when the Undo message closes.
  void _resolve(PantryItem item, double qty, {required bool waste}) {
    showUndo(
      ScaffoldMessenger.of(context)..hideCurrentSnackBar(),
      message: waste
          ? '${item.name} logged as waste · ${formatRm(qty * item.unitPrice)}'
          : '${item.name} marked as used',
      icon: waste ? 'trash' : 'check',
      onUndo: () {},
    ).closed.then((why) async {
      if (why == SnackBarClosedReason.action) return;
      try {
        await (waste ? widget.repo.discard : widget.repo.markUsed)(item.id, qty);
      } catch (_) {}
      if (mounted) {
        _bump();
        unawaited(_refresh());
      }
    });
  }

  /// A reminder was tapped or one of its buttons pressed (FR6).
  Future<void> _onReminder(ReminderTap tap) async {
    final id = tap.itemId;
    if (id == null) return _select(AppTab.home);
    if (tap.action == 'used') {
      final item = (await widget.repo.activeItems()).where((i) => i.id == id).firstOrNull;
      if (item != null && mounted) _resolve(item, item.quantity, waste: false);
      return;
    }
    return _openItem(id, waste: tap.action == 'waste');
  }

  Future<void> _openInbox() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (c) => NotificationsScreen(
          load: _loadInbox,
          seen: _seen,
          onOpen: (i) async {
            Navigator.pop(c);
            switch (i.target) {
              case InboxTarget.item:
                await _openItem(i.itemId!);
              case InboxTarget.recipes:
                await _select(AppTab.recipes);
              case InboxTarget.insights:
                await _select(AppTab.insights);
              case InboxTarget.wasteBill:
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => WasteBillScreen(
                      repo: widget.insights,
                      onPlanMeals: () => _select(AppTab.recipes),
                    ),
                  ),
                );
            }
          },
        ),
      ),
    );
    unawaited(_refresh());
  }

  @override
  void dispose() {
    _tapSub?.cancel();
    _unread.dispose();
    _name.dispose();
    _recipeCache.dispose();
    super.dispose();
  }

  Future<void> _scan({String? queuedId}) async {
    final saved = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => widget.pick == null
            ? ScanFlow(
                receipts: widget.receipts,
                pantry: widget.repo,
                speech: widget.speech,
                queue: widget.queue,
                queuedId: queuedId,
                onPlanMeals: () => _goRecipes = true,
              )
            : ScanFlow(
                receipts: widget.receipts,
                pantry: widget.repo,
                pick: widget.pick!,
                speech: widget.speech,
                queue: widget.queue,
                queuedId: queuedId,
                onPlanMeals: () => _goRecipes = true,
              ),
      ),
    );
    if (!mounted) return;
    unawaited(_refresh());
    // Even with nothing saved, a photo may now be waiting: Home shows it.
    setState(() {
      _homeVersion++;
      _pantryVersion++;
      if (saved == true) _tab = _goRecipes ? AppTab.recipes : AppTab.pantry;
      if (_goRecipes) _recipesVersion++;
      _goRecipes = false;
    });
  }

  Future<void> _select(AppTab t) async {
    if (t == AppTab.scan) return _scan();
    if (t == _tab) return;
    if (t == AppTab.home) unawaited(_refresh());
    setState(() {
      if (t == AppTab.home) _homeVersion++;
      if (t == AppTab.pantry) _pantryVersion++;
      if (t == AppTab.recipes) _recipesVersion++;
      if (t == AppTab.insights) _insightsVersion++;
      _tab = t;
    });
  }

  Future<void> _openProfile() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProfileScreen(
          repo: widget.profile,
          reminders: widget.reminderSettings,
          onRemindersChanged: _refresh,
          onTestReminder: () async => widget.reminders.sendTest(await widget.repo.activeItems()),
          onOpenHistory: _openHistory,
          onOpenReceipts: _openReceipts,
        ),
      ),
    );
    if (mounted) setState(() => _homeVersion++); // the name may have changed
    _loadName();
  }

  Future<void> _loadName() async {
    try {
      _name.value = await widget.summary.displayName();
    } catch (_) {} // the button falls back to "?"
  }

  /// Bell and profile button for tabs other than Home, which draws its own.
  Widget _headerActions() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      NotificationBell(unread: _unread, onTap: _openInbox),
      const SizedBox(width: 10),
      ValueListenableBuilder<String?>(
        valueListenable: _name,
        builder: (_, n, _) => ProfileAvatar(name: n, onTap: _openProfile),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: AppTab.values.indexOf(_tab),
      children: [
        HomeScreen(
          key: ValueKey(_homeVersion),
          pantry: widget.repo,
          summary: widget.summary,
          insights: widget.insights,
          onOpenPantry: () => _select(AppTab.pantry),
          onOpenInsights: () => _select(AppTab.insights),
          onScan: () => _select(AppTab.scan),
          queue: widget.queue,
          onReadQueued: (id) => _scan(queuedId: id),
          recipeCache: _recipeCache,
          recipes: widget.recipes,
          onOpenRecipes: () => _select(AppTab.recipes),
          unread: _unread,
          onOpenNotifications: _openInbox,
          onOpenWasteBill: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => WasteBillScreen(
                repo: widget.insights,
                onPlanMeals: () => _select(AppTab.recipes),
              ),
            ),
          ),
          onOpenProfile: _openProfile,
        ),
        PantryScreen(
          key: ValueKey(_pantryVersion),
          repo: widget.repo,
          onEmptyChanged: (e) {
            if (mounted && e != _pantryEmpty) setState(() => _pantryEmpty = e);
          },
        ),
        const SizedBox.shrink(), // Scan is a pushed screen, not a tab
        RecipesScreen(
          key: ValueKey(_recipesVersion),
          pantry: widget.repo,
          recipes: widget.recipes,
          cache: _recipeCache,
          trailing: _headerActions(),
        ),
        InsightsScreen(
          key: ValueKey(_insightsVersion),
          repo: widget.insights,
          onScan: () => _select(AppTab.scan),
          onOpenRecipes: () => _select(AppTab.recipes),
          onOpenReceipts: _openReceipts,
          trailing: _headerActions(),
        ),
      ],
    ),
    bottomNavigationBar: BottomNav(
      current: _tab,
      onSelect: _select,
      pulseScan: _pantryEmpty && _tab == AppTab.pantry,
    ),
  );
}

class BottomNav extends StatelessWidget {
  const BottomNav({super.key, required this.current, required this.onSelect, this.pulseScan = false});
  final AppTab current;
  final ValueChanged<AppTab> onSelect;
  final bool pulseScan;

  static const _items = [
    (AppTab.home, 'home', 'Home'),
    (AppTab.pantry, 'box', 'Pantry'),
    (AppTab.scan, 'scan', 'Scan'),
    (AppTab.recipes, 'pot', 'Recipes'),
    (AppTab.insights, 'chart', 'Insights'),
  ];

  @override
  Widget build(BuildContext context) => Container(
    decoration: const BoxDecoration(
      color: AppColors.card,
      border: Border(top: BorderSide(color: AppColors.border)),
    ),
    // The home indicator only needs its own height (about 20pt of the 34pt inset on a modern iPhone);
    // reserving all of it leaves a gap under the labels.
    child: Padding(
      padding: EdgeInsets.only(bottom: math.max(0, MediaQuery.viewPaddingOf(context).bottom - 14)),
      child: SizedBox(
        height: 60,
        child: Row(
          children: [
            for (final (tab, icon, label) in _items)
              Expanded(child: _item(tab, icon, label)),
          ],
        ),
      ),
    ),
  );

  Widget _item(AppTab tab, String icon, String label) {
    final scan = tab == AppTab.scan;
    final active = tab == current;
    final color = active ? AppColors.accent : AppColors.textSecondary;
    return Semantics(
      label: scan ? 'Scan a receipt' : label,
      button: true,
      selected: active,
      excludeSemantics: true,
      child: InkWell(
        onTap: () => onSelect(tab),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            if (scan)
              // A round button that rises a little above the bar; the row keeps its height.
              SizedBox(
                height: 34,
                child: OverflowBox(
                  maxWidth: 52,
                  maxHeight: 52,
                  alignment: Alignment.bottomCenter,
                  child: ScanButton(pulse: pulseScan),
                ),
              )
            else
              AppIcon(icon, size: 22, color: color),
            const SizedBox(height: 4),
            Text(label, style: AppText.labelS.copyWith(color: color)),
            const SizedBox(height: 6),
          ],
        ),
      ),
    );
  }
}


/// The round Scan button in the bottom bar. With [pulse] a soft ring ripples out of it,
/// unless reduce motion is on.
class ScanButton extends StatefulWidget {
  const ScanButton({super.key, this.pulse = false});
  final bool pulse;

  @override
  State<ScanButton> createState() => _ScanButtonState();
}

class _ScanButtonState extends State<ScanButton> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));

  void _sync() {
    final on = widget.pulse && !MediaQuery.disableAnimationsOf(context);
    if (on && !_ring.isAnimating && _ring.value == 0) _ring.repeat(count: 4); // a few beats, then still
    if (!on) _ring.reset();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _sync();
  }

  @override
  void didUpdateWidget(ScanButton old) {
    super.didUpdateWidget(old);
    _sync();
  }

  @override
  void dispose() {
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _ring,
    builder: (_, child) {
      // The ring grows over the first 70% of each beat, then rests.
      final t = Curves.easeOut.transform((_ring.value / 0.7).clamp(0, 1));
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppColors.accent,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.accent.withValues(alpha: 0.35),
              blurRadius: 12,
              offset: const Offset(0, 6),
            ),
            if (_ring.isAnimating && t < 1)
              BoxShadow(
                color: AppColors.accent.withValues(alpha: 0.35 * (1 - t)),
                spreadRadius: 14 * t,
              ),
          ],
        ),
        child: child,
      );
    },
    child: const Center(child: AppIcon('scan', size: 22, color: AppColors.onBrand)),
  );
}
