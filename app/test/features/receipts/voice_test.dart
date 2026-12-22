import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/presentation/scan_flow.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_receipt_repository.dart';
import '../../fakes/fake_speech.dart';

ReceiptLine byName(List<ReceiptLine> ls, String n) => ls.firstWhere((l) => l.name.contains(n));

// Milk gets a future date, bread moves to the freezer, "bananas" match nothing.
List<ExpiryChange> answer(List<ReceiptLine> ls) => [
  ExpiryChange(heard: 'milk', lineId: byName(ls, 'Milk').id, date: DateTime(2099, 1, 9)),
  ExpiryChange(heard: 'bread', lineId: byName(ls, 'Bread').id, storage: 'freezer'),
  ExpiryChange(heard: 'bananas', date: DateTime(2099, 1, 4)),
];

Future<FakeReceiptRepository> pumpReview(WidgetTester t, FakeSpeech speech,
    {bool introSeen = false, List<ExpiryChange> Function(List<ReceiptLine>)? matches = answer}) async {
  SharedPreferences.setMockInitialValues({'voice_intro_seen': introSeen});
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final repo = FakeReceiptRepository(matches: matches);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: ScanFlow(
      receipts: repo,
      pantry: FakePantryRepository()..shelfLife = {'bakery': 6, 'dairy': 7, 'vegetables': 2},
      pick: (_) async => Uint8List(1),
      speech: speech,
    ),
  ));
  await t.tap(find.bySemanticsLabel('Take photo'));
  await t.pumpAndSettle();
  await t.tap(find.text('Use photo'));
  await t.pumpAndSettle();
  return repo;
}

Future<void> tapMic(WidgetTester t) async {
  await t.tap(find.bySemanticsLabel('Speak expiry dates'));
  await quiet(t);
}

/// Five seconds with no new words ends listening.
Future<void> quiet(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(seconds: 5));
  await t.pump(const Duration(seconds: 1));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('first use explains the mic, then listens and lists the changes', (t) async {
    final repo = await pumpReview(t, FakeSpeech('milk 9 January 2099, bread freezer, bananas four days'));
    expect(find.text('Tap the mic to say expiry dates'), findsOneWidget);
    await tapMic(t);
    expect(find.text('Say your expiry dates'), findsOneWidget);
    await t.tap(find.text('Allow microphone'));
    await quiet(t);
    expect(repo.heard, 'milk 9 January 2099, bread freezer, bananas four days');
    expect(find.text('Review changes'), findsOneWidget);
    expect(find.text('Dutch Lady Milk 1L'), findsWidgets);
    expect(find.text('Freezer · date still estimated'), findsOneWidget);
    expect(find.text('Not on this receipt'), findsOneWidget);
    expect(find.text('Apply 2'), findsOneWidget);
  });

  testWidgets('apply updates the lines and Undo puts them back', (t) async {
    await pumpReview(t, FakeSpeech('milk, bread freezer'), introSeen: true);
    await tapMic(t);
    await t.tap(find.text('Apply 2'));
    await t.pumpAndSettle();
    expect(find.textContaining('expires 9 Jan'), findsOneWidget);
    expect(find.textContaining('Bakery · Freezer'), findsOneWidget);
    expect(find.text('1 date set by voice · tap the mic to add more'), findsOneWidget);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(find.textContaining('expires 9 Jan'), findsNothing);
    expect(find.textContaining('Freezer'), findsNothing);
  });

  testWidgets('an item not on the receipt can be given to a line', (t) async {
    await pumpReview(t, FakeSpeech('bananas four days'), introSeen: true);
    await tapMic(t);
    await t.tap(find.text('Choose item'));
    await t.pumpAndSettle();
    await t.tap(find.text('Baby Spinach 200g').last);
    await t.pumpAndSettle();
    expect(find.text('Apply 3'), findsOneWidget);
  });

  testWidgets('nothing matched offers another go or hand entry', (t) async {
    final speech = FakeSpeech('umm the milk');
    await pumpReview(t, speech, introSeen: true, matches: null);
    await tapMic(t);
    expect(find.text('No dates heard'), findsOneWidget);
    expect(find.textContaining('umm the milk'), findsOneWidget);
    await t.tap(find.text('Try again'));
    await quiet(t);
    expect(speech.listens, greaterThan(2)); // first round took two sessions
  });

  testWidgets('speak again shows only the new words but keeps earlier changes', (t) async {
    final speech = FakeSpeech('milk, bread freezer');
    final repo = await pumpReview(t, speech, introSeen: true);
    await tapMic(t);
    speech.words = 'eggs three weeks';
    await t.tap(find.text('Speak again'));
    await quiet(t);
    expect(repo.heard, 'milk, bread freezer, eggs three weeks');
    expect(find.text('From “eggs three weeks”'), findsOneWidget);
    expect(find.textContaining('milk, bread'), findsNothing);
  });

  testWidgets('silence stops listening and says nothing was heard', (t) async {
    await pumpReview(t, FakeSpeech(''), introSeen: true);
    await tapMic(t);
    expect(find.textContaining("didn't hear anything"), findsOneWidget);
  });

  testWidgets('a second try with no date shows only the new words', (t) async {
    final speech = FakeSpeech('umm the milk');
    await pumpReview(t, speech, introSeen: true, matches: null);
    await tapMic(t);
    speech.words = 'lemon';
    await t.tap(find.text('Try again'));
    await quiet(t);
    expect(find.textContaining('We heard “lemon”'), findsOneWidget);
    expect(find.textContaining('umm'), findsNothing);
  });

  testWidgets('a short pause keeps listening; Stop ends it', (t) async {
    final speech = FakeSpeech('milk Friday');
    final repo = await pumpReview(t, speech, introSeen: true);
    await t.tap(find.bySemanticsLabel('Speak expiry dates'));
    await t.pump();
    await t.pump(const Duration(seconds: 2)); // the phone ended a session; still listening
    expect(find.text('Listening…'), findsOneWidget);
    expect(speech.listens, 2); // started listening again
    await t.tap(find.text('Stop'));
    await quiet(t);
    expect(repo.heard, 'milk Friday');
    expect(find.text('Review changes'), findsOneWidget);
  });

  testWidgets('a refused microphone says how to turn it on', (t) async {
    await pumpReview(t, FakeSpeech('x', allowed: false), introSeen: true);
    await tapMic(t);
    expect(find.textContaining('microphone is off'), findsOneWidget);
  });
}
