import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:simpan/features/pantry/domain/pantry_item.dart';
import 'package:simpan/features/recipes/domain/recipe.dart';
import 'package:simpan/features/recipes/data/recipe_repository.dart';
import 'package:simpan/features/recipes/presentation/recipes_screen.dart';
import 'package:simpan/core/theme/theme.dart';

import '../../fakes/fake_pantry_repository.dart';
import '../../fakes/fake_recipe_repository.dart';
import '../../fakes/seed.dart';

PantryItem milk(double qty, String unit) => PantryItem(
  id: 'm', name: 'Milk', category: 'dairy', unit: unit, storage: Storage.fridge, quantity: qty,
  purchasedQty: qty, unitPrice: 0.01, daysLeft: 1, estimated: false, receiptId: null,
  purchaseDate: DateTime(2026), expiryDate: DateTime(2026),
);

Future<void> pump(WidgetTester t, FakePantryRepository pantry, FakeRecipeRepository recipes) async {
  t.view.physicalSize = const Size(800, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: buildTheme(),
    home: RecipesScreen(pantry: pantry, recipes: recipes, cache: RecipeCache()),
  ));
  await t.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('an amount in the item\'s unit is used as is; anything else uses the whole item', () {
    expect(usedQuantity('250 ml', milk(1000, 'ml')), 250);
    expect(usedQuantity('2 cloves', milk(8, 'clove')), 2);
    expect(usedQuantity('2 cups', milk(1000, 'ml')), 1000);
    expect(usedQuantity('a splash', milk(1000, 'ml')), 1000);
    expect(usedQuantity('5000 ml', milk(1000, 'ml')), 1000);
  });

  test('short names drop sizes and counts', () {
    expect(shortName('Dutch Lady Milk 1L'), 'Dutch Lady Milk');
    expect(shortName('Eggs Grade A × 10'), 'Eggs Grade A');
  });

  testWidgets('picks what expires first, sends it, and lists the ideas', (t) async {
    final recipes = FakeRecipeRepository();
    await pump(t, FakePantryRepository(seedItems()), recipes);
    expect(find.text('Excluding peanuts · from your profile'), findsOneWidget);
    expect(find.text('Milk'), findsOneWidget); // in the swipe row, with how soon it goes off
    expect(find.text('Tomorrow'), findsOneWidget);
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    expect(recipes.lastIds, unorderedEquals(['milk', 'spinach', 'bananas']));
    expect((recipes.lastMinutes, recipes.lastMeal), (null, null));
    expect(find.text('Creamy Spinach Chicken Pasta'), findsOneWidget);
    expect(find.text('Milk · tomorrow'), findsOneWidget); // names the food it uses
    expect(find.text('Spinach · 2 days'), findsOneWidget);
    expect(find.text('Get new ideas'), findsOneWidget);
    // The picker folds to one line; Change opens it again.
    expect(find.textContaining('Milk, Spinach, Bananas'), findsOneWidget);
    expect(find.text('Get 3 recipes'), findsNothing);
    await t.tap(find.text('Change'));
    await t.pumpAndSettle();
    expect(find.text('Get 3 recipes'), findsOneWidget);
    expect(find.text('Creamy Spinach Chicken Pasta'), findsOneWidget); // recipes stay below
  });

  testWidgets('while loading, the button spins and the pot and cards animate', (t) async {
    await pump(t, FakePantryRepository(seedItems()), FakeRecipeRepository(delay: const Duration(seconds: 2)));
    await t.tap(find.text('Get 3 recipes'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Finding recipes…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Cooking up ideas with your Milk, Spinach, Bananas…'), findsOneWidget); // names as written
    expect(find.byType(FadeTransition), findsWidgets);
    await t.pump(const Duration(seconds: 2));
    await t.pumpAndSettle(); // the animation stops once recipes arrive
    expect(find.text('Creamy Spinach Chicken Pasta'), findsOneWidget);
  });

  testWidgets('time and meal are sent and remembered', (t) async {
    final recipes = FakeRecipeRepository();
    await pump(t, FakePantryRepository(seedItems()), recipes);
    await t.tap(find.text('Any time'));
    await t.pumpAndSettle();
    await t.tap(find.text('Under 30 min'));
    await t.pumpAndSettle();
    await t.tap(find.text('Any meal'));
    await t.pumpAndSettle();
    await t.tap(find.text('Dinner'));
    await t.pumpAndSettle();
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    expect((recipes.lastMinutes, recipes.lastMeal), (30, 'dinner'));
    expect(find.textContaining('dinner · under 30 min'), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect((prefs.getInt('recipes.minutes'), prefs.getString('recipes.meal')), (30, 'dinner'));

    // Next visit starts with the same choices.
    await pump(t, FakePantryRepository(seedItems()), FakeRecipeRepository());
    expect(find.text('Under 30 min'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
  });

  testWidgets('food that is not about to expire can be added from the pantry', (t) async {
    final recipes = FakeRecipeRepository();
    await pump(t, FakePantryRepository(seedItems()), recipes);
    expect(find.text('Cheddar'), findsNothing); // 18 days left: not in the row
    await t.tap(find.text('+ More from pantry'));
    await t.pumpAndSettle();
    expect(find.text('3 of 10 picked'), findsOneWidget);
    expect(find.text('Yogurt'), findsNothing); // expired food is never offered
    await t.tap(find.text('Cheddar'));
    await t.pumpAndSettle();
    await t.tap(find.text('Done'));
    await t.pumpAndSettle();
    // Now at the end of the row, picked.
    await t.scrollUntilVisible(find.text('Cheddar'), 200,
        scrollable: find.descendant(of: find.byType(ListView).last, matching: find.byType(Scrollable)).first);
    expect(find.text('Cheddar'), findsOneWidget);
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    expect(recipes.lastIds, contains('cheddar'));
  });

  test('steps lose any numbers the AI wrote, since the screen numbers them', () {
    final r = Recipe.fromJson({...sampleRecipes().first.json, 'steps': ['1. Mash the bananas.', '2) Add sugar.', 'Step 3: Fry.', '10 minutes on low heat.']});
    expect(r.steps, ['Mash the bananas.', 'Add sugar.', 'Fry.', '10 minutes on low heat.']);
  });

  test('a recipe keeps its photo link from the server', () {
    expect(sampleRecipes().first.photoUrl, startsWith('https://thumb.wikimedia.org/'));
    expect(sampleRecipes().last.photoUrl, isNull);
  });

  testWidgets('a dish photo shows with its credit; no photo keeps the drawn icon', (t) async {
    await pump(t, FakePantryRepository(seedItems()), FakeRecipeRepository());
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    // In tests the photo can't load, so the card falls back to its icon without errors.
    expect(find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'Photo of Creamy Spinach Chicken Pasta'),
        findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'Photo of Spinach & Egg Fried Rice'),
        findsNothing);
    await t.tap(find.text('Creamy Spinach Chicken Pasta'));
    await t.pumpAndSettle();
    expect(find.text('Photo: Wikipedia'), findsOneWidget);
    t.state<NavigatorState>(find.byType(Navigator)).pop();
    await t.pumpAndSettle();
    await t.tap(find.text('Spinach & Egg Fried Rice'));
    await t.pumpAndSettle();
    expect(find.text('Photo: Wikipedia'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('a failed request explains and retries', (t) async {
    await pump(t, FakePantryRepository(seedItems()),
        FakeRecipeRepository(error: RecipeError('The recipe service did not respond.')));
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    expect(find.text("Couldn't get recipes right now"), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
  });

  testWidgets('cooking takes the used items out of the pantry', (t) async {
    final pantry = FakePantryRepository(seedItems());
    await pump(t, pantry, FakeRecipeRepository());
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Creamy Spinach Chicken Pasta'));
    await t.pumpAndSettle();
    expect(find.text('2 of 3 in pantry'), findsOneWidget);
    expect(find.text('Not in pantry'), findsOneWidget);
    await t.tap(find.text('I cooked this · update pantry'));
    await t.pumpAndSettle();
    expect(find.text('−1 bottle'), findsOneWidget); // "250 ml" can't come off a bottle: all of it
    await t.tap(find.text('Update pantry'));
    await t.pumpAndSettle();
    expect(pantry.calls, ['markUsed:milk:1.0', 'markUsed:spinach:1.0']);
    expect(find.text('Creamy Spinach Chicken Pasta'), findsOneWidget); // back on the list
  });

  testWidgets('a cooked recipe is remembered and offered when ideas fail', (t) async {
    final recipes = FakeRecipeRepository();
    await pump(t, FakePantryRepository(seedItems()), recipes);
    expect(find.text('Or cook one you made before'), findsNothing);
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    await t.tap(find.text('Creamy Spinach Chicken Pasta'));
    await t.pumpAndSettle();
    expect(find.text('Ready in 25 min'), findsOneWidget);
    await t.tap(find.text('I cooked this · update pantry'));
    await t.pumpAndSettle();
    await t.tap(find.text('Update pantry'));
    await t.pumpAndSettle();
    expect(recipes.cookedList.single.recipe.title, 'Creamy Spinach Chicken Pasta');

    // Later the service is down: the cooked recipe is still there to cook.
    final down = FakeRecipeRepository(error: RecipeError('down'))..cookedList.addAll(recipes.cookedList);
    await pump(t, FakePantryRepository(seedItems()), down);
    await t.tap(find.text('Get 3 recipes'));
    await t.pumpAndSettle();
    expect(find.text('Or cook one you made before'), findsOneWidget);
    expect(find.text('25 min · cooked 12 Oct'), findsOneWidget);
  });
}
