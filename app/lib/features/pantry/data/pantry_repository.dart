import '../domain/history.dart';
import '../domain/pantry_item.dart';

abstract class PantryRepository {
  /// Active items ordered by days_left asc, then name asc.
  Future<List<PantryItem>> activeItems();
  Future<void> markUsed(String id, double qty);
  Future<void> discard(String id, double qty);
  Future<void> remove(String id);
  Future<void> update(String id,
      {String? name,
      String? category,
      String? unit,
      Storage? storage,
      double? quantity,
      double? unitPrice,
      DateTime? expiryDate});
  Future<void> add(
      {required String name,
      required String category,
      required Storage storage,
      required double quantity,
      required String unit,
      required double unitPrice,
      DateTime? expiryDate});
  Future<Map<String, int>> shelfLifeDays();

  /// What left the pantry, newest first.
  Future<List<HistoryEntry>> history();

  /// Returns one history entry's amount to the pantry (and off the waste totals if wasted).
  Future<void> putBack(String entryId);
}
