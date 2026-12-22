import 'package:shared_preferences/shared_preferences.dart';

import '../../pantry/domain/freshness.dart';
import '../../pantry/domain/pantry_item.dart';
import '../../recipes/presentation/recipes_screen.dart' show shortName;

enum InboxTarget { item, recipes, insights, wasteBill }

class InboxItem {
  InboxItem({
    required this.key,
    required this.icon,
    required this.tone,
    required this.title,
    required this.body,
    required this.today,
    required this.target,
    this.itemId,
  });
  final String key; // stable, so "read" survives reloads
  final String icon, tone; // tone: urgent | fresh | spending | waste
  final String title, body;
  final bool today; // Today, else This week
  final InboxTarget target;
  final String? itemId;
}

/// What needs the user's attention, worked out from live data rather than a log of sent pushes,
/// so it is never stale and needs no server: expiring food, a recipe nudge, the budget pace,
/// and last week's waste.
List<InboxItem> buildInbox({
  required List<PantryItem> items,
  required DateTime today,
  double? spentThisMonth,
  double? budget,
  double lastWeekWaste = 0,
}) {
  final out = <InboxItem>[];
  final month = '${today.year}-${today.month}';
  for (final i in items.where((i) => i.daysLeft <= 1 && i.daysLeft >= -3)) {
    final d = i.daysLeft;
    out.add(InboxItem(
      key: 'exp:${i.id}:$d',
      icon: 'alert',
      tone: 'urgent',
      title: d == 1
          ? '${shortName(i.name)} expires tomorrow'
          : d == 0
          ? '${shortName(i.name)} expires today'
          : '${shortName(i.name)} expired ${labelFor(d).toLowerCase().replaceFirst('expired ', '')}',
      body: '${i.name} · ${formatRm(i.quantity * i.unitPrice)}. Use it, or log it if it went in the bin.',
      today: true,
      target: InboxTarget.item,
      itemId: i.id,
    ));
  }
  final soon = items.where((i) => i.daysLeft >= 0 && i.daysLeft <= 2).toList();
  if (soon.length >= 2) {
    final names = soon.take(2).map((i) => shortName(i.name).toLowerCase()).join(' and ');
    out.add(InboxItem(
      key: 'recipes:${today.year}-${today.month}-${today.day}',
      icon: 'pot',
      tone: 'fresh',
      title: 'Recipe ideas for your $names',
      body: '${soon.length} items expire in the next 2 days. Cook them before they go off.',
      today: true,
      target: InboxTarget.recipes,
    ));
  }
  if (budget != null && budget > 0 && spentThisMonth != null) {
    final pct = (spentThisMonth / budget * 100).floor();
    if (pct >= 80) {
      final left = DateTime(today.year, today.month + 1, 0).day - today.day;
      out.add(InboxItem(
        key: 'budget:$month:${pct >= 100 ? 100 : 80}',
        icon: 'chart',
        tone: 'spending',
        title: pct >= 100 ? "You've gone over your budget" : "You've used $pct% of your budget",
        body: '${formatRm(spentThisMonth)} of ${formatRm(budget)} · $left days left this month',
        today: true,
        target: InboxTarget.insights,
      ));
    }
  }
  if (lastWeekWaste > 0) {
    final monday = today.subtract(Duration(days: today.weekday - 1));
    out.add(InboxItem(
      key: 'waste:${monday.year}-${monday.month}-${monday.day}',
      icon: 'receipt',
      tone: 'waste',
      title: "Last week's waste bill",
      body: '${formatRm(lastWeekWaste)} of food went in the bin. See what it was.',
      today: false,
      target: InboxTarget.wasteBill,
    ));
  }
  return out;
}

/// Which inbox items have been read, kept on this phone.
class InboxSeen {
  static const _key = 'inbox_seen';
  Future<Set<String>> load() async =>
      ((await SharedPreferences.getInstance()).getStringList(_key) ?? []).toSet();
  Future<void> add(Iterable<String> keys) async {
    final p = await SharedPreferences.getInstance();
    // Only the latest 200: old keys never come back once their day has passed.
    final all = {...?p.getStringList(_key), ...keys}.toList();
    await p.setStringList(_key, all.length > 200 ? all.sublist(all.length - 200) : all);
  }
}
