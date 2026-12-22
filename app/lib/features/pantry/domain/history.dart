import 'package:flutter/material.dart' show DateUtils;

import 'freshness.dart';

enum HistoryAction { used, thrown, expired }

/// One time food left the pantry: used, thrown away or expired (a pantry_events row).
class HistoryEntry {
  HistoryEntry({
    required this.id,
    required this.itemId,
    required this.name,
    required this.category,
    required this.unit,
    required this.qty,
    required this.unitPrice,
    required this.action,
    required this.at,
    this.restoredAt,
    this.expiry,
  });

  final String id;
  final String? itemId; // null once the item was removed from Simpan
  final String name, category, unit;
  final double qty, unitPrice;
  final HistoryAction action;
  final DateTime at; // local time
  final DateTime? restoredAt, expiry; // expiry: the item's date, when the item still exists

  bool get wasted => action != HistoryAction.used;
  double get lost => round2(qty * unitPrice);

  static const putBackDays = 7;

  /// Why this can't be put back, or null when it can. Mirrors the checks in put_back().
  String? blocked(DateTime now) {
    if (restoredAt != null) return 'Put back';
    if (itemId == null || expiry == null) return 'No longer in Simpan';
    if (now.difference(at) > const Duration(days: putBackDays)) return 'Over $putBackDays days';
    if (expiry!.isBefore(DateUtils.dateOnly(now))) return 'Expired';
    return null;
  }

  factory HistoryEntry.fromRow(Map<String, dynamic> r) {
    final item = r['inventory_items'] as Map<String, dynamic>?;
    num n(Object? v) => v is num ? v : num.parse('$v');
    return HistoryEntry(
      id: r['id'] as String,
      itemId: r['item_id'] as String?,
      name: r['item_name'] as String,
      category: r['category'] as String,
      unit: r['unit'] as String,
      qty: n(r['quantity']).toDouble(),
      unitPrice: n(r['unit_price']).toDouble(),
      action: HistoryAction.values.byName(r['action'] as String),
      at: DateTime.parse(r['happened_at'] as String).toLocal(),
      restoredAt: r['restored_at'] == null ? null : DateTime.parse(r['restored_at'] as String).toLocal(),
      expiry: item?['expiry_date'] == null ? null : DateTime.parse(item!['expiry_date'] as String),
    );
  }
}
