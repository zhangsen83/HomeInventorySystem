import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/home/presentation/home_screen.dart';
import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/data/receipt_queue.dart';
import 'package:simpan/features/receipts/presentation/scan_flow.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_receipt_repository.dart';
import '../../fakes/fake_summary_repository.dart';
import '../../fakes/seed.dart';

Future<void> pumpFlow(WidgetTester t, FakeReceiptRepository repo, ReceiptQueue queue, {String? queuedId}) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: ScanFlow(
      receipts: repo,
      pantry: FakePantryRepository(),
      pick: (_) async => Uint8List.fromList([7, 7, 7]),
      queue: queue,
      queuedId: queuedId,
    ),
  ));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('no signal keeps the photo and says so', (t) async {
    final queue = MemoryReceiptQueue();
    final repo = FakeReceiptRepository(error: ReceiptError('offline', offline: true));
    await pumpFlow(t, repo, queue);
    await t.tap(find.bySemanticsLabel('Take photo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Use photo'));
    await t.pumpAndSettle();
    expect(find.text('Receipt saved'), findsOneWidget);
    expect(find.text('Waiting for connection'), findsOneWidget);
    expect(await queue.ids(), hasLength(1));
  });

  testWidgets('a kept photo is read later and then deleted', (t) async {
    final queue = MemoryReceiptQueue();
    final id = await queue.add(Uint8List.fromList([7, 7, 7]));
    await pumpFlow(t, FakeReceiptRepository(), queue, queuedId: id);
    expect(find.text('Review items'), findsOneWidget);
    expect(await queue.ids(), isEmpty);
  });

  testWidgets('still offline: the kept photo stays, without a duplicate', (t) async {
    final queue = MemoryReceiptQueue();
    final id = await queue.add(Uint8List.fromList([7]));
    await pumpFlow(t, FakeReceiptRepository(error: ReceiptError('offline', offline: true)), queue, queuedId: id);
    expect(find.text('Waiting for connection'), findsOneWidget);
    expect(await queue.ids(), [id]);
  });

  testWidgets('Home shows waiting receipts and reads them on tap', (t) async {
    final queue = MemoryReceiptQueue();
    final id = await queue.add(Uint8List.fromList([7]));
    String? read;
    await t.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: HomeScreen(
        pantry: FakePantryRepository(seedItems()),
        summary: FakeSummaryRepository(),
        onOpenPantry: () {},
        onOpenInsights: () {},
        onScan: () {},
        onOpenProfile: () {},
        queue: queue,
        onReadQueued: (i) => read = i,
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('1 receipt waiting to be read'), findsOneWidget);
    await t.tap(find.text('1 receipt waiting to be read'));
    expect(read, id);
  });
}
