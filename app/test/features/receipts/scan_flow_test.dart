import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/receipts/data/receipt_repository.dart';
import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/presentation/scan_flow.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_receipt_repository.dart';

Future<void> pumpFlow(WidgetTester t, FakeReceiptRepository receipts) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final pantry = FakePantryRepository()..shelfLife = {'bakery': 6, 'dairy': 7, 'vegetables': 2};
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: Builder(
      builder: (c) => TextButton(
        onPressed: () => Navigator.push(c, MaterialPageRoute(
          builder: (_) => ScanFlow(
            receipts: receipts,
            pantry: pantry,
            pick: (_) async => Uint8List.fromList([1, 2, 3]),
          ),
        )),
        child: const Text('open'),
      ),
    ),
  ));
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
}

Finder step(String label) =>
    find.byWidgetPredicate((w) => w is Semantics && w.properties.label == label);

Future<void> shoot(WidgetTester t) async {
  await t.tap(find.bySemanticsLabel('Take photo'));
  await t.pumpAndSettle();
  // Every photo is checked first.
  expect(find.text('Check photo'), findsOneWidget);
  await t.tap(find.text('Use photo'));
  await t.pumpAndSettle();
}

void main() {
  test('a line total takes the discount off', () {
    final r = ScannedReceipt.fromJson(sampleScanJson());
    expect(r.lines[2].total, 13.5);
    expect(r.lines[3].include, isFalse); // hand wash is not food
    expect(r.date, DateTime(2026, 10, 18));
  });

  testWidgets('scan shows the review with a flagged line and leaves non-food out', (t) async {
    await pumpFlow(t, FakeReceiptRepository());
    await shoot(t);
    expect(find.text('Review items'), findsOneWidget);
    expect(find.text('Pasar Raya Segar'), findsOneWidget);
    expect(find.text('Looks right'), findsOneWidget);
    expect(find.text('Not added to your pantry'), findsOneWidget);
    // 4.20 + 4.90 + 13.50; the hand wash is left out
    expect(find.text('RM 22.60'), findsOneWidget);
    expect(find.text('Add 3 items to pantry'), findsOneWidget);
  });

  testWidgets('saving confirms only included lines and shows the summary', (t) async {
    final repo = FakeReceiptRepository();
    await pumpFlow(t, repo);
    await shoot(t);
    await t.tap(find.text('Add anyway'));
    await t.pump();
    expect(find.text('Add 4 items to pantry'), findsOneWidget);
    await t.tap(find.text('Add 4 items to pantry'));
    await t.pumpAndSettle();
    expect(repo.confirmed!.lines.where((l) => l.include).length, 4);
    expect(find.text('Nice haul!'), findsOneWidget);
    expect(find.text('RM 31.50'), findsOneWidget);
    // Bought 18 Oct 2026, so every estimated food date has passed; the hand wash has no shelf life.
    expect(find.text('3 items'), findsOneWidget);
  });

  testWidgets('editing a line updates its total', (t) async {
    await pumpFlow(t, FakeReceiptRepository());
    await shoot(t);
    await t.tap(find.text('Fix it'));
    await t.pumpAndSettle();
    await t.enterText(find.widgetWithText(TextField, '1'), '2');
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    expect(find.text('Looks right'), findsNothing);
    expect(find.text('RM 9.80'), findsOneWidget);
  });

  testWidgets('an unreadable photo offers a retake', (t) async {
    final repo = FakeReceiptRepository(
      error: ReceiptError('Could not read the receipt.', unreadable: true, step: ScanStep.text),
    );
    await pumpFlow(t, repo);
    await shoot(t);
    // The photo reached the server; reading its text is the step that failed.
    expect(find.text("Couldn't read it"), findsOneWidget);
    expect(find.text('Could not read the receipt.'), findsOneWidget);
    expect(step('Photo sent, done'), findsOneWidget);
    expect(step('Text read, failed'), findsOneWidget);
    expect(step('Items found, waiting'), findsOneWidget);
    await t.tap(find.text('Retake photo'));
    await t.pumpAndSettle();
    await shoot(t);
    expect(repo.scans, 2);
  });

  testWidgets('leaving the review asks first', (t) async {
    await pumpFlow(t, FakeReceiptRepository());
    await shoot(t);
    await t.tap(find.bySemanticsLabel('Back'));
    await t.pumpAndSettle();
    expect(find.text('Discard this scan?'), findsOneWidget);
    await t.tap(find.text('Discard'));
    await t.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('plan meals leaves the flow and asks for recipes', (t) async {
    var planned = false;
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.push(c, MaterialPageRoute(
            builder: (_) => ScanFlow(
              receipts: FakeReceiptRepository(),
              pantry: FakePantryRepository()..shelfLife = {'bakery': 6, 'dairy': 7, 'vegetables': 2},
              pick: (_) async => Uint8List(1),
              onPlanMeals: () => planned = true,
            ),
          )),
          child: const Text('open'),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await shoot(t);
    await t.tap(find.text('Add 3 items to pantry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Plan meals with the 3 expiring'));
    await t.pumpAndSettle();
    expect(planned, isTrue);
    expect(find.text('open'), findsOneWidget);
  });

  test('the server\'s step lines tick each step, then give the receipt', () async {
    final seen = <ScanStep>[];
    final r = await readScanSteps(
      Stream.fromIterable([
        '{"step":"received"}', '{"step":"text"}', '{"step":"items"}',
        jsonEncode({'done': sampleScanJson()}),
      ]),
      onStep: seen.add,
    );
    expect(seen, ScanStep.values);
    expect(r.lines, isNotEmpty);
  });

  test('a failed line names its step; a cut connection fails the step being waited on', () async {
    await expectLater(
      readScanSteps(Stream.fromIterable(['{"step":"received"}', '{"failed":"text","error":"Too blurry","unreadable":true}'])),
      throwsA(isA<ReceiptError>()
          .having((e) => e.step, 'step', ScanStep.text)
          .having((e) => e.unreadable, 'unreadable', true)
          .having((e) => e.message, 'message', 'Too blurry')),
    );
    await expectLater(
      readScanSteps(Stream.fromIterable(['{"step":"received"}', '{"step":"text"}'])),
      throwsA(isA<ReceiptError>().having((e) => e.step, 'step', ScanStep.items)),
    );
  });

  testWidgets('Try again resends the same photo after a server failure', (t) async {
    final repo = FakeReceiptRepository(error: ReceiptError('Server problem', step: ScanStep.items));
    await pumpFlow(t, repo);
    await shoot(t);
    expect(step('Items found, failed'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    repo.error = null;
    await t.tap(find.text('Try again'));
    await t.pumpAndSettle();
    expect(repo.scans, 2);
    expect(find.text('Check photo'), findsNothing); // no new photo needed
  });

  testWidgets('Cancel while reading asks first, and Stop goes back to the camera', (t) async {
    await pumpFlow(t, FakeReceiptRepository(delay: const Duration(seconds: 3)));
    await t.tap(find.bySemanticsLabel('Take photo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Use photo'));
    await t.pump(const Duration(milliseconds: 100));
    await t.tap(find.text('Cancel'));
    await t.pump();
    expect(find.text('Stop reading this receipt?'), findsOneWidget);
    await t.tap(find.text('Keep reading'));
    await t.pump();
    expect(find.text('Reading receipt'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pump();
    await t.tap(find.text('Stop'));
    await t.pumpAndSettle(const Duration(seconds: 4));
    expect(find.text('Scan receipt'), findsOneWidget); // back on the camera, the late answer ignored
  });

  testWidgets('a gallery photo is checked first too', (t) async {
    await pumpFlow(t, FakeReceiptRepository());
    await t.tap(find.text('Gallery'));
    await t.pumpAndSettle();
    expect(find.text('Check photo'), findsOneWidget);
    await t.tap(find.text('Retake'));
    await t.pumpAndSettle();
    expect(find.text('Scan receipt'), findsOneWidget);
  });
}
