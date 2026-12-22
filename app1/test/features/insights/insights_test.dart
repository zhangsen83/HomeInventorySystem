import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/insights/domain/insights.dart';
import 'package:simpan/features/insights/presentation/insights_screen.dart';
import 'package:simpan/features/insights/presentation/waste_bill_screen.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_insights_repository.dart';

Future<void> pump(WidgetTester t, FakeInsightsRepository repo, {DateTime? today}) async {
  t.view.physicalSize = const Size(800, 2600);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: InsightsScreen(
      repo: repo,
      onScan: () {},
      onOpenRecipes: () {},
      today: today ?? DateTime(2026, 10, 20),
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  test('a month adds up the same in totals, weeks and groups', () async {
    final repo = sampleInsights(month: DateTime(2026, 10));
    final d = Insights.build(
      span: Span.month,
      anchor: DateTime(2026, 10),
      spend: await repo.spending(DateTime(2026, 10), DateTime(2026, 11)),
      waste: await repo.waste(DateTime(2026, 10), DateTime(2026, 11)),
      prevSpent: 458.70,
    );
    expect(d.spent, 486.20);
    expect(d.wasted, 23.40);
    expect(d.bars.map((b) => b.label), ['Week 1', 'Week 2', 'Week 3', 'Week 4', 'Week 5']);
    expect(d.bars.fold<double>(0, (s, b) => s + b.spent), closeTo(486.20, 0.001));
    expect(d.groups.first, (group: 'Produce', spent: 136.0));
    expect(d.groups[2], (group: 'Dairy & eggs', spent: 107.0));
    expect(d.groups.last.group, 'Everything else');
    final top = d.mostWasted.first;
    expect((top.name, top.category, top.times, top.lost), ('Baby spinach', 'vegetables', 2, 9.8));
    expect(top.line, '2 pcs · expired'); // the total amount, written like the waste bill
    expect((d.change! * 100).round(), 6);
  });

  test('budget pace projects the month from the days so far', () {
    expect(projectedMonthSpend(300, DateTime(2026, 10, 15)), closeTo(620, 0.01));
  });

  testWidgets('the month shows totals, budget, chart, groups and most wasted', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)));
    expect(find.text('October 2026'), findsOneWidget);
    expect(find.text('RM 486.20'), findsNWidgets(2)); // total and budget
    expect(find.text('+6% vs September'), findsOneWidget);
    expect(find.text('4.8% of spending'), findsOneWidget);
    expect(find.text('81% used'), findsOneWidget);
    expect(find.text('Spending by category'), findsOneWidget);
    expect(find.text('Baby spinach'), findsOneWidget);
    expect(find.text('2 pcs · expired'), findsOneWidget); // Most wasted reads like the waste bill
  });

  testWidgets('tapping a Most wasted row shows each time it was wasted', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)));
    await t.ensureVisible(find.text('Baby spinach'));
    expect(find.text('4 Oct'), findsNothing);
    final before = find.text('1 pcs · expired').evaluate().length;
    await t.tap(find.text('Baby spinach'));
    await t.pumpAndSettle();
    expect(find.text('4 Oct'), findsOneWidget);
    expect(find.text('11 Oct'), findsOneWidget);
    expect(find.text('1 pcs · expired').evaluate().length, before + 2); // one line per time
    expect(find.text('RM 4.20'), findsWidgets);
    expect(find.text('RM 5.60'), findsWidgets);
  });

  testWidgets('stepping back shows the earlier month and no budget', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)));
    await t.tap(find.byTooltip('Earlier'));
    await t.pumpAndSettle();
    expect(find.text('September 2026'), findsOneWidget);
    expect(find.text('RM 458.70'), findsWidgets);
    expect(find.text('81% used'), findsNothing);
  });

  testWidgets('stepping through months never moves the switch or the Later arrow', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)), today: DateTime(2026, 11, 20));
    Offset at(Finder f) => t.getTopLeft(f);
    final month = at(find.text('Month')), year = at(find.text('Year'));
    final later = at(find.byTooltip('Later'));
    for (var i = 0; i < 6; i++) {
      // November 2026 down to May 2026: the label goes from long to short and back.
      expect(at(find.text('Month')), month, reason: 'step $i');
      expect(at(find.text('Year')), year, reason: 'step $i');
      expect(at(find.byTooltip('Later')), later, reason: 'step $i');
      await t.tap(find.byTooltip('Earlier'));
      await t.pumpAndSettle();
    }
    await t.tap(find.text('Year'));
    await t.pumpAndSettle();
    expect(at(find.byTooltip('Later')), later);
    expect(at(find.text('Month')), month);
  });

  testWidgets('tapping the period jumps straight to a month, and to a year in Year view', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)));
    await t.tap(find.text('October 2026'));
    await t.pumpAndSettle();
    expect(find.text('Choose a month'), findsOneWidget);
    await t.tap(find.text('Nov')); // after "today" (20 Oct 2026): can't be picked
    await t.pumpAndSettle();
    expect(find.text('Choose a month'), findsOneWidget);
    await t.tap(find.byTooltip('Previous year'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mar'));
    await t.pumpAndSettle();
    expect(find.text('March 2025'), findsOneWidget);

    await t.tap(find.text('Year'));
    await t.pumpAndSettle();
    await t.tap(find.text('2026'));
    await t.pumpAndSettle();
    await t.tap(find.text('2024'));
    await t.pumpAndSettle();
    expect(find.text('2024'), findsOneWidget);
  });

  testWidgets('a budget can be set', (t) async {
    final repo = sampleInsights(month: DateTime(2026, 10))..budgetRm = null;
    await pump(t, repo);
    await t.tap(find.text('Set budget'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), '500');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.budgetRm, 500);
    expect(find.text('97% used'), findsOneWidget);
  });

  testWidgets('no data at all invites the first scan', (t) async {
    await pump(t, FakeInsightsRepository());
    expect(find.text('Not enough data yet'), findsOneWidget);
  });

  test('weeks run Monday to Sunday and read across months', () {
    expect(weekStart(DateTime(2026, 10, 18)), DateTime(2026, 10, 12));
    expect(weekRange(DateTime(2026, 10, 12)), '12–18 Oct 2026');
    expect(weekRange(DateTime(2026, 10, 26)), '26 Oct – 1 Nov 2026');
  });

  testWidgets('the waste bill lists the week and compares with last week', (t) async {
    await pump(t, sampleInsights(month: DateTime(2026, 10)));
    await t.tap(find.text("This week's waste bill"));
    await t.pumpAndSettle();
    expect(find.text('19–25 Oct 2026'), findsOneWidget);
    // This week: milk 4.10 (20th) + bananas 5.30 (25th); last week (12th-18th): bread 4.20
    expect(find.text('RM 9.40'), findsOneWidget);
    expect(find.text('RM 4.20'), findsWidgets);
    expect(find.text('124% more than last week. Use-first items are on Home.'), findsOneWidget);
  });

  testWidgets('tapping Total spent opens the receipts behind it', (t) async {
    var opened = 0;
    t.view.physicalSize = const Size(800, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: InsightsScreen(
        repo: sampleInsights(month: DateTime(2026, 10)),
        onScan: () {},
        onOpenRecipes: () {},
        onOpenReceipts: () => opened++,
        today: DateTime(2026, 10, 20),
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.text('Total spent'));
    expect(opened, 1);
  });
}
