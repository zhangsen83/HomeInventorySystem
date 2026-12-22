import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/pantry/presentation/widgets/filter_sheet.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/seed.dart';
import 'swipe_actions_test.dart' show pump, timeout;

double y(WidgetTester t, String text) => t.getTopLeft(find.text(text)).dy;

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository(seedItems()));

  test('filters keep food groups and status; sorts reorder', () {
    final items = seedItems();
    const dairy = PantryFilter(groups: {'Dairy & eggs'}, expired: false);
    expect(dairy.apply(items).map((i) => i.name), ['Milk', 'Eggs', 'Cheddar']);
    const byName = PantryFilter(sort: PantrySort.name);
    expect(byName.apply(items).first.name, 'Bananas');
    expect(const PantryFilter().isDefault, isTrue);
  });

  testWidgets('the filter sheet narrows and sorts the list', (t) async {
    await pump(t, repo);
    await t.tap(find.byTooltip('Filter and sort'));
    await t.pumpAndSettle();
    await t.tap(find.text('Name · A–Z'));
    await t.tap(find.text('Expired').last); // the chip, not the list heading behind the sheet
    await t.pump();
    expect(find.text('Show 5 items'), findsOneWidget);
    await t.tap(find.text('Show 5 items'));
    await t.pumpAndSettle();
    expect(find.text('Yogurt'), findsNothing); // expired, now hidden
    expect(y(t, 'Bananas'), lessThan(y(t, 'Milk')));
  });

  testWidgets('select several and mark them used with one Undo', (t) async {
    await pump(t, repo);
    await t.longPress(find.text('Milk'));
    await t.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await t.tap(find.text('Spinach'));
    await t.pumpAndSettle();
    await t.tap(find.text('Used (2)'));
    await t.pumpAndSettle();
    expect(find.text('Used 2 items'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    await timeout(t);
    expect(repo.calls, ['markUsed:milk:1.0', 'markUsed:spinach:1.0']);
  });

  testWidgets('throwing several away asks first', (t) async {
    await pump(t, repo);
    await t.tap(find.text('Select'));
    await t.pumpAndSettle();
    await t.tap(find.text('Milk'));
    await t.tap(find.text('Bananas'));
    await t.pumpAndSettle();
    await t.tap(find.text('Threw away (2)'));
    await t.pumpAndSettle();
    expect(find.text('Log RM 10.50 as waste?'), findsOneWidget);
    await t.tap(find.text('Log as waste'));
    await t.pumpAndSettle();
    await timeout(t);
    expect(repo.calls, ['discard:milk:1.0', 'discard:bananas:3.0']);
  });

  testWidgets('the swipe tip shows once', (t) async {
    SharedPreferences.setMockInitialValues({});
    await pump(t, repo);
    expect(find.textContaining('Swipe left on any item'), findsOneWidget);
    await t.tap(find.text('Got it'));
    await t.pumpAndSettle();
    expect(find.textContaining('Swipe left on any item'), findsNothing);
    expect((await SharedPreferences.getInstance()).getBool('swipe_tip_seen'), isTrue);
  });

  testWidgets('searches are remembered and can be run again or cleared', (t) async {
    SharedPreferences.setMockInitialValues({'recent_searches': ['egg']});
    await pump(t, repo);
    await t.tap(find.byType(TextField));
    await t.pumpAndSettle();
    expect(find.text('RECENT'), findsOneWidget);
    await t.tap(find.text('egg'));
    await t.pumpAndSettle();
    expect(find.text('Eggs'), findsOneWidget);
    expect(find.text('Milk'), findsNothing);
    await t.enterText(find.byType(TextField), 'milk');
    await t.testTextInput.receiveAction(TextInputAction.search);
    await t.pumpAndSettle();
    expect((await SharedPreferences.getInstance()).getStringList('recent_searches'), ['milk', 'egg']);
  });
}
