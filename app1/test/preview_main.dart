// Runs the app on in-memory data for visual checks, with no Supabase account:
//   flutter run -d web-server -t test/preview_main.dart

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:simpan/app/app.dart';
import 'package:simpan/features/notifications/data/reminders.dart';
import 'package:simpan/features/pantry/domain/history.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/data/receipt_queue.dart';
import 'package:simpan/app/app_shell.dart';

import 'fakes/fake_insights_repository.dart';
import 'fakes/fake_pantry_repository.dart';
import 'fakes/fake_profile_repository.dart';
import 'fakes/fake_receipt_repository.dart';
import 'fakes/fake_recipe_repository.dart';
import 'fakes/fake_speech.dart';
import 'fakes/fake_summary_repository.dart';

PantryItem _i(String id, String name, String cat, Storage s, double q, String unit,
        double price, int days, bool est) =>
    PantryItem(
      id: id, name: name, category: cat, unit: unit, storage: s, quantity: q,
      purchasedQty: q, unitPrice: price, daysLeft: days, estimated: est,
      receiptId: null, purchaseDate: DateTime(2026, 10, 18),
      expiryDate: DateTime(2026, 10, 20 + days),
    );

void main() {
  // ?empty in the URL starts with nothing, to see the new-user Pantry.
  final empty = Uri.base.queryParameters.containsKey('empty');
  final repo = FakePantryRepository(empty ? [] : [
    // ids match the sample recipes in fake_recipe_repository.dart
    _i('milk', 'Dutch Lady Milk 1L', 'dairy', Storage.fridge, 1, 'bottle', 7.5, 1, true),
    _i('spinach', 'Baby Spinach 200g', 'vegetables', Storage.fridge, 1, 'pack', 4.9, 2, true),
    _i('3', 'Chicken Breast 500g', 'poultry', Storage.fridge, 500, 'g', 0.0258, 2, false),
    _i('eggs', 'Eggs Grade A × 10', 'eggs', Storage.fridge, 10, 'pcs', 0.68, 5, true),
    _i('5', 'Cheddar Cheese Slices', 'dairy', Storage.fridge, 1, 'pack', 9.9, 18, false),
    _i('6', 'Gardenia Bread 400g', 'bakery', Storage.shelves, 1, 'loaf', 4.2, 4, true),
    _i('7', 'Jasmine Rice 5kg', 'dry_goods', Storage.shelves, 1, 'bag', 22.4, 300, true),
    _i('8', 'Frozen Peas', 'frozen', Storage.freezer, 1, 'pack', 6.5, 90, true),
  ])..shelfLife = {'bakery': 6, 'dairy': 7, 'eggs': 21, 'vegetables': 5, 'poultry': 2,
      'frozen': 90, 'dry_goods': 365, 'other': 14};
  // A little history and two receipts, so those screens have something to show.
  final now = DateTime.now();
  if (!empty) {
    repo.events.addAll([
      HistoryEntry(id: 'h1', itemId: 'milk', name: 'Dutch Lady Milk 1L', category: 'dairy', unit: 'bottle',
          qty: 1, unitPrice: 7.5, action: HistoryAction.used, at: now.subtract(const Duration(hours: 1)),
          expiry: now.add(const Duration(days: 1))),
      HistoryEntry(id: 'h2', itemId: 'spinach', name: 'Baby Spinach 200g', category: 'vegetables',
          unit: 'pack', qty: 0.5, unitPrice: 4.9, action: HistoryAction.thrown,
          at: now.subtract(const Duration(hours: 3)), expiry: now.add(const Duration(days: 2))),
      HistoryEntry(id: 'h3', itemId: null, name: 'Lettuce', category: 'vegetables', unit: 'pcs', qty: 1,
          unitPrice: 3.5, action: HistoryAction.expired, at: now.subtract(const Duration(days: 9))),
    ]);
  }
  final receipts = [
    SavedReceipt(id: 'r1', store: "Lotus's", date: now.subtract(const Duration(days: 2)), total: 21.05, lines: [
      (name: 'Chicken thigh', qty: 1, unit: 'pack', unitPrice: 12.90, discount: 0),
      (name: 'Fresh milk', qty: 1, unit: 'bottle', unitPrice: 6.95, discount: 0),
      (name: 'Gardenia bread', qty: 1, unit: 'loaf', unitPrice: 4.20, discount: 0.50),
    ]),
    SavedReceipt(id: 'r2', store: 'AEON', date: now.subtract(const Duration(days: 40)), total: 18.90, lines: [
      (name: 'Rice 5kg', qty: 1, unit: 'bag', unitPrice: 18.90, discount: 0),
    ]),
  ];
  runApp(SimpanApp(
    home: AppShell(
      repo: repo,
      summary: FakeSummaryRepository(),
      insights: sampleInsights(),
      profile: FakeProfileRepository(),
      queue: MemoryReceiptQueue(),
      reminders: kIsWeb ? NoReminders() : LocalReminders(),
      reminderSettings: kIsWeb ? null : ReminderSettings(),
      recipes: FakeRecipeRepository(delay: const Duration(seconds: 3)),
      receipts: FakeReceiptRepository(
        delay: const Duration(seconds: 3),
        matches: (lines) {
          final now = DateTime.now();
          final today = DateTime(now.year, now.month, now.day);
          ReceiptLine line(String n) => lines.firstWhere((l) => l.name.contains(n));
          return [
            ExpiryChange(heard: 'milk', lineId: line('Milk').id,
                date: today.add(Duration(days: (DateTime.friday - today.weekday) % 7))),
            ExpiryChange(heard: 'bread', lineId: line('Bread').id, storage: 'freezer'),
            ExpiryChange(heard: 'spinach', lineId: line('Spinach').id, date: today.subtract(const Duration(days: 3))),
            ExpiryChange(heard: 'bananas', date: today.add(const Duration(days: 4))),
          ];
        },
      )..receipts = receipts,
      pick: (_) async => Uint8List(1),
      speech: FakeSpeech('milk Friday, bread freezer, spinach 6 December, bananas four days'),
    ),
  ));
}
