import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/inbox.dart';

/// FR6: everything that wants the user's attention, newest concerns first.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, required this.load, required this.seen, required this.onOpen});
  final Future<List<InboxItem>> Function() load;
  final InboxSeen seen;
  final void Function(InboxItem) onOpen;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<InboxItem>? _items;
  Set<String> _seen = {};
  bool _error = false;

  @override
  void initState() {
    super.initState();
    (widget.load(), widget.seen.load()).wait.then((r) {
      if (!mounted) return;
      setState(() {
        _items = r.$1;
        _seen = r.$2;
      });
    }).catchError((_) {
      if (mounted) setState(() => _error = true);
    });
  }

  Future<void> _readAll() async {
    final keys = _items!.map((i) => i.key);
    setState(() => _seen = {..._seen, ...keys});
    await widget.seen.add(keys);
  }

  Future<void> _open(InboxItem i) async {
    setState(() => _seen = {..._seen, i.key});
    await widget.seen.add([i.key]);
    if (mounted) widget.onOpen(i);
  }

  static const _tones = {
    'urgent': (AppColors.urgent, AppColors.urgentBg),
    'fresh': (AppColors.fresh, AppColors.freshBg),
    'spending': (AppColors.spending, AppColors.spendingBg),
    'waste': (AppColors.waste, AppColors.accentSoft),
  };

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final unread = items?.any((i) => !_seen.contains(i.key)) ?? false;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(
              title: 'Notifications',
              trailing: unread ? TextButton(onPressed: _readAll, child: const Text('Mark all read')) : null,
            ),
            Expanded(
              child: _error
                  ? _empty("Couldn't load your notifications.")
                  : items == null
                  ? const Center(child: CircularProgressIndicator())
                  : items.isEmpty
                  ? _empty("You're all caught up. We'll tell you when food is about to expire.")
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                      children: [
                        for (final (label, today) in [('TODAY', true), ('THIS WEEK', false)])
                          if (items.any((i) => i.today == today)) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                              child: Text(label, style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
                            ),
                            AppCard(
                              child: Column(
                                children: [
                                  for (final (n, i) in items.where((i) => i.today == today).indexed) _row(i, n > 0),
                                ],
                              ),
                            ),
                          ],
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _empty(String text) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(text, textAlign: TextAlign.center, style: AppText.bodyL.copyWith(color: AppColors.textSecondary)),
    ),
  );

  Widget _row(InboxItem i, bool divider) {
    final (fg, bg) = _tones[i.tone]!;
    final unread = !_seen.contains(i.key);
    return Semantics(
      label: unread ? 'Unread' : null,
      child: InkWell(
        onTap: () => _open(i),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: unread ? AppColors.accentSoft.withValues(alpha: .5) : null,
            border: divider ? const Border(top: BorderSide(color: AppColors.border)) : null,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
                child: Center(child: AppIcon(i.icon, size: 18, color: fg)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(i.title, style: AppText.labelL),
                    const SizedBox(height: 2),
                    Text(i.body, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                  ],
                ),
              ),
              if (unread)
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsets.only(left: 8, top: 6),
                  decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
