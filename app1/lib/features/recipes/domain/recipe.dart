import '../../pantry/domain/pantry_item.dart';

class Ingredient {
  Ingredient({required this.name, required this.amount, this.pantryItemId});
  final String name, amount;
  final String? pantryItemId; // set when it comes from the user's pantry

  factory Ingredient.fromJson(Map<String, dynamic> j) => Ingredient(
    name: j['name'] as String,
    amount: j['amount'] as String? ?? '',
    pantryItemId: j['from_inventory'] == true ? j['pantry_item_id'] as String? : null,
  );
}

class Recipe {
  Recipe({
    required this.title,
    required this.summary,
    required this.minutes,
    required this.servings,
    required this.ingredients,
    required this.steps,
    this.photoUrl,
    this.json = const {},
  });
  final Map<String, dynamic> json; // as the server sent it, so a cooked recipe can be saved whole
  final String title, summary;
  final int minutes, servings;
  final List<Ingredient> ingredients;
  final List<String> steps;
  final String? photoUrl; // a real photo of the dish (from Wikipedia), when one was found

  factory Recipe.fromJson(Map<String, dynamic> j) => Recipe(
    title: j['title'] as String,
    summary: j['summary'] as String? ?? '',
    minutes: (j['cook_time_minutes'] as num).round(),
    servings: (j['servings'] as num).round(),
    ingredients: [for (final i in j['ingredients'] as List) Ingredient.fromJson(i as Map<String, dynamic>)],
    // The screen numbers the steps itself; drop any "1." or "2)" the AI wrote (older recipes too).
    steps: [for (final s in j['steps'] as List) (s as String).replaceFirst(RegExp(r'^\s*(step\s*)?\d+\s*[.):-]\s*', caseSensitive: false), '')],
    photoUrl: j['photo_url'] as String?,
    json: j,
  );

  /// The pantry items this recipe uses, in recipe order.
  List<PantryItem> uses(List<PantryItem> pantry) => [
    for (final i in ingredients) ?pantry.where((p) => p.id == i.pantryItemId).firstOrNull,
  ];

  /// How many of those expire within [days].
  int expiring(List<PantryItem> pantry, {int days = 3}) =>
      uses(pantry).where((p) => p.daysLeft <= days).length;
}

/// The pantry quantity an ingredient's amount stands for, when the units agree ("250 ml" of a
/// 1000 ml item); otherwise the whole item, since a guess in other units would be wrong.
double usedQuantity(String amount, PantryItem item) {
  final m = RegExp(r'([\d.]+)\s*([a-zA-Z]+)?').firstMatch(amount);
  final n = m == null ? null : double.tryParse(m.group(1)!);
  final unit = m?.group(2)?.toLowerCase();
  final same = unit == null || unit == item.unit.toLowerCase() ||
      (unit.endsWith('s') && unit.substring(0, unit.length - 1) == item.unit.toLowerCase());
  if (n == null || n <= 0 || !same) return item.quantity;
  return n < item.quantity ? n : item.quantity;
}
