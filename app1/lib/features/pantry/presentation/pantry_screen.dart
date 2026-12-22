import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import '../../onboarding/data/intro_flag.dart';
import '../../onboarding/presentation/widgets/intro_art.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import 'add_item_screen.dart';
import '../domain/freshness.dart';
import 'item_detail_screen.dart';
import '../domain/pantry_item.dart';
import '../data/pantry_repository.dart';
import '../data/recent_searches.dart';
import 'widgets/amount_sheet.dart';
import 'widgets/filter_sheet.dart';
import 'history_screen.dart';
import 'widgets/loop_arrow.dart';
import 'widgets/pantry_row.dart';

class PantryScreen extends StatefulWidget {
  const PantryScreen({super.key, required this.repo, this.onEmptyChanged});
  final PantryRepository repo;
  /// Told when the pantry becomes empty or stops being so; the shell then pulses Scan.
  final ValueChanged<bool>? onEmptyChanged;

  @override
  State<PantryScreen> createState() => _PantryScreenState();
}

class _PantryScreenState extends State<PantryScreen> {
  List<PantryItem> _items = [];
  Storage? _filter; // null = All
  String _query = '';
  final _searchCtl = TextEditingController();
  final _searchFocus = FocusNode();
  final _recentStore = RecentSearches();
  List<String> _recent = [];
  PantryFilter _f = const PantryFilter();
  Set<String>? _selected; // non-null while selecting several items
  bool _tip = false; // the one-time swipe tip
  static const _tipFlag = IntroFlag('swipe_tip_seen');
  bool _loading = true;
  bool _error = false;
  bool? _reportedEmpty;
  _Pending? _pending; // at most one action waiting on its Undo SnackBar
  late ScaffoldMessengerState
  _messenger; // cached so dispose() can hide the Undo

  @override
  void initState() {
    super.initState();
    _reload();
    _searchFocus.addListener(() => setState(() {})); // show or hide recent searches
    _recentStore.load().then((r) {
      if (mounted) setState(() => _recent = r);
    }).catchError((_) {});
    _tipFlag
        .seen()
        .then((seen) {
          if (!seen && mounted) setState(() => _tip = true);
        })
        .catchError((_) {}); // no preferences store (tests): no tip
  }

  void _remember() {
    final q = _query.trim();
    if (q.isEmpty) return;
    _recentStore.add(q).then((r) {
      if (mounted) setState(() => _recent = r);
    }).catchError((_) {});
  }

  void _searchFor(String q) {
    _searchCtl.text = q;
    setState(() => _query = q);
    _searchFocus.unfocus();
    _remember();
  }

  void _closeTip() {
    setState(() => _tip = false);
    _tipFlag.markSeen().catchError((_) {});
  }

  /// Commits the pending action now, so the server never hands back a row it
  /// already removed and detail never opens on stale optimistic state.
  Future<void> _flush() async {
    final p = _pending;
    if (p == null) return;
    _messenger.hideCurrentSnackBar();
    await _commit(p);
  }

