import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/seed.dart';
import 'swipe_actions_test.dart' show pump, timeout;

Future<void> openMilk(WidgetTester t, FakePantryRepository repo) async {
  await pump(t, repo);
  await t.tap(find.text('Milk'));
  await t.pumpAndSettle();
}

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository(seedItems()));

  testWidgets('detail shows the item', (t) async {
    await openMilk(t, repo);
    expect(find.text('Tomorrow'), findsOneWidget);
    expect(find.text('Fridge'), findsOneWidget);
    expect(find.text('1 bottle'), findsOneWidget);
    expect(find.text('Remove from pantry (not counted as waste)'), findsOneWidget);
  });

  testWidgets('remove asks then deletes without waste', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Remove from pantry (not counted as waste)'));
    await t.pumpAndSettle();
    expect(find.text('Remove Milk?'), findsOneWidget);
    expect(
        find.text('This deletes it without counting it as waste. Use it when an '
            'item was added by mistake or scanned twice.'),
        findsOneWidget);
    await t.tap(find.text('Remove'));
    await t.pumpAndSettle();
    expect(repo.calls, ['remove:milk']);
    expect(find.text('Milk'), findsNothing); // back on the reloaded list
    expect(find.text('Spinach'), findsOneWidget);
  });

  testWidgets('cancel remove changes nothing', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Remove from pantry (not counted as waste)'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.text('Remove from pantry (not counted as waste)'), findsOneWidget);
  });

  testWidgets('move to freezer', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Stored in')); // the whole row opens the choice
    await t.pumpAndSettle();
    await t.tap(find.text('Freezer'));
    await t.pumpAndSettle();
    expect(repo.calls, contains('update:milk:storage=freezer'));
    expect(find.text('Freezer'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Back'));
    await t.pumpAndSettle();
    expect(find.textContaining('Freezer · 1 bottle'), findsOneWidget);
  });

  testWidgets('the quantity row opens a stepper that saves the new amount', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Quantity'));
    await t.pumpAndSettle();
    await t.tap(find.byTooltip('More'));
    await t.pump();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.calls, ['update:milk:quantity=2.0']);
    expect(find.text('2 bottle'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Back'));
    await t.pumpAndSettle();
    expect(find.textContaining('Fridge · 2 bottle'), findsOneWidget);
  });

  testWidgets('discard from detail logs half', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Threw it away'));
    await t.pumpAndSettle();
    await t.tap(find.text('½'));
    await t.pumpAndSettle();
    await t.tap(find.text('Log RM 3.75 as waste'));
    await t.pumpAndSettle();
    expect(find.text('Milk logged as waste · RM 3.75'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await timeout(t);
    expect(repo.calls, ['discard:milk:0.5']);
  });

  testWidgets('used it from detail goes through undo', (t) async {
    await openMilk(t, repo);
    await t.tap(find.text('Used it'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Used Milk'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(repo.calls, isEmpty);
    expect(find.text('Milk'), findsOneWidget);
  });

  testWidgets('edit saves a renamed item', (t) async {
    await openMilk(t, repo);
    await t.tap(find.bySemanticsLabel('Edit'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, 'Milk'), 'Oat milk');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.calls, ['update:milk:name=Oat milk']);
    expect(find.text('Oat milk'), findsOneWidget); // detail refreshed
    await t.tap(find.bySemanticsLabel('Back'));
    await t.pumpAndSettle();
    expect(find.text('Oat milk'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
  });

  testWidgets('edit keeps a counted unit (bottle) to whole numbers', (t) async {
    await openMilk(t, repo);
    await t.tap(find.bySemanticsLabel('Edit'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '1'), '1.5');
    expect(find.widgetWithText(TextField, '15'), findsOneWidget); // the dot was refused
  });

  testWidgets('edit rejects a quantity of 0', (t) async {
    await openMilk(t, repo);
    await t.tap(find.bySemanticsLabel('Edit'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '1'), '0');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Enter a quantity above 0.'), findsOneWidget); // under the quantity, as on Add
    expect(repo.calls, isEmpty);
  });

  testWidgets('edit uses the Add form: unit and category change, only changes are saved', (t) async {
    await openMilk(t, repo);
    await t.tap(find.bySemanticsLabel('Edit'));
    await t.pumpAndSettle();
    expect(find.text('Edit item'), findsOneWidget);
    expect(find.text('Have the printed date?'), findsNothing); // no estimate footer when editing
    expect(find.text('Not sure of the date?'), findsNothing);
    await t.tap(find.text('bottle'));
    await t.pumpAndSettle();
    await t.tap(find.text('carton'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.calls, ['update:milk:unit=carton']);
    expect(find.text('1 carton'), findsOneWidget); // detail refreshed
  });

  testWidgets('why estimated explains the date and offers the pack date', (t) async {
    repo.shelfLife = {'vegetables': 5};
    await pump(t, repo);
    await t.tap(find.text('Spinach'));
    await t.pumpAndSettle();
    await t.tap(find.text('Why?'));
    await t.pumpAndSettle();
    expect(find.text('Why is this date estimated?'), findsOneWidget);
    expect(find.text('Vegetables usually keeps'), findsOneWidget);
    expect(find.text('5 days'), findsOneWidget);
    expect(find.text('Use the date on the pack'), findsOneWidget);
  });

  testWidgets('an expired item explains and offers two more days', (t) async {
    await pump(t, repo);
    await t.tap(find.text('Yogurt'));
    await t.pumpAndSettle();
    expect(find.textContaining('This expired on'), findsOneWidget);
    expect(find.textContaining('Smell it first'), findsOneWidget);
    await t.tap(find.text("It's still good"));
    await t.pumpAndSettle();
    expect(repo.calls.single, startsWith('update:yogurt:expiryDate='));
  });
}
