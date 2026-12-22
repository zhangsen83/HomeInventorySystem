import 'package:simpan/features/profile/data/profile_repository.dart';

class FakeProfileRepository implements ProfileRepository {
  FakeProfileRepository({String? name = 'Zhang Sen', List<String> allergens = const ['Peanuts'], double? budget = 600})
    : profile = Profile(email: 'zhang.sen@example.com', name: name, allergens: [...allergens], budget: budget);
  final Profile profile;
  final calls = <String>[];

  @override
  Future<Profile> load() async =>
      Profile(email: profile.email, name: profile.name, allergens: [...profile.allergens], budget: profile.budget);

  @override
  Future<void> saveName(String? name) async {
    calls.add('name:$name');
    profile.name = name;
  }

  @override
  Future<void> saveAllergens(List<String> allergens) async {
    calls.add('allergens:${allergens.join(',')}');
    profile.allergens = allergens;
  }

  @override
  Future<void> saveBudget(double? rm) async {
    calls.add('budget:$rm');
    profile.budget = rm;
  }

  @override
  Future<void> signOut() async => calls.add('signOut');

  @override
  Future<void> deleteAccount() async => calls.add('delete');
}
