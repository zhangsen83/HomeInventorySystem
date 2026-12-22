import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/core/theme/theme.dart';
import 'package:simpan/features/pantry/domain/history.dart';
import 'package:simpan/features/pantry/presentation/history_screen.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/seed.dart';

// Seed items expire on 3 Jan 2026, so "now" sits the day before.
final _now = DateTime(2026, 1, 2, 10);

Future<void> pumpHistory(WidgetTester t, FakePantryRepository repo) async {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: HistoryScreen(repo: repo, now: () => _now),
  ));
  await t.pumpAndSettle();
}

HistoryEntry _entry(String id, {required DateTime at, DateTime? restored, DateTime? expiry}) => HistoryEntry(
  id: id, itemId: 'milk', name: 'Milk', category: 'dairy', unit: 'bottle', qty: 1,
  unitPrice: 7.5, action: HistoryAction.used, at: at, restoredAt: restored,
  expiry: expiry ?? DateTime(2026, 1, 3),
);

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository(seedItems())..now = () => _now);

  test('put back is allowed within 7 days for food that has not expired, once', () {
    expect(_entry('a', at: _now).blocked(_now), isNull);
    expect(_entry('b', at: _now.subtract(const Duration(days: 8))).blocked(_now), 'Over 7 days');
    expect(_entry('c', at: _now, expiry: DateTime(2026, 1, 1)).blocked(_now), 'Expired');
    expect(_entry('d', at: _now, restored: _now).blocked(_now), 'Put back');
    expect(_entry('e', at: _now, expiry: DateTime(2026, 1, 2)).blocked(_now), isNull); // expires today
  });

  testWidgets('used and thrown-away food is listed with its amount', (t) async {
    await repo.markUsed('milk', 1);
    await repo.discard('bananas', 2);
    await pumpHistory(t, repo);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('1 bottle · 10:00 am'), findsOneWidget);
    expect(find.text('Bananas'), findsOneWidget);
    expect(find.text('2 pc · RM 2.00'), findsOneWidget); // waste shows what it cost
    expect(find.text('Put back'), findsNWidgets(2));
  });

  testWidgets('the chips show only used or only thrown-away food', (t) async {
    await repo.markUsed('milk', 1);
    await repo.discard('bananas', 2);
    await pumpHistory(t, repo);
    await t.tap(find.text('Used').first);
    await t.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text('Bananas'), findsNothing);
    await t.tap(find.text('Thrown away').first);
    await t.pumpAndSettle();
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Bananas'), findsOneWidget);
  });

  testWidgets('putting back a used-up item returns it to the pantry, with an Undo', (t) async {
    await repo.markUsed('milk', 1);
    expect((await repo.activeItems()).any((i) => i.id == 'milk'), isFalse);
    await pumpHistory(t, repo);
    await t.tap(find.text('Put back'));
    await t.pumpAndSettle();
    expect(repo.calls, contains('putBack:e1'));
    expect((await repo.activeItems()).firstWhere((i) => i.id == 'milk').quantity, 1);
    expect(find.text('Milk is back in your pantry'), findsOneWidget);
    expect(find.text('Put back already'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Put back'), findsNothing);
  });

  testWidgets('a part use puts back just that amount', (t) async {
    await repo.markUsed('bananas', 1); // 3 -> 2
    await pumpHistory(t, repo);
    await t.tap(find.widgetWithText(OutlinedButton, 'Put back'));
    await t.pumpAndSettle();
    expect((await repo.activeItems()).firstWhere((i) => i.id == 'bananas').quantity, 3);
  });

  testWidgets('old or expired entries say why they cannot be put back', (t) async {
    repo.events.addAll([
      _entry('old', at: _now.subtract(const Duration(days: 9))),
      _entry('bad', at: _now.subtract(const Duration(hours: 1)), expiry: DateTime(2025, 12, 30)),
    ]);
    await pumpHistory(t, repo);
    expect(find.text("Can't put back · over 7 days"), findsOneWidget);
    expect(find.text("Can't put back · expired"), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Put back'), findsNothing);
  });

  testWidgets('an empty history says so', (t) async {
    await pumpHistory(t, repo);
    expect(find.text('Nothing has left your pantry yet.'), findsOneWidget);
  });
}
