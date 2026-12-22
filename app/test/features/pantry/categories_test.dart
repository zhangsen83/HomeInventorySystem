import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/pantry/domain/categories.dart';

void main() {
  test('there are 18 categories, matching the server list', () {
    expect(categoryLabels.length, 18);
  });

  test('every category except other is in exactly one group', () {
    final grouped = categoryGroups.values.expand((c) => c).toList();
    expect(grouped.toSet().length, grouped.length);
    expect({...grouped, 'other'}, categoryLabels.keys.toSet());
    expect(groupOf('poultry'), 'Meat & seafood');
    expect(groupOf('other'), 'Everything else');
  });

  test('names suggest a category, in English or Malay', () {
    expect(suggestCategory('Gardenia Bread 400g'), 'bakery');
    expect(suggestCategory('Susu Segar 1L'), 'dairy');
    expect(suggestCategory('Ayam Slice 200g'), 'poultry');
    expect(suggestCategory('Ribeye steak'), 'meat');
    expect(suggestCategory('Kuih lapis'), isNull);
  });

  test('defaults follow the category', () {
    expect(defaultStorage('frozen'), 'freezer');
    expect(defaultStorage('bakery'), 'shelves');
    expect(defaultStorage('dairy'), 'fridge');
    expect(defaultUnit('bakery'), 'loaf');
  });
}
