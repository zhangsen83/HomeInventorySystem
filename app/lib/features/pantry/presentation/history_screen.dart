import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../data/pantry_repository.dart';
import '../domain/freshness.dart';
import '../domain/history.dart';

enum _Show { all, used, thrown }

/// Everything that left the pantry, newest first, grouped by day. Entries from the last 7 days
/// whose food hasn't expired can be put back. Pops `true` when anything was put back.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key, required this.repo, this.now});
  final PantryRepository repo;
  final DateTime Function()? now; // tests pin the clock

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  List<HistoryEntry>? _entries;
  bool _error = false, _changed = false;
  _Show _show = _Show.all;
  final _busy = <String>{};

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final e = await widget.repo.history();
      if (mounted) {
        setState(() {
          _entries = e;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _putBack(HistoryEntry e) async {
    setState(() => _busy.add(e.id));
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.repo.putBack(e.id);
      _changed = true;
      await _load();
      final message = '${e.name} is back in your pantry';
      // Undo takes it out again the same way; an expiry can't be redone from here.
      if (e.action == HistoryAction.expired || e.itemId == null) {
        messenger.showSnackBar(SnackBar(content: Text(message)));
      } else {
        showUndo(
          messenger,
          message: message,
          icon: 'check',
          onUndo: () async {
            try {
              e.action == HistoryAction.used
                  ? await widget.repo.markUsed(e.itemId!, e.qty)
                  : await widget.repo.discard(e.itemId!, e.qty);
            } catch (_) {}
            await _load();
          },
        );
      }
    } catch (_) {
      messenger.showSnackBar(
        const SnackBar(content: Text("Couldn't put it back. Try again.")),
      );
      await _load();
    } finally {
      if (mounted) setState(() => _busy.remove(e.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = [
      for (final e in _entries ?? const <HistoryEntry>[])
        if (_show == _Show.all ||
            (_show == _Show.used) == (e.action == HistoryAction.used))
          e,
    ];
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const ScreenHeader(title: 'History'),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                    children: [
                      Text(
                        'What left your pantry',
                        style: AppText.bodyS.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final (s, label) in [
                            (_Show.all, 'All'),
                            (_Show.used, 'Used'),
                            (_Show.thrown, 'Thrown away'),
                          ])
                            SelectChip(
                              label: label,
                              selected: _show == s,
                              onTap: () => setState(() => _show = s),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (_error)
                        _message(
                          "Couldn't load your history. Pull to try again.",
                        )
                      else if (_entries == null)
                        const Padding(
                          padding: EdgeInsets.only(top: 48),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (shown.isEmpty)
                        _message(switch (_show) {
                          _Show.all => 'Nothing has left your pantry yet.',
                          _Show.used => 'Nothing used yet.',
                          _Show.thrown => 'Nothing thrown away. Nice.',
                        })
                      else
                        for (final (day, list) in _byDay(shown)) ...[
                          Padding(
                            padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
                            child: Text(
                              day,
                              style: AppText.labelM.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                          AppCard(
                            child: Column(
                              children: [
                                for (final (n, e) in list.indexed)
                                  _row(e, first: n == 0),
                              ],
                            ),
                          ),
                        ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _message(String s) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Text(
      s,
      textAlign: TextAlign.center,
      style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
    ),
  );

  List<(String, List<HistoryEntry>)> _byDay(List<HistoryEntry> entries) {
    final today = DateUtils.dateOnly(_now);
    String label(DateTime d) {
      final day = DateUtils.dateOnly(d);
      if (day == today) return 'Today';
      if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
      final s = formatDate(day);
      return day.year == today.year
          ? s.substring(0, s.length - 5)
          : s; // "2 Dec", or "2 Dec 2025"
    }

    final out = <(String, List<HistoryEntry>)>[];
    for (final e in entries) {
      final l = label(e.at);
      if (out.isEmpty || out.last.$1 != l) out.add((l, []));
      out.last.$2.add(e);
    }
    return out;
  }

  static String _time(DateTime t) {
    final h = t.hour % 12 == 0 ? 12 : t.hour % 12;
    return '$h:${t.minute.toString().padLeft(2, '0')} ${t.hour < 12 ? 'am' : 'pm'}';
  }

  Widget _row(HistoryEntry e, {required bool first}) {
    final (label, fg, bg) = switch (e.action) {
      HistoryAction.used => ('Used', AppColors.fresh, AppColors.freshBg),
      HistoryAction.thrown => (
        'Thrown away',
        AppColors.urgent,
        AppColors.urgentBg,
      ),
      HistoryAction.expired => (
        'Expired',
        AppColors.urgent,
        AppColors.urgentBg,
      ),
    };
    final why = e.blocked(_now);
    final busy = _busy.contains(e.id);
    final detail =
        '${formatQty(e.qty, e.unit)} · ${e.wasted ? formatRm(e.lost) : _time(e.at)}';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
      decoration: BoxDecoration(
        border: first
            ? null
            : const Border(top: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.bg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Center(child: FoodIcon(e.category, name: e.name, size: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  e.name,
                  style: AppText.labelL,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                // Wrap, so on a narrow phone the amount moves down whole instead of breaking.
                Wrap(
                  spacing: 6,
                  runSpacing: 2,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        label,
                        style: AppText.labelS.copyWith(color: fg),
                      ),
                    ),
                    Text(
                      detail,
                      style: AppText.bodyS.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                // Why it can't come back, on its own line so the row keeps its width.
                if (why != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    why == 'Put back' ? 'Put back already' : "Can't put back · ${why[0].toLowerCase()}${why.substring(1)}",
                    style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ],
            ),
          ),
          if (why == null) ...[
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: busy ? null : () => _putBack(e),
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                textStyle: AppText.labelM,
              ),
              child: const Text('Put back'),
            ),
          ],
        ],
      ),
    );
  }
}
