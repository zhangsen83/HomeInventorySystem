import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/receipt.dart';

abstract class ReceiptRepository {
  /// Sends the photo to the API for OCR and parsing. Nothing is saved yet.
  /// [onStep] hears each stage as the server finishes it; a failure names the stage it hit.
  Future<ScannedReceipt> scan(Uint8List jpeg, {void Function(ScanStep step)? onStep});

  /// Saves the reviewed lines as one receipt plus pantry items; returns the receipt id.
  Future<String> confirm(ScannedReceipt receipt);

  /// Matches spoken words ("milk Friday, chicken freezer") to the receipt's lines.
  Future<List<ExpiryChange>> matchExpiry(String transcript, List<ReceiptLine> lines);

  /// Saved receipts, newest first.
  Future<List<SavedReceipt>> saved();
}

ScannedReceipt _lines(ScannedReceipt receipt) {
  if (receipt.lines.isEmpty) {
    throw ReceiptError('We found no items on this receipt.', unreadable: true, step: ScanStep.items);
  }
  return receipt;
}

ScanStep _stepOf(String s) => switch (s) { 'received' => ScanStep.sent, 'text' => ScanStep.text, _ => ScanStep.items };

/// Reads the server's line-per-step answer: {"step":…} as each stage finishes, then {"done":…}
/// or {"failed":…}. A stall or a cut connection fails the stage that was being waited on.
Future<ScannedReceipt> readScanSteps(Stream<String> lines, {void Function(ScanStep step)? onStep}) async {
  var waiting = ScanStep.sent;
  try {
    await for (final line in lines.timeout(const Duration(seconds: 45))) {
      if (line.trim().isEmpty) continue;
      final m = jsonDecode(line) as Map<String, dynamic>;
      if (m['step'] case final String s) {
        final step = _stepOf(s);
        onStep?.call(step);
        waiting = ScanStep.values[(step.index + 1).clamp(0, ScanStep.values.length - 1)];
      } else if (m['done'] case final Map<String, dynamic> r) {
        return ScannedReceipt.fromJson(r);
      } else if (m['failed'] case final String s) {
        throw ReceiptError(
          m['error'] as String? ?? 'Something went wrong reading the receipt.',
          unreadable: m['unreadable'] == true,
          step: _stepOf(s),
        );
      }
    }
  } on ReceiptError {
    rethrow;
  } catch (_) {
    // A stall, a cut connection or a garbled line.
  }
  throw ReceiptError('Simpan stopped answering. Try again.', step: waiting);
}

class ApiReceiptRepository implements ReceiptRepository {
  ApiReceiptRepository({String? baseUrl, SupabaseClient? db})
    : _base = baseUrl ?? const String.fromEnvironment('API_URL'),
      _db = db ?? Supabase.instance.client;

  final String _base;
  final SupabaseClient _db;

  @override
  Future<ScannedReceipt> scan(Uint8List jpeg, {void Function(ScanStep step)? onStep}) async {
    final token = _db.auth.currentSession?.accessToken;
    if (token == null) throw ReceiptError('Your session ended. Log in again.');
    final req = http.MultipartRequest('POST', Uri.parse('$_base/receipts/scan'))
      ..headers['Authorization'] = 'Bearer $token'
      // One line per finished stage, so the screen shows real progress.
      ..headers['Accept'] = 'application/x-ndjson'
      ..files.add(http.MultipartFile.fromBytes(
        'image', jpeg, filename: 'receipt.jpg',
        contentType: http.MediaType('image', 'jpeg'),
      ));
    final http.StreamedResponse res;
    try {
      res = await req.send().timeout(const Duration(seconds: 45));
    } catch (_) {
      throw ReceiptError("Couldn't reach Simpan. Check your connection and try again.", offline: true);
    }
    final lines = res.stream.transform(utf8.decoder).transform(const LineSplitter());
    // Errors before reading starts (signed out, too many scans, an older server) come as one JSON body.
    if (res.statusCode != 200 || !(res.headers['content-type'] ?? '').contains('ndjson')) {
      final text = await lines.join('\n');
      final body = jsonDecode(text.isEmpty ? '{}' : text) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        throw ReceiptError(
          body['error'] as String? ?? 'Something went wrong reading the receipt.',
          unreadable: res.statusCode == 422,
        );
      }
      return _lines(ScannedReceipt.fromJson(body));
    }
    return _lines(await readScanSteps(lines, onStep: onStep));
  }


  @override
  Future<List<ExpiryChange>> matchExpiry(String transcript, List<ReceiptLine> lines) async {
    final token = _db.auth.currentSession?.accessToken;
    if (token == null) throw ReceiptError('Your session ended. Log in again.');
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$_base/receipts/expiry-match'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'transcript': transcript,
              'items': [for (final l in lines) {'id': l.id, 'name': l.name}],
            }),
          )
          .timeout(const Duration(seconds: 20));
    } catch (_) {
      throw ReceiptError("Couldn't reach Simpan. Check your connection and try again.");
    }
    final body = jsonDecode(res.body.isEmpty ? '{}' : res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw ReceiptError(body['error'] as String? ?? "Couldn't match the dates right now.");
    }
    return [for (final c in body['changes'] as List) ExpiryChange.fromJson(c as Map<String, dynamic>)];
  }

  @override
  Future<List<SavedReceipt>> saved() async {
    final rows = await _db
        .from('receipts')
        .select('id, store_name, purchase_date, total_amount, lines, '
            'inventory_items(name, purchased_qty, unit, unit_price)')
        .order('purchase_date', ascending: false)
        .order('created_at', ascending: false);
    return rows.map(SavedReceipt.fromRow).toList();
  }

  @override
  Future<String> confirm(ScannedReceipt r) async {
    final id = await _db.rpc('confirm_receipt', params: {
      'p_store': r.store,
      'p_purchase_date': r.date?.toIso8601String().substring(0, 10),
      'p_items': [for (final l in r.lines.where((l) => l.include)) l.toJson()],
    });
    return id as String;
  }
}
