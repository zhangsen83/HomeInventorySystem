import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/profile/presentation/help_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/notifications/data/reminders.dart';
import 'package:simpan/features/profile/presentation/profile_screen.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_profile_repository.dart';

Future<void> pump(WidgetTester t, Widget w) async {
  t.view.physicalSize = const Size(800, 2000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: buildTheme(), home: w));
  await t.pumpAndSettle();
}

void main() {
  test('initials come from the name, else the email', () {
    expect(initials('Zhang Sen', 'z@x.com'), 'ZS');
    expect(initials(null, 'aisha@x.com'), 'A');
  });

  testWidgets('shows the profile and saves allergen changes', (t) async {
    final repo = FakeProfileRepository();
    await pump(t, ProfileScreen(repo: repo));
    expect(find.text('Zhang Sen'), findsOneWidget);
    expect(find.text('zhang.sen@example.com'), findsOneWidget);
    expect(find.text('RM 600.00'), findsOneWidget);
    expect(find.text('Not kept'), findsOneWidget);
    await t.tap(find.text('Gluten'));
    await t.pump();
    expect(repo.calls.last, 'allergens:Peanuts,Gluten');
    await t.tap(find.text('+ Add'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField), 'Sesame');
    await t.tap(find.text('Save'));
    await t.pumpAndSettle();
    expect(repo.calls.last, 'allergens:Peanuts,Gluten,Sesame');
    expect(find.text('Sesame'), findsOneWidget);
  });

  testWidgets('deleting the account asks first', (t) async {
    final repo = FakeProfileRepository();
    await pump(t, ProfileScreen(repo: repo));
    await t.tap(find.text('Delete account'));
    await t.pumpAndSettle();
    expect(find.text('Delete your account?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(repo.calls, isEmpty);
    await t.tap(find.text('Delete account'));
    await t.pumpAndSettle();
    await t.tap(find.text('Delete everything'));
    await t.pumpAndSettle();
    expect(repo.calls, ['delete']);
  });

  testWidgets('help search narrows the questions and opens an answer', (t) async {
    await pump(t, const HelpScreen());
    await t.enterText(find.byType(TextField), 'budget');
    await t.pumpAndSettle();
    expect(find.text('How your budget is worked out'), findsOneWidget);
    expect(find.text('What counts as food waste'), findsNothing);
    await t.tap(find.text('How your budget is worked out'));
    await t.pumpAndSettle();
    expect(find.textContaining('after discounts'), findsOneWidget);
  });

  testWidgets('reminder settings and the test reminder', (t) async {
    SharedPreferences.setMockInitialValues({});
    var tests = 0;
    await pump(t, ProfileScreen(
      repo: FakeProfileRepository(),
      reminders: ReminderSettings(),
      onTestReminder: () async {
        tests++;
        return true;
      },
    ));
    expect(find.text('Expiry reminders'), findsOneWidget);
    expect(find.text('8:00 AM'), findsOneWidget);
    await t.tap(find.text('Send a test reminder'));
    await t.pumpAndSettle();
    expect(tests, 1);
    expect(find.text('Test reminder sent. Check your notifications.'), findsOneWidget);
  });

  testWidgets('Profile opens History and Receipts', (t) async {
    final opened = <String>[];
    await pump(t, ProfileScreen(
      repo: FakeProfileRepository(),
      onOpenHistory: () => opened.add('history'),
      onOpenReceipts: () => opened.add('receipts'),
    ));
    await t.ensureVisible(find.text('Receipts'));
    await t.tap(find.text('History'));
    await t.tap(find.text('Receipts'));
    expect(opened, ['history', 'receipts']);
  });
}
