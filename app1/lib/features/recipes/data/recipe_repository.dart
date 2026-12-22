import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../domain/recipe.dart';

/// Raised with a message the user can act on.
class RecipeError implements Exception {
  RecipeError(this.message, {this.offline = false});
  final String message;
  final bool offline;
  @override
  String toString() => message;
}

abstract class RecipeRepository {
  /// Three recipes built around [itemIds] (or the riskiest items when empty), within [maxMinutes]
  /// and for [meal] when given. FR7.
  Future<List<Recipe>> generate(List<String> itemIds, {int? maxMinutes, String? meal});

  /// Allergens from the profile; recipes never use them.
  Future<List<String>> allergens();

  /// Recipes this user cooked, newest first, one per title.
  Future<List<CookedRecipe>> cooked();

  /// Remembers a recipe as cooked ("I cooked this").
  Future<void> saveCooked(Recipe recipe);
}

typedef CookedRecipe = ({Recipe recipe, DateTime at});

class ApiRecipeRepository implements RecipeRepository {
  ApiRecipeRepository({String? baseUrl, SupabaseClient? db})
    : _base = baseUrl ?? const String.fromEnvironment('API_URL'),
      _db = db ?? Supabase.instance.client;
  final String _base;
  final SupabaseClient _db;

  @override
  Future<List<Recipe>> generate(List<String> itemIds, {int? maxMinutes, String? meal}) async {
    final token = _db.auth.currentSession?.accessToken;
    if (token == null) throw RecipeError('Your session ended. Log in again.');
    final http.Response res;
    try {
      res = await http
          .post(
            Uri.parse('$_base/recipes/generate'),
            headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
            body: jsonEncode({
              'item_ids': itemIds,
              'max_minutes': ?maxMinutes,
              'meal': ?meal,
            }),
          )
          .timeout(const Duration(seconds: 45));
    } catch (_) {
      throw RecipeError('Recipe ideas need a connection. Your pantry still works.', offline: true);
    }
    final body = jsonDecode(res.body.isEmpty ? '{}' : res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw RecipeError(body['error'] as String? ??
          "The recipe service didn't respond. Your pantry is safe, so try again in a moment.");
    }
    return [for (final r in body['recipes'] as List) Recipe.fromJson(r as Map<String, dynamic>)];
  }

  @override
  Future<List<CookedRecipe>> cooked() async {
    // cooked_recipes is owner-only under RLS, so this is the signed-in user's list.
    final rows = await _db
        .from('cooked_recipes')
        .select('recipe, cooked_at')
        .order('cooked_at', ascending: false)
        .limit(30);
    final seen = <String>{};
    return [
      for (final r in rows)
        if (seen.add((r['recipe']['title'] as String).toLowerCase()))
          (
            recipe: Recipe.fromJson(r['recipe'] as Map<String, dynamic>),
            at: DateTime.parse(r['cooked_at'] as String).toLocal(),
          ),
    ];
  }

  @override
  Future<void> saveCooked(Recipe recipe) =>
      _db.from('cooked_recipes').insert({'title': recipe.title, 'recipe': recipe.json});

  @override
  Future<List<String>> allergens() async {
    final row = await _db.from('profiles').select('allergens').maybeSingle();
    return [for (final a in (row?['allergens'] as List? ?? [])) a as String];
  }
}
