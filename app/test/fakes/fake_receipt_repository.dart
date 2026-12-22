import 'dart:typed_data';

import 'package:simpan/features/receipts/domain/receipt.dart';
import 'package:simpan/features/receipts/data/receipt_repository.dart';

Map<String, dynamic> sampleScanJson() => {
  'store_name': 'Pasar Raya Segar',
  'purchase_date': '2026-10-18',
  'items': [
    {'name': 'Gardenia Bread 400g', 'quantity': 1, 'unit_price': 4.2, 'discount': 0,
     'line_total': 4.2, 'category': 'bakery', 'is_food': true, 'is_product': true, 'needs_review': false},
    {'name': 'Baby Spinach 200g', 'quantity': 1, 'unit_price': 4.9, 'discount': 0,
     'line_total': 9.8, 'category': 'vegetables', 'is_food': true, 'is_product': true, 'needs_review': true},
    {'name': 'Dutch Lady Milk 1L', 'quantity': 2, 'unit_price': 7.5, 'discount': 1.5,
     'line_total': 13.5, 'category': 'dairy', 'is_food': true, 'is_product': true, 'needs_review': false},
    {'name': 'Dettol Hand Wash', 'quantity': 1, 'unit_price': 8.9, 'discount': 0,
     'line_total': 8.9, 'category': 'other', 'is_food': false, 'is_product': true, 'needs_review': false},
  ],
};

class FakeReceiptRepository implements ReceiptRepository {
  FakeReceiptRepository({this.error, this.delay = Duration.zero, this.matches});
  ReceiptError? error; // settable, so a test can come back online
  final Duration delay;
  /// Builds the server's answer from the lines it was sent; null answers with nothing matched.
  final List<ExpiryChange> Function(List<ReceiptLine> lines)? matches;
  String? heard;
  ScannedReceipt? confirmed;
  int scans = 0;
  List<SavedReceipt> receipts = [];

  @override
  Future<List<SavedReceipt>> saved() async => receipts;

  @override
  Future<ScannedReceipt> scan(Uint8List jpeg, {void Function(ScanStep step)? onStep}) async {
    scans++;
    // Like the server: each stage before the failing one is reported done.
    for (final s in ScanStep.values) {
      if (error != null && !error!.offline && s == error!.step) break;
      if (error != null && error!.offline) break;
      await Future<void>.delayed(delay ~/ 3);
      onStep?.call(s);
    }
    if (error != null) throw error!;
    return ScannedReceipt.fromJson(sampleScanJson());
  }

  @override
  Future<List<ExpiryChange>> matchExpiry(String transcript, List<ReceiptLine> lines) async {
    heard = transcript;
    await Future<void>.delayed(delay);
    return matches?.call(lines) ?? [];
  }

  @override
  Future<String> confirm(ScannedReceipt receipt) async {
    confirmed = receipt;
    return 'receipt-1';
  }
}
