import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/presentation/add_item_screen.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/pantry/presentation/pantry_screen.dart';
import 'package:simpan/core/theme/theme.dart';
import 'package:simpan/core/widgets/icons.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/seed.dart';

Future<void> pumpAdd(WidgetTester t, FakePantryRepository repo,
    {Future<DateTime?> Function(BuildContext)? pickDate}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: AddItemScreen(repo: repo, pickDate: pickDate)));
  await t.pumpAndSettle();
}

Future<void> save(WidgetTester t) async {
  await t.ensureVisible(find.text('Add to pantry'));
  await t.tap(find.text('Add to pantry'));
  await t.pumpAndSettle();
}

void main() {
  late FakePantryRepository repo;
  setUp(() => repo = FakePantryRepository()..shelfLife = {'dairy': 7, 'other': 14});

  testWidgets('missing name shows error', (t) async {
    await pumpAdd(t, repo);
    await save(t);
    expect(find.text('Give it a name so we can remind you before it expires.'),
        findsOneWidget);
    expect(repo.calls, isEmpty);
  });

  testWidgets('estimate sends no date', (t) async {
    await pumpAdd(t, repo);
    await t.enterText(find.byType(TextField).first, 'Kuih lapis');
    await save(t);
    expect(repo.lastAdd!['expiryDate'], isNull);
    expect(repo.lastAdd!['storage'], Storage.fridge);
    expect(repo.lastAdd!['quantity'], 1.0);
    expect(repo.lastAdd!['category'], 'other');
  });

  testWidgets('printed date is sent', (t) async {
    await pumpAdd(t, repo, pickDate: (_) async => DateTime(2026, 10, 24));
    await t.enterText(find.byType(TextField).first, 'Milk');
    await t.tap(find.text('Enter date'));
    await t.pumpAndSettle();
    expect(find.text('24 Oct 2026'), findsOneWidget);
    await save(t);
    expect(repo.lastAdd!['expiryDate'], DateTime(2026, 10, 24));
  });

  testWidgets('tapping the date card changes a wrong pick', (t) async {
    final dates = [DateTime(2026, 10, 24), DateTime(2026, 11, 3)];
    await pumpAdd(t, repo, pickDate: (_) async => dates.removeAt(0));
    await t.enterText(find.byType(TextField).first, 'Fresh milk');
    await t.tap(find.text('Enter date'));
    await t.pumpAndSettle();
    expect(find.text('24 Oct 2026'), findsOneWidget);

    await t.tap(find.text('24 Oct 2026')); // the card itself, not a button
    await t.pumpAndSettle();
    expect(find.text('3 Nov 2026'), findsOneWidget);
    await save(t);
    expect(repo.lastAdd!['expiryDate'], DateTime(2026, 11, 3));
  });

  testWidgets('the icon tile only shows the category; the field changes it', (t) async {
    await pumpAdd(t, repo);
    expect(find.bySemanticsLabel('Change category'), findsNothing);

    await t.tap(find.byType(FoodIcon).first); // the tile beside the name
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsNothing);

    await t.tap(find.text('Other')); // the Category field's current value
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
  });

  testWidgets('price and quantity refuse letters, signs and a third decimal', (t) async {
    await pumpAdd(t, repo);
    String price() => t.widget<TextField>(find.byType(TextField).at(2)).controller!.text;
    await t.enterText(find.byType(TextField).at(2), '12.5');
    await t.enterText(find.byType(TextField).at(2), '12.5e');
    expect(price(), '12.5');
    await t.enterText(find.byType(TextField).at(2), '-12.5');
    expect(price(), '12.5');
    await t.enterText(find.byType(TextField).at(2), '12.567');
    expect(price(), '12.5');
  });

  testWidgets('a bad price is explained under the price field, not at the bottom', (t) async {
    await pumpAdd(t, repo);
    await t.enterText(find.byType(TextField).first, 'Milk');
    await t.enterText(find.byType(TextField).at(2), '.');
    await save(t);
    final msg = find.text('Enter a price of 0 or more.');
    expect(msg, findsOneWidget);
    expect(t.getTopLeft(msg).dy, lessThan(t.getTopLeft(find.text('Expiry date')).dy));
    await t.enterText(find.byType(TextField).at(2), '3');
    await t.pump();
    expect(msg, findsNothing); // typing takes the message back
  });

  testWidgets('changing the unit does not move the quantity', (t) async {
    await pumpAdd(t, repo);
    final qty = find.byType(TextField).at(1);
    final before = t.getTopLeft(qty);
    Finder pill(String u) => find.ancestor(of: find.text(u), matching: find.byType(Container)).first;
    final unitBox = t.getRect(pill('pcs'));
    await t.tap(find.text('pcs'));
    await t.pumpAndSettle();
    await t.tap(find.text('bottle'));
    await t.pumpAndSettle();
    expect(t.getRect(pill('bottle')), unitBox); // the pill keeps its size, so its chevron stays put
    expect(t.getTopLeft(qty), before);
  });

  testWidgets('storage labels sit centred in the bar and the whole segment is tappable', (t) async {
    await pumpAdd(t, repo);
    final bar = find.descendant(of: find.byType(AnimatedAlign), matching: find.byType(DecoratedBox));
    for (final label in ['Fridge', 'Freezer', 'Shelf']) {
      expect(t.getCenter(find.text(label)).dy, closeTo(t.getCenter(bar).dy, 1), reason: label);
    }
    // Tap near the bottom edge of the Shelf segment, away from its text.
    final r = t.getRect(bar);
    await t.tapAt(Offset(t.getCenter(find.text('Shelf')).dx, r.bottom - 3));
    await t.pumpAndSettle();
    expect(t.getTopLeft(bar).dx, greaterThan(r.left + 100));
  });

  testWidgets('selecting a storage place slides the highlight', (t) async {
    await pumpAdd(t, repo);
    final bar = find.descendant(of: find.byType(AnimatedAlign), matching: find.byType(DecoratedBox));
    final start = t.getTopLeft(bar).dx;
    await t.tap(find.text('Shelf'));
    await t.pump(); // the animation starts on this frame
    await t.pump(const Duration(milliseconds: 80));
    final mid = t.getTopLeft(bar).dx;
    await t.pumpAndSettle();
    final end = t.getTopLeft(bar).dx;
    expect(end, greaterThan(start));
    expect(mid, inExclusiveRange(start, end)); // on its way, not jumped
  });

  Future<void> chooseUnit(WidgetTester t, String from, String to) async {
    await t.tap(find.text(from));
    await t.pumpAndSettle();
    await t.tap(find.text(to));
    await t.pumpAndSettle();
  }

  String qty(WidgetTester t) => t.widget<TextField>(find.byType(TextField).at(1)).controller!.text;

  testWidgets('counted units take whole numbers; minus stops at 1', (t) async {
    await pumpAdd(t, repo); // category "other" counts in pcs
    await t.enterText(find.byType(TextField).at(1), '2.5');
    expect(qty(t), '25'); // the dot is refused
    await t.enterText(find.byType(TextField).at(1), '1');
    await t.tap(find.byTooltip('Less'));
    await t.pump();
    expect(qty(t), '1'); // not 0.01
    await t.tap(find.byTooltip('More'));
    await t.pump();
    expect(qty(t), '2');
  });

  testWidgets('measured units take decimals and step in sensible amounts', (t) async {
    await pumpAdd(t, repo);
    await chooseUnit(t, 'pcs', 'kg');
    await t.enterText(find.byType(TextField).at(1), '0.25');
    expect(qty(t), '0.25');
    await t.enterText(find.byType(TextField).at(1), '1');
    await t.tap(find.byTooltip('More'));
    await t.pump();
    expect(qty(t), '1.5');
    await t.tap(find.byTooltip('Less'));
    await t.tap(find.byTooltip('Less'));
    await t.pump();
    expect(qty(t), '0.5');
    await chooseUnit(t, 'kg', 'g');
    await t.tap(find.byTooltip('More'));
    await t.pump();
    expect(qty(t), '50.5');
  });

  testWidgets('switching from kg to a counted unit rounds the fraction', (t) async {
    await pumpAdd(t, repo);
    await chooseUnit(t, 'pcs', 'kg');
    await t.enterText(find.byType(TextField).at(1), '0.3');
    await chooseUnit(t, 'kg', 'pack');
    expect(qty(t), '1'); // 0.3 pcs makes no sense; the smallest count is 1
    await chooseUnit(t, 'pack', 'ml');
    await t.enterText(find.byType(TextField).at(1), '2.6');
    await chooseUnit(t, 'ml', 'box');
    expect(qty(t), '3');
  });

  testWidgets('a known name picks category, storage and unit', (t) async {
    repo.shelfLife['frozen'] = 90;
    await pumpAdd(t, repo);
    await t.enterText(find.byType(TextField).first, 'Ais krim Wall\'s');
    await save(t);
    expect(repo.lastAdd!['category'], 'frozen');
    expect(repo.lastAdd!['storage'], Storage.freezer);
  });

  testWidgets('a category with no shelf life needs the printed date', (t) async {
    await pumpAdd(t, repo);
    await t.enterText(find.byType(TextField).first, 'Ais krim');
    await save(t);
    expect(find.text('Add the date printed on the pack.'), findsOneWidget);
    expect(repo.lastAdd, isNull);
  });

  testWidgets('estimate line names the category lifespan', (t) async {
    await pumpAdd(t, repo);
    await t.enterText(find.byType(TextField).first, 'Fresh milk');
    await t.pumpAndSettle();
    expect(find.text('Suggested'), findsOneWidget);
    expect(find.text('Usual for dairy items'), findsOneWidget);
    expect(find.text('7'), findsOneWidget); // the day-count tile
    expect(find.text('days'), findsOneWidget);
  });

  testWidgets('pantry + opens Add; saving shows the new item', (t) async {
    final r = FakePantryRepository(seedItems());
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
        MaterialApp(theme: buildTheme(), home: PantryScreen(repo: r)));
    await t.pumpAndSettle();
    await t.tap(find.bySemanticsLabel('Add item'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).first, 'Ais krim');
    await save(t);
    expect(find.byType(AddItemScreen), findsNothing);
    expect(find.text('Ais krim'), findsOneWidget);
  });
}
