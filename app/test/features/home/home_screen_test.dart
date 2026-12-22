import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/home/presentation/home_screen.dart';
import 'package:simpan/features/insights/domain/insights.dart';
import 'package:simpan/core/theme/theme.dart';

import 'package:simpan/features/recipes/presentation/recipes_screen.dart';

import '../../fakes/fake_insights_repository.dart';
import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_recipe_repository.dart';
import '../../fakes/fake_summary_repository.dart';
import '../../fakes/seed.dart';

Future<List<String>> pump(WidgetTester t, FakePantryRepository repo,
    {FakeSummaryRepository? summary, RecipeCache? cache, FakeInsightsRepository? insights}) async {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final taps = <String>[];
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: HomeScreen(
      pantry: repo,
      summary: summary ?? FakeSummaryRepository(),
      insights: insights,
      onOpenPantry: () => taps.add('pantry'),
      onOpenInsights: () => taps.add('insights'),
      onScan: () => taps.add('scan'),
      onOpenProfile: () => taps.add('profile'),
      recipeCache: cache,
      onOpenRecipes: () => taps.add('recipes'),
      onOpenWasteBill: () => taps.add('bill'),
    ),
  ));
  await t.pumpAndSettle();
  return taps;
}

void main() {
  testWidgets('greets, shows the month and what to use first', (t) async {
    final taps = await pump(t, FakePantryRepository(seedItems()));
    expect(find.text('Hi, Zhang Sen'), findsOneWidget);
    expect(find.text('RM 486.20 spent this month'), findsOneWidget); // no budget set
    expect(find.text('RM 23.40'), findsOneWidget);
    expect(find.text('6 items in pantry'), findsOneWidget);
    // Within 3 days: yogurt (expired) 4 + milk 7.50 + spinach 3 + bananas 3
    expect(find.text('Use these first · RM 17.50'), findsOneWidget);
    expect(find.text('Yogurt'), findsOneWidget);
    expect(find.text('Bananas'), findsNothing); // only the first three show
    expect(find.text('Cheddar'), findsNothing);
    await t.tap(find.text('See all').first);
    await t.tap(find.text('Lost to waste this month'));
    expect(taps, ['pantry', 'insights']);
  });

  testWidgets('an empty pantry points to the first scan', (t) async {
    final taps = await pump(t, FakePantryRepository(), summary: FakeSummaryRepository(name: null));
    expect(find.text('Hi there'), findsOneWidget);
    expect(find.text('Your pantry is empty'), findsOneWidget);
    expect(find.text('How Simpan works'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Scan a receipt'));
    expect(taps, ['scan']);
  });

  testWidgets('used it from detail is written after the Undo closes', (t) async {
    final repo = FakePantryRepository(seedItems());
    await pump(t, repo);
    await t.tap(find.text('Milk'));
    await t.pumpAndSettle();
    await t.tap(find.text('Used it'));
    await t.pumpAndSettle();
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(find.text('Used Milk'), findsOneWidget);
    expect(repo.calls, isEmpty);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(repo.calls, ['markUsed:milk:1.0']);
    expect(find.text('Milk'), findsNothing);
  });

  testWidgets('a recipe card nudges, then shows the last idea', (t) async {
    final taps = await pump(t, FakePantryRepository(seedItems()));
    expect(find.text('Cook with your Yogurt and Milk'), findsOneWidget); // names keep their case
    await t.tap(find.text('Cook with your Yogurt and Milk'));
    expect(taps, ['recipes']);
    final more = await pump(t, FakePantryRepository(seedItems()), cache: RecipeCache()..value = sampleRecipes());
    expect(find.text('Creamy Spinach Chicken Pasta'), findsOneWidget);
    expect(find.text('25 min'), findsOneWidget); // on the photo
    expect(find.text('Milk · tomorrow'), findsOneWidget); // the food it saves first
    expect(find.text('Spinach & Egg Fried Rice'), findsOneWidget);
    await t.tap(find.text('Cook it').first);
    await t.pumpAndSettle();
    expect(find.text('I cooked this · update pantry'), findsOneWidget); // the recipe itself, not the tab
    expect(more, isEmpty);
  });

  testWidgets('the waste bill opens from Home', (t) async {
    final taps = await pump(t, FakePantryRepository(seedItems()));
    await t.tap(find.text("This week's waste bill"));
    expect(taps, ['bill']);
  });

  testWidgets('money: budget bar, last month, the 4-week chart and a waste tip', (t) async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    WasteRow w(DateTime d, String n, String c, double a) =>
        (day: d, name: n, category: c, amount: a, reason: 'expired', qty: 1, unit: 'pcs');
    final taps = await pump(t, FakePantryRepository(seedItems()),
        insights: FakeInsightsRepository(
          budgetRm: 600,
          spend: [(day: today, category: 'dairy', amount: 50)],
          wasteRows: [
            w(today, 'Milk', 'dairy', 6),
            w(today, 'Yogurt', 'dairy', 4),
            w(DateTime(now.year, now.month - 1), 'Bread', 'bakery', 3), // within last month's same days
          ],
        ));
    expect(find.text('RM 486 of RM 600 budget spent'), findsOneWidget);
    expect(find.text('RM 20.40 more than last month'), findsOneWidget); // 23.40 against 3.00
    expect(find.text('Spending & waste'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text("Dairy was 100% of this month's waste. Try smaller packs."), findsOneWidget);
    await t.tap(find.text('Insights'));
    expect(taps, ['insights']);
  });
}
