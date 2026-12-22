import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/presentation/widgets/loop_arrow.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/pantry/presentation/pantry_screen.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/seed.dart';

Future<void> pump(WidgetTester t, FakePantryRepository repo) async {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
      MaterialApp(theme: buildTheme(), home: PantryScreen(repo: repo)));
  await t.pumpAndSettle();
}

// Chips scroll horizontally; the test font is wide enough to push some offscreen.
Future<void> tapChip(WidgetTester t, String label) async {
  await t.ensureVisible(find.text(label));
  await t.tap(find.text(label));
}

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository(seedItems()));

  testWidgets('shows storage counts and subtitle', (t) async {
    await pump(t, repo);
    for (final s in ['All · 6', 'Fridge · 5', 'Shelf · 1', 'Freezer · 0']) {
      expect(find.text(s), findsOneWidget);
    }
    // 7.5 + 3 + 3 + 2.5 + 12 + 4
    expect(find.text('6 items · RM 32.00 in stock · '), findsOneWidget);
  });

  testWidgets('groups in order', (t) async {
    await pump(t, repo);
    final ys = ['Expired', 'Use first', 'This week', 'Later']
        .map((s) => t.getTopLeft(find.text(s)).dy)
        .toList();
    expect(ys, [...ys]..sort());
    expect(ys.toSet().length, 4);
  });

  testWidgets('expired item shows in Expired group', (t) async {
    await pump(t, repo);
    final header = t.getTopLeft(find.text('Expired')).dy;
    final next = t.getTopLeft(find.text('Use first')).dy;
    final y = t.getTopLeft(find.text('Expired 2 days ago')).dy;
    expect(y, greaterThan(header));
    expect(y, lessThan(next));
  });

  testWidgets('filter', (t) async {
    await pump(t, repo);
    await tapChip(t, 'Shelf · 1');
    await t.pumpAndSettle();
    expect(find.text('Bananas'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    expect(find.text('All · 6'), findsOneWidget);
  });

  testWidgets('empty filter shows empty state', (t) async {
    await pump(t, repo);
    await tapChip(t, 'Freezer · 0');
    await t.pumpAndSettle();
    expect(find.text('Nothing in the freezer yet'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Add item'), findsOneWidget);
  });

  testWidgets('empty pantry', (t) async {
    await pump(t, FakePantryRepository());
    expect(find.text('Your pantry is empty'), findsOneWidget);
    expect(find.text('or add an item by hand'), findsOneWidget);
    expect(find.byType(LoopArrow), findsOneWidget); // points down at Scan
    expect(find.text('0 items · RM 0.00 in stock · '), findsOneWidget);
  });

  testWidgets('load error', (t) async {
    final r = _Failing();
    await pump(t, r);
    expect(find.text("Couldn't load your pantry. Pull to refresh."),
        findsOneWidget);
  });

  testWidgets('History › on the summary line opens History', (t) async {
    await pump(t, repo);
    await t.tap(find.text('History ›'));
    await t.pumpAndSettle();
    expect(find.text('What left your pantry'), findsOneWidget);
  });
}

class _Failing extends FakePantryRepository {
  @override
  Future<List<PantryItem>> activeItems() => throw Exception('x');
}
