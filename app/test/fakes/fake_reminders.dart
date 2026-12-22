import 'dart:async';

import 'package:simpan/features/notifications/data/reminders.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';

class FakeReminders implements Reminders {
  final controller = StreamController<ReminderTap>.broadcast();
  List<PantryItem>? scheduled;

  @override
  Stream<ReminderTap> get taps => controller.stream;
  @override
  Future<void> start() async {}
  @override
  Future<void> schedule(List<PantryItem> items) async => scheduled = items;
  int tests = 0;
  @override
  Future<bool> sendTest(List<PantryItem> items) async {
    tests++;
    return true;
  }
}
