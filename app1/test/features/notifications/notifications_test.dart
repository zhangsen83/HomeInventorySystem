import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/notifications/presentation/notification_bell.dart';
import 'package:simpan/features/profile/presentation/profile_avatar.dart';
import 'package:simpan/features/profile/presentation/profile_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/notifications/domain/inbox.dart';
import 'package:simpan/features/notifications/presentation/notifications_screen.dart';
import 'package:simpan/features/notifications/domain/reminder_plan.dart';
import 'package:simpan/features/notifications/data/reminders.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;
import 'package:simpan/features/receipts/data/receipt_queue.dart';
import 'package:simpan/app/app_shell.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_insights_repository.dart';
import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_profile_repository.dart';
import '../../fakes/fake_receipt_repository.dart';
import '../../fakes/fake_recipe_repository.dart';
import '../../fakes/fake_reminders.dart';
import '../../fakes/fake_summary_repository.dart';
import '../../fakes/seed.dart';

void main() {
  final today = DateTime(2026, 10, 20);

  test('reminders fall on the day before each expiry, within two weeks', () {
    final plan = planReminders(seedItems(), today);
    expect(plan.map((r) => r.day), [
      DateTime(2026, 10, 20), // milk tomorrow
      DateTime(2026, 10, 21), // spinach
      DateTime(2026, 10, 22), // bananas
      DateTime(2026, 10, 24), // eggs
    ]);
    expect(plan.first.title, 'Milk expires tomorrow');
    expect(plan.first.itemId, 'milk'); // one item: carries Used it / Threw it away
  });

  test('several items on one day become one reminder without buttons', () {
    final items = seedItems().where((i) => i.id != 'milk').toList()
      ..add(seedItems().firstWhere((i) => i.id == 'spinach'));
    final plan = planReminders(items, today);
    expect(plan.first.title, '2 items expire tomorrow');
    expect(plan.first.itemId, isNull);
  });

  test('the inbox lists expiry, a recipe nudge, the budget and last week', () {
    final inbox = buildInbox(
      items: seedItems(),
      today: today,
      spentThisMonth: 486.2,
      budget: 600,
      lastWeekWaste: 6.3,
    );
    printOnFailure(inbox.map((i) => i.title).join(' | '));
    expect(inbox.map((i) => i.title), [
      'Milk expires tomorrow',
      'Yogurt expired 2 days ago',
      'Recipe ideas for your milk and spinach',
      "You've used 81% of your budget",
      "Last week's waste bill",
    ]);
    expect(inbox.last.today, isFalse);
  });

  testWidgets('mark all read clears the dots and is remembered', (t) async {
    SharedPreferences.setMockInitialValues({});
    final seen = InboxSeen();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: NotificationsScreen(
        load: () async => buildInbox(items: seedItems(), today: today),
        seen: seen,
        onOpen: (_) {},
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('TODAY'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);
    await t.tap(find.text('Mark all read'));
    await t.pumpAndSettle();
    expect(find.text('Mark all read'), findsNothing);
    expect(await seen.load(), hasLength(3));
  });

  testWidgets('a reminder\'s Used it marks the item used after the Undo closes', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final pantry = FakePantryRepository(seedItems());
    final reminders = FakeReminders();
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: AppShell(
        repo: pantry,
        receipts: FakeReceiptRepository(),
        summary: FakeSummaryRepository(),
        recipes: FakeRecipeRepository(),
        insights: FakeInsightsRepository(),
        profile: FakeProfileRepository(),
        queue: MemoryReceiptQueue(),
        reminders: reminders,
        pick: (_) async => Uint8List(1),
      ),
    ));
    await t.pumpAndSettle();
    expect(reminders.scheduled, hasLength(6)); // reminders follow the pantry
    reminders.controller.add((itemId: 'milk', action: 'used'));
    await t.pumpAndSettle();
    expect(find.text('Milk marked as used'), findsOneWidget);
    expect(pantry.calls, isEmpty);
    await t.pump(const Duration(seconds: 6));
    await t.pumpAndSettle();
    expect(pantry.calls, ['markUsed:milk:1.0']);
  });

  testWidgets('Recipes and Insights have the bell and profile button too', (t) async {
    SharedPreferences.setMockInitialValues({});
    t.view.physicalSize = const Size(800, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: AppShell(
        repo: FakePantryRepository(seedItems()),
        receipts: FakeReceiptRepository(),
        summary: FakeSummaryRepository(),
        recipes: FakeRecipeRepository(),
        insights: FakeInsightsRepository(),
        profile: FakeProfileRepository(),
        queue: MemoryReceiptQueue(),
        reminders: FakeReminders(),
        pick: (_) async => Uint8List(1),
      ),
    ));
    await t.pumpAndSettle();
    // Home, Recipes and Insights each draw one (all tabs stay built).
    expect(find.byType(ProfileAvatar, skipOffstage: false), findsNWidgets(3));
    expect(find.byType(NotificationBell, skipOffstage: false), findsNWidgets(3));
    await t.tap(find.text('Recipes').last);
    await t.pumpAndSettle();
    await t.tap(find.byType(NotificationBell)); // only the Recipes one is on screen
    await t.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await t.pumpAndSettle();
    await t.tap(find.byType(ProfileAvatar)); // only the Recipes one is on screen
    await t.pumpAndSettle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('the bottom bar only reserves what the home indicator needs', (t) async {
    Future<double> height(double inset) async {
      await t.pumpWidget(MediaQuery(
        data: MediaQueryData(padding: EdgeInsets.only(bottom: inset), viewPadding: EdgeInsets.only(bottom: inset)),
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(bottomNavigationBar: BottomNav(current: AppTab.home, onSelect: (_) {})),
        ),
      ));
      return t.getSize(find.byType(BottomNav)).height;
    }

    expect(await height(0), 61); // 60 plus the top border: no home indicator, nothing reserved
    expect(await height(34), 81); // iPhone 17: 20pt of the 34pt inset, not all of it
  });

  test('the reminder time zone is in the bundled tz database', () {
    tzdata.initializeTimeZones();
    expect(tz.getLocation(reminderZone).currentTimeZone.offset, const Duration(hours: 8));
  });
}
