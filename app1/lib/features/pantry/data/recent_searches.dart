import 'package:shared_preferences/shared_preferences.dart';

/// The last few Pantry searches, kept on this phone.
class RecentSearches {
  static const _key = 'recent_searches', _max = 5;

  Future<List<String>> load() async => (await SharedPreferences.getInstance()).getStringList(_key) ?? [];

  /// Newest first; the same words twice move to the top instead of repeating.
  Future<List<String>> add(String q) async {
    final t = q.trim();
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList(_key) ?? [];
    if (t.isEmpty) return list;
    final next = [t, ...list.where((x) => x.toLowerCase() != t.toLowerCase())].take(_max).toList();
    await p.setStringList(_key, next);
    return next;
  }

  Future<void> clear() async => (await SharedPreferences.getInstance()).remove(_key);
}