  /// Seam for Tasks 7/8/9: call after any mutation.
  Future<void> _reload() async {
    await _flush();
    try {
      final items = await widget.repo.activeItems();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = false;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = true;
        _loading = false;
      });
    }
  }

  void _swipeDiscard(PantryItem item) async {
    final qty = await showAmountSheet(context, item: item, waste: true);
    if (qty == null || !mounted) return;
    _resolve(item, qty, waste: true);
  }

  void _resolve(PantryItem item, double qty, {required bool waste}) =>
      _resolveMany([(item, qty)], waste: waste);

  /// Optimistically applies the changes; the RPCs run only when the Undo
  /// SnackBar closes without Undo (waste_logs can't be deleted under RLS).
  void _resolveMany(List<(PantryItem, double)> changes, {required bool waste}) {
    final messenger = _messenger;
    // Commit now: hideCurrentSnackBar's closed future fires only after the exit animation.
    if (_pending != null) _commit(_pending!);
    messenger.hideCurrentSnackBar();
    final p = _Pending([
      for (final (item, qty) in changes)
        (item, qty, _items.indexWhere((i) => i.id == item.id)),
    ], waste);
    _pending = p;
    final by = {for (final (item, qty) in changes) item.id: qty};
    setState(() {
      _items = [
        for (final i in _items)
          if (by[i.id] == null)
            i
          else if (by[i.id]! < i.quantity)
            // Round to numeric(10,2) so a later "all of it" matches the DB exactly.
            i.copyWith(quantity: round2(i.quantity - by[i.id]!)),
      ];
    });
    final (item, qty) = changes.first;
    final money = changes.fold<double>(0, (s, c) => s + c.$2 * c.$1.unitPrice);
    showUndo(
      messenger,
      message: changes.length > 1
          ? (waste
                ? '${changes.length} items logged as waste · ${formatRm(money)}'
                : 'Used ${changes.length} items')
          : waste
          ? '${item.name} logged as waste · ${formatRm(qty * item.unitPrice)}'
          : 'Used ${item.name}',
      icon: waste ? 'trash' : 'check',
      onUndo: () => _undo(p),
    ).closed.then((reason) {
      if (reason != SnackBarClosedReason.action) _commit(p);
    });
  }

  void _undo(_Pending p) {
    if (p.committed) return;
    p.committed = true;
    if (_pending == p) _pending = null;
    _restore(p);
  }

  // shortcut: restores the pre-action snapshot, so a failed first action on an item
  // that has since had a second action overwrites the second's optimistic state;
  // pull-to-refresh corrects it. Upgrade to re-applying later actions if it shows up.
  void _restore(_Pending p, [Iterable<PantryItem>? only]) {
    if (!mounted) return;
    setState(() {
      for (final (item, _, index) in p.changes) {
        if (only != null && !only.contains(item)) continue;
        final rest = _items.where((i) => i.id != item.id).toList();
        _items = rest..insert(index.clamp(0, rest.length), item);
      }
    });
  }

  Future<void> _commit(_Pending p) async {
    if (p.committed) return;
    p.committed = true;
    if (_pending == p) _pending = null;
    final failed = <PantryItem>[];
    for (final (item, qty, _) in p.changes) {
      try {
        await (p.waste ? widget.repo.discard : widget.repo.markUsed)(
          item.id,
          qty,
        );
      } catch (_) {
        failed.add(item);
      }
    }
    if (failed.isEmpty || !mounted) return;
    _restore(p, failed);
    _messenger.showSnackBar(
      const SnackBar(content: Text("Couldn't update. Pull to refresh.")),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _messenger = ScaffoldMessenger.of(context);
  }

  @override
  void dispose() {
    _searchCtl.dispose();
    _searchFocus.dispose();
    if (_pending != null) {
      _commit(_pending!);
      // Its Undo could no longer do anything. The tree is locked during dispose,
      // and the messenger may be going away with us, so remove it after the frame.
      final m = _messenger;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (m.mounted) m.removeCurrentSnackBar();
      });
    }
    super.dispose();
  }

  Future<void> _openDetail(PantryItem tapped) async {
    _remember(); // a search that led somewhere is worth keeping
    if (_pending != null) await _reload(); // flush, then show server state
    if (!mounted) return;
    final item = _items.where((i) => i.id == tapped.id).firstOrNull ?? tapped;
    final action = await Navigator.push<DetailAction>(
      context,
      MaterialPageRoute(
        builder: (_) => ItemDetailScreen(item: item, repo: widget.repo),
      ),
    );
    // Detail may have written directly (move, add more, edit, remove).
    await _reload();
    if (action == null || !mounted) return;
    // Use the reloaded row: the action's qty is relative to what detail showed.
    final fresh = _items.where((i) => i.id == item.id).firstOrNull;
    if (fresh != null) _resolve(fresh, action.qty, waste: action.waste);
  }

  Future<void> _openHistory() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => HistoryScreen(repo: widget.repo)),
    );
    if (changed == true && mounted) await _reload();
  }

  Future<void> _openAdd() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AddItemScreen(repo: widget.repo)),
    );
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final empty = !_loading && !_error && _items.isEmpty;
    if (empty != _reportedEmpty) {
      _reportedEmpty = empty;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onEmptyChanged?.call(empty));
    }
    final q = _query.trim().toLowerCase();
    final shown = _f.apply(
      _items
          .where((i) => _filter == null || i.storage == _filter)
          .where((i) => q.isEmpty || i.name.toLowerCase().contains(q))
          .toList(),
    );
    final sel = _selected;
    final total = _items.fold<double>(
      0,
      (s, i) => s + i.quantity * i.unitPrice,
    );
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _reload,
          child: SlidableAutoCloseBehavior(
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverToBoxAdapter(
                  child: sel == null ? _header(total) : _selectHeader(sel),
                ),
                SliverToBoxAdapter(child: _search()),
                if (_searchFocus.hasFocus && _query.trim().isEmpty && _recent.isNotEmpty)
                  SliverToBoxAdapter(child: _recentCard()),
                SliverToBoxAdapter(child: _chips()),
                if (_tip && sel == null && shown.isNotEmpty)
                  SliverToBoxAdapter(child: _tipCard()),
                ..._body(shown, q),
                const SliverToBoxAdapter(child: SizedBox(height: 24)),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: sel == null ? null : _selectBar(sel),
    );
  }

  void _toggle(PantryItem i) => setState(() {
    final s = _selected!;
    s.contains(i.id) ? s.remove(i.id) : s.add(i.id);
  });

  Widget _selectHeader(Set<String> sel) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 8, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${sel.length} selected', style: AppText.titleL),
              Text(
                'Tap items to add or remove them',
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        TextButton(
          onPressed: () => setState(() => _selected = null),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );

  Widget _selectBar(Set<String> sel) {
    final picked = _items.where((i) => sel.contains(i.id)).toList();
    final n = picked.length;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        decoration: const BoxDecoration(
          color: AppColors.card,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Row(
          children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.accentSoft,
                  foregroundColor: AppColors.accent,
                ),
                onPressed: n == 0
                    ? null
                    : () {
                        setState(() => _selected = null);
                        _resolveMany([
                          for (final i in picked) (i, i.quantity),
                        ], waste: false);
                      },
                child: Text('Used ($n)'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton(
                onPressed: n == 0 ? null : () => _wasteMany(picked),
                child: Text('Threw away ($n)'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Several items into the bin at once: whole quantities, confirmed first (FR9).
  Future<void> _wasteMany(List<PantryItem> picked) async {
    final money = picked.fold<double>(
      0,
      (s, i) => s + i.quantity * i.unitPrice,
    );
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('Log ${formatRm(money)} as waste?'),
        content: Text(
          'All of ${picked.length == 1 ? 'this item' : 'these ${picked.length} items'} will count as '
          'thrown away. To log part of something, swipe that item instead.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Log as waste'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _selected = null);
    _resolveMany([for (final i in picked) (i, i.quantity)], waste: true);
  }

  Widget _tipCard() => Container(
    margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
    padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
    decoration: BoxDecoration(
      color: AppColors.dark,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            'Swipe left on any item to mark it used or thrown away. Hold one to select several.',
            style: AppText.bodyM.copyWith(color: AppColors.onBrand),
          ),
        ),
        TextButton(
          style: TextButton.styleFrom(foregroundColor: AppColors.onBrand),
          onPressed: _closeTip,
          child: const Text('Got it'),
        ),
      ],
    ),
  );

  Widget _recentCard() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('RECENT', style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
            ),
            TextButton(
              onPressed: () {
                _recentStore.clear().catchError((_) {});
                setState(() => _recent = []);
              },
              child: const Text('Clear'),
            ),
          ],
        ),
        AppCard(
          child: Column(
            children: [
              for (final (n, q) in _recent.indexed)
                InkWell(
                  onTap: () => _searchFor(q),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 48),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      border: n == 0 ? null : const Border(top: BorderSide(color: AppColors.border)),
                    ),
                    child: Row(
                      children: [
                        const AppIcon('clock', size: 16, color: AppColors.textSecondary),
                        const SizedBox(width: 10),
                        Expanded(child: Text(q, style: AppText.bodyL)),
                        const AppIcon('next', size: 16, color: AppColors.textSecondary),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  Future<void> _openFilter() async {
    final f = await showFilterSheet(context, current: _f, items: _items);
    if (f != null && mounted) setState(() => _f = f);
  }

  Widget _header(double total) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Pantry', style: AppText.titleL),
              Row(
                // bodyS and labelS have different line heights; align by the text itself so
                // "History ›" sits on the same baseline as "in stock" instead of being centered.
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Flexible(
                    // The two numbers are what people look for: dark, bold and a size up.
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '${_items.length}', style: AppText.labelL),
                        TextSpan(text: ' ${_items.length == 1 ? 'item' : 'items'} · '),
                        TextSpan(text: formatRm(total), style: AppText.labelL),
                        const TextSpan(text: ' in stock · '),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                  // Where you'd look after tapping Used by mistake; no second button beside +.
                  Semantics(
                    button: true,
                    label: 'History',
                    excludeSemantics: true,
                    child: InkWell(
                      onTap: _openHistory,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Text('History ›', style: AppText.labelS.copyWith(color: AppColors.accentDark)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_items.isNotEmpty)
          TextButton(
            onPressed: () => setState(() => _selected = {}),
            child: const Text('Select'),
          ),
        const SizedBox(width: 4),
        AddButton(label: 'Add item', onPressed: _openAdd),
      ],
    ),
  );

  Widget _search() => Padding(
    padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
    child: TextField(
      controller: _searchCtl,
      focusNode: _searchFocus,
      onChanged: (v) => setState(() => _query = v),
      onSubmitted: (_) => _remember(),
      textInputAction: TextInputAction.search,
      style: AppText.bodyM,
      decoration: InputDecoration(
        hintText: 'Search milk, eggs, rice…',
        hintStyle: AppText.bodyM.copyWith(color: AppColors.textSecondary),
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 14, right: 8),
          child: AppIcon('search', size: 18, color: AppColors.textSecondary),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 40,
          minHeight: 44,
        ),
        suffixIcon: IconButton(
          tooltip: 'Filter and sort',
          onPressed: _openFilter,
          icon: Badge(
            isLabelVisible: !_f.isDefault, // a dot says some filter is on
            backgroundColor: AppColors.accent,
            smallSize: 8,
            child: const AppIcon('filter', size: 18),
          ),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
      ),
    ),
  );

  Widget _chips() {
    Widget chip(String label, Storage? st) => Padding(
      padding: const EdgeInsets.only(right: 6),
      child: SelectChip(
        label: label,
        selected: _filter == st,
        onTap: () => setState(() => _filter = st),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 0, 14, 4),
      child: Row(
        children: [
          chip('All · ${_items.length}', null),
          for (final st in Storage.values)
            chip(
              '${st.label} · ${_items.where((i) => i.storage == st).length}',
              st,
            ),
        ],
      ),
    );
  }

  List<Widget> _body(List<PantryItem> shown, String q) {
    if (_loading) {
      return [
        const SliverFillRemaining(
          hasScrollBody: false,
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    if (_error) {
      return [_message("Couldn't load your pantry. Pull to refresh.", false)];
    }
    // Nothing anywhere yet: welcome the user and point them at Scan, whatever filter is on.
    if (_items.isEmpty) return [_welcome()];
    if (shown.isEmpty && !_f.isDefault) {
      return [_message('Nothing matches these filters', false)];
    }
    if (shown.isEmpty && q.isNotEmpty) {
      return [
        _message('Nothing called "${_query.trim()}" in your pantry', false),
      ];
    }
    if (shown.isEmpty) {
      return [
        _message(
          'Nothing in the ${_filter?.label.toLowerCase() ?? 'pantry'} yet',
          true,
        ),
      ];
    }
    // Expiry order keeps the Use first / This week / Later groups; other orders are one list.
    final groups = _f.sort == PantrySort.expiry
        ? [
            for (final g in PantryGroup.values)
              (g.title, shown.where((i) => groupFor(i.daysLeft) == g)),
          ]
        : [(_f.sort.label, shown)];
    return [
      for (final (title, list) in groups) ...[
        if (list.isNotEmpty) ...[
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 4),
              child: Text(title, style: AppText.titleM),
            ),
          ),
          SliverList.list(
            children: [
              for (final i in list)
                if (_selected != null)
                  PantryRow(
                    item: i,
                    selected: _selected!.contains(i.id),
                    onTap: () => _toggle(i),
                  )
                else
                  Slidable(
                    key: ValueKey(i.id),
                    endActionPane: ActionPane(
                      motion: const ScrollMotion(),
                      extentRatio:
                          0.35, // two 48px circles with room on a 375px phone
                      children: [
                        _action(
                          'Used it',
                          'check',
                          AppColors.fresh,
                          () => _resolve(i, i.quantity, waste: false),
                        ),
                        _action(
                          'Threw it away',
                          'trash',
                          AppColors.urgent,
                          () => _swipeDiscard(i),
                        ),
                      ],
                    ),
                    child: PantryRow(
                      item: i,
                      onTap: () => _openDetail(i),
                      onLongPress: () => setState(() => _selected = {i.id}),
                    ),
                  ),
            ],
          ),
        ],
      ],
    ];
  }

  Widget _welcome() => SliverFillRemaining(
    hasScrollBody: false,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        children: [
          const Spacer(flex: 2),
          // Still art: the arrow below is this screen's one moving part.
          SizedBox(
            width: 132,
            height: 118,
            child: MediaQuery(
              data: MediaQuery.of(context).copyWith(disableAnimations: true),
              child: const ExcludeSemantics(child: ReceiptArt()),
            ),
          ),
          const SizedBox(height: 12),
          Text('Your pantry is empty', style: AppText.titleM, textAlign: TextAlign.center),
          const SizedBox(height: 6),
          Text(
            "Snap a grocery receipt with Scan below and we'll add everything for you, "
            'expiry dates included.',
            textAlign: TextAlign.center,
            style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 4),
          TextButton(onPressed: _openAdd, child: const Text('or add an item by hand')),
          const Spacer(),
          // Points down at the round Scan button in the middle of the bottom bar.
          const LoopArrow(),
          const SizedBox(height: 18),
        ],
      ),
    ),
  );

  Widget _message(String text, bool withAdd) => SliverFillRemaining(
    hasScrollBody: false,
    child: Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              text,
              textAlign: TextAlign.center,
              style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
            ),
            if (withAdd) ...[
              const SizedBox(height: 16),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size(160, 52)),
                onPressed: _openAdd,
                child: const Text('Add item'),
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

Widget _action(
  String label,
  String icon,
  Color color,
  VoidCallback onPressed,
) => CustomSlidableAction(
  backgroundColor: AppColors.bg,
  padding: EdgeInsets.zero,
  onPressed: (_) => onPressed(),
  child: Semantics(
    label: label,
    button: true,
    excludeSemantics: true,
    child: Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Center(child: AppIcon(icon, size: 22, color: AppColors.onBrand)),
    ),
  ),
);

class _Pending {
  _Pending(this.changes, this.waste);
  // Each item as it was before the action (for Undo), the amount, and its place in the list.
  final List<(PantryItem, double, int)> changes;
  final bool waste;
  bool committed =
      false; // set by commit or Undo; guarantees one RPC per item at most
}
