import 'package:simpan/features/recipes/domain/recipe.dart';
import 'package:simpan/features/recipes/data/recipe_repository.dart';

List<Recipe> sampleRecipes() => [
  Recipe.fromJson({
    'title': 'Creamy Spinach Chicken Pasta', 'summary': 'A quick one-pan dinner.',
    'cook_time_minutes': 25, 'servings': 2,
    'ingredients': [
      {'name': 'Milk', 'amount': '250 ml', 'from_inventory': true, 'pantry_item_id': 'milk'},
      {'name': 'Spinach', 'amount': '1 bunch', 'from_inventory': true, 'pantry_item_id': 'spinach'},
      {'name': 'Penne pasta', 'amount': '200 g', 'from_inventory': false, 'pantry_item_id': null},
    ],
    'steps': ['Boil the pasta.', 'Wilt the spinach in the milk.', 'Toss together.'],
    'uses_expiring': ['Milk', 'Spinach'],
    'photo_url': 'https://thumb.wikimedia.org/wikipedia/commons/thumb/a/aa/Pasta.jpg/960px-Pasta.jpg',
  }),
  Recipe.fromJson({
    'title': 'Spinach & Egg Fried Rice', 'summary': '', 'cook_time_minutes': 15, 'servings': 2,
    'ingredients': [
      {'name': 'Eggs', 'amount': '2', 'from_inventory': true, 'pantry_item_id': 'eggs'},
    ],
    'steps': ['Fry everything.'], 'uses_expiring': [],
  }),
];

class FakeRecipeRepository implements RecipeRepository {
  FakeRecipeRepository({this.error, this.delay = Duration.zero, this.allergenList = const ['Peanuts']});
  final RecipeError? error;
  final Duration delay;
  final List<String> allergenList;
  List<String>? lastIds;
  int? lastMinutes;
  String? lastMeal;

  @override
  Future<List<Recipe>> generate(List<String> itemIds, {int? maxMinutes, String? meal}) async {
    lastIds = itemIds;
    lastMinutes = maxMinutes;
    lastMeal = meal;
    await Future<void>.delayed(delay);
    if (error != null) throw error!;
    return sampleRecipes();
  }

  @override
  Future<List<String>> allergens() async => allergenList;

  final cookedList = <CookedRecipe>[];

  @override
  Future<List<CookedRecipe>> cooked() async => [...cookedList];

  @override
  Future<void> saveCooked(Recipe recipe) async =>
      cookedList.insert(0, (recipe: recipe, at: DateTime(2026, 10, 12)));
}
