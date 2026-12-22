import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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

Future<void> swipe(WidgetTester t, String name, String action) async {
  await t.drag(find.text(name), const Offset(-300, 0));
  await t.pumpAndSettle();
  await t.tap(find.bySemanticsLabel(action));
}

// Entry animation must finish before the SnackBar's 5 s timer starts.
Future<void> timeout(WidgetTester t) async {
  await t.pumpAndSettle();
  await t.pump(const Duration(seconds: 6));
  await t.pumpAndSettle();
}

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository(seedItems()));

  testWidgets('used then timeout calls markUsed once', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Used it');
    await t.pump();
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Used Milk'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await timeout(t);
    expect(repo.calls, ['markUsed:milk:1.0']);
    expect(find.text('Used Milk'), findsNothing);
  });

  testWidgets('undo restores row and sends nothing', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Used it');
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(repo.calls, isEmpty);
  });

  testWidgets('discard asks how much', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    expect(find.text('How much went in the bin?'), findsOneWidget);
    expect(find.text('RM 7.50 will be added to your waste.'), findsOneWidget);
    await t.tap(find.text('½'));
    await t.pumpAndSettle();
    expect(find.text('RM 3.75 will be added to your waste.'), findsOneWidget);
    await t.tap(find.text('Log RM 3.75 as waste'));
    await t.pump();
    expect(find.text('Milk logged as waste · RM 3.75'), findsOneWidget);
    await timeout(t);
    expect(repo.calls, ['discard:milk:0.5']);
  });

  testWidgets('cancel in sheet changes nothing', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(find.textContaining('Fridge · 1 bottle'), findsOneWidget);
    await timeout(t);
    expect(repo.calls, isEmpty);
  });

  testWidgets('full discard removes row', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('Log RM 7.50 as waste'));
    await t.pump();
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Milk logged as waste · RM 7.50'), findsOneWidget);
    await timeout(t);
    expect(repo.calls, ['discard:milk:1.0']);
  });

  testWidgets('partial discard keeps the rest', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('½'));
    await t.pumpAndSettle();
    await t.tap(find.text('Log RM 3.75 as waste'));
    await t.pumpAndSettle();
    expect(find.text('Milk'), findsOneWidget);
    expect(find.textContaining('Fridge · 0.5 bottle'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.textContaining('Fridge · 1 bottle'), findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('second swipe commits the first', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Used it');
    await t.pumpAndSettle();
    await swipe(t, 'Spinach', 'Used it');
    expect(repo.calls, ['markUsed:milk:1.0']);
    await timeout(t);
    expect(repo.calls, ['markUsed:milk:1.0', 'markUsed:spinach:1.0']);
  });

  testWidgets('failed discard restores the row', (t) async {
    repo.failNext = true;
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('Log RM 7.50 as waste'));
    await timeout(t);
    expect(repo.calls, ['discard:milk:1.0']);
    expect(find.text('Milk'), findsOneWidget);
    expect(find.text("Couldn't update. Pull to refresh."), findsOneWidget);
  });

  testWidgets('pending action commits when screen is disposed', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Used it');
    await t.pump();
    await t.pumpWidget(const SizedBox());
    expect(repo.calls, ['markUsed:milk:1.0']);
  });

  testWidgets('remainder is rounded so used-it-all closes the item', (t) async {
    final milk = seedItems().first.copyWith(quantity: 1.1);
    repo = FakePantryRepository([milk]);
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('¾'));
    await t.pumpAndSettle();
    await t.tap(find.textContaining('as waste'));
    await timeout(t);
    expect(repo.calls, ['discard:milk:0.83']);
    await swipe(t, 'Milk', 'Used it');
    await timeout(t);
    expect(repo.calls, ['discard:milk:0.83', 'markUsed:milk:0.27']);
    expect(find.text("Couldn't update. Pull to refresh."), findsNothing);
    expect(find.text('Milk'), findsNothing);
  });

  testWidgets('pull to refresh commits pending action first', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Used it');
    await t.pumpAndSettle();
    t.state<RefreshIndicatorState>(find.byType(RefreshIndicator)).show();
    await t.pumpAndSettle();
    expect(repo.calls, ['markUsed:milk:1.0']);
    expect(find.text('Milk'), findsNothing);
    expect(find.text('Used Milk'), findsNothing);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(repo.calls, ['markUsed:milk:1.0']);
    expect(find.text('Milk'), findsNothing);
  });

  testWidgets('dispose hides the Undo SnackBar', (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Builder(
            builder: (c) => TextButton(
                onPressed: () => Navigator.push(
                    c,
                    MaterialPageRoute(
                        builder: (_) => PantryScreen(repo: repo))),
                child: const Text('open'))))));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await swipe(t, 'Milk', 'Used it');
    await t.pumpAndSettle();
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    expect(repo.calls, ['markUsed:milk:1.0']);
    expect(find.text('Undo'), findsNothing);
  });

  testWidgets('opening detail flushes a pending discard first', (t) async {
    await pump(t, repo);
    await swipe(t, 'Milk', 'Threw it away');
    await t.pumpAndSettle();
    await t.tap(find.text('½'));
    await t.pumpAndSettle();
    await t.tap(find.text('Log RM 3.75 as waste'));
    await t.pump();
    await t.pumpAndSettle();
    await t.tap(find.text('Milk'));
    await t.pumpAndSettle();
    expect(repo.calls, ['discard:milk:0.5']);
    await t.tap(find.text('Quantity'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More'));
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.calls, ['discard:milk:0.5', 'update:milk:quantity=1.5']);
  });
}
