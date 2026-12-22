import 'package:supabase_flutter/supabase_flutter.dart';

class Profile {
  Profile({required this.email, this.name, this.allergens = const [], this.budget});
  final String email;
  String? name;
  List<String> allergens;
  double? budget;
}

abstract class ProfileRepository {
  Future<Profile> load();
  Future<void> saveName(String? name);
  Future<void> saveAllergens(List<String> allergens);
  Future<void> saveBudget(double? rm);
  Future<void> signOut();

  /// Deletes the account and, by cascade, every row the user owns.
  Future<void> deleteAccount();
}

class SupabaseProfileRepository implements ProfileRepository {
  SupabaseProfileRepository([SupabaseClient? client]) : _db = client ?? Supabase.instance.client;
  final SupabaseClient _db;

  String get _id => _db.auth.currentUser!.id;

  @override
  Future<Profile> load() async {
    final row = await _db
        .from('profiles')
        .select('display_name, allergens, monthly_budget')
        .maybeSingle();
    return Profile(
      email: _db.auth.currentUser?.email ?? '',
      name: row?['display_name'] as String?,
      allergens: [for (final a in (row?['allergens'] as List? ?? [])) a as String],
      budget: (row?['monthly_budget'] as num?)?.toDouble(),
    );
  }

  Future<void> _save(Map<String, dynamic> patch) =>
      _db.from('profiles').upsert({'id': _id, ...patch});

  @override
  Future<void> saveName(String? name) => _save({'display_name': name});

  @override
  Future<void> saveAllergens(List<String> allergens) => _save({'allergens': allergens});

  @override
  Future<void> saveBudget(double? rm) => _save({'monthly_budget': rm});

  @override
  Future<void> signOut() => _db.auth.signOut();

  @override
  Future<void> deleteAccount() async {
    await _db.rpc('delete_my_account');
    await _db.auth.signOut();
  }
}
