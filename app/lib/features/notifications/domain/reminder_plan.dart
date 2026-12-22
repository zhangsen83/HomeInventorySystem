import '../../pantry/domain/freshness.dart';
import '../../pantry/domain/pantry_item.dart';
import '../../recipes/presentation/recipes_screen.dart' show shortName;

/// One reminder to show on [day] at the user's hour: what expires the next day (FR6).
class Reminder {
  Reminder({required this.day, required this.title, required this.body, this.itemId});
  final DateTime day; // date only
  final String title, body;
  final String? itemId; // set when it is about one item, so it can carry Used it / Threw it away
}

String _join(List<String> xs) =>
    xs.length < 2 ? xs.join() : '${xs.sublist(0, xs.length - 1).join(', ')} and ${xs.last}';

/// Reminders for the next [days] days: on each day, the food that expires the day after.
/// Pure, so the rule is tested without a phone.
List<Reminder> planReminders(List<PantryItem> items, DateTime today, {int days = 14}) {
  final t = DateTime(today.year, today.month, today.day);
  final out = <Reminder>[];
  for (var d = 0; d < days; d++) {
    final day = t.add(Duration(days: d));
    final due = items.where((i) => i.daysLeft == d + 1).toList();
    if (due.isEmpty) continue;
    if (due.length == 1) {
      final i = due.single;
      out.add(Reminder(
        day: day,
        title: '${shortName(i.name)} expires tomorrow',
        body: '${i.name} · ${formatRm(i.quantity * i.unitPrice)}. Use it today, or tell us if it went in the bin.',
        itemId: i.id,
      ));
    } else {
      final value = due.fold<double>(0, (s, i) => s + i.quantity * i.unitPrice);
      final names = due.take(3).map((i) => shortName(i.name).toLowerCase()).toList();
      out.add(Reminder(
        day: day,
        title: '${due.length} items expire tomorrow',
        body: '${_join(names)}${due.length > 3 ? ' and more' : ''} · ${formatRm(value)}. '
            'Open Simpan for recipe ideas.',
      ));
    }
  }
  return out;
}
