/// The 18 server categories (server/src/services/gemini.ts CATEGORIES), in the
/// order the Add item category sheet shows them.
const categoryLabels = {
  'bakery': 'Bakery',
  'dairy': 'Dairy',
  'eggs': 'Eggs',
  'meat': 'Meat',
  'poultry': 'Poultry',
  'seafood': 'Seafood',
  'fruits': 'Fruits',
  'vegetables': 'Vegetables',
  'frozen': 'Frozen',
  'dry_canned': 'Dry & canned',
  'noodles': 'Noodles',
  'cooking': 'Cooking',
  'baking': 'Baking',
  'dry_goods': 'Dry goods',
  'beverages': 'Beverages',
  'snacks': 'Snacks',
  'condiments': 'Condiments',
  'other': 'Other',
};

String categoryLabel(String c) => categoryLabels[c] ?? 'Other';

/// Display groups for the Pantry filter and Insights. Add item keeps all 18;
/// 'other' belongs to no group and shows as "Everything else" in Insights.
const categoryGroups = {
  'Produce': ['fruits', 'vegetables'],
  'Meat & seafood': ['meat', 'poultry', 'seafood'],
  'Dairy & eggs': ['dairy', 'eggs'],
  'Bakery': ['bakery'],
  'Frozen': ['frozen'],
  'Pantry staples': ['dry_canned', 'noodles', 'cooking', 'baking', 'dry_goods', 'condiments'],
  'Drinks & snacks': ['beverages', 'snacks'],
};

String groupOf(String category) =>
    categoryGroups.entries
        .where((e) => e.value.contains(category))
        .map((e) => e.key)
        .firstOrNull ??
    'Everything else';

// shortcut: English/Malay keywords seen on local receipts; extend as real names show up.
const _keywords = {
  'bakery': ['bread', 'roti', 'bun', 'croissant', 'gardenia', 'massimo'],
  'dairy': ['milk', 'susu', 'yogurt', 'yoghurt', 'cheese', 'butter', 'cream'],
  'eggs': ['egg', 'telur'],
  'poultry': ['chicken', 'ayam', 'duck', 'itik'],
  'meat': ['steak', 'beef', 'daging', 'lamb', 'mutton', 'kambing', 'sausage', 'bacon'],
  'seafood': ['fish', 'ikan', 'prawn', 'udang', 'sotong', 'squid', 'salmon', 'crab'],
  'fruits': ['apple', 'banana', 'pisang', 'orange', 'oren', 'mango', 'grape', 'durian', 'papaya', 'epal'],
  'vegetables': ['spinach', 'bayam', 'cabbage', 'kobis', 'sawi', 'carrot', 'lobak', 'tomato', 'onion', 'bawang', 'garlic', 'potato', 'kangkung', 'broccoli', 'lettuce'],
  'frozen': ['frozen', 'ice cream', 'ais krim', 'nugget'],
  'dry_canned': ['canned', 'tin', 'sardin', 'tuna', 'baked beans'],
  'noodles': ['mee', 'mi ', 'noodle', 'maggi', 'pasta', 'spaghetti', 'bihun', 'kuey teow', 'macaroni'],
  'cooking': ['cooking oil', 'minyak', 'oil'],
  'baking': ['flour', 'tepung', 'sugar', 'gula', 'yeast', 'baking'],
  'dry_goods': ['rice', 'beras', 'oat', 'cereal', 'lentil', 'dhal'],
  'beverages': ['juice', 'jus', 'coffee', 'kopi', 'tea', 'teh', 'milo', 'drink', 'water', 'air ', 'soda', 'cola'],
  'snacks': ['chips', 'biscuit', 'biskut', 'chocolate', 'coklat', 'snack', 'keropok', 'cookie'],
  'condiments': ['sauce', 'sos', 'kicap', 'soy', 'ketchup', 'mayo', 'sambal', 'salt', 'garam', 'pepper', 'vinegar'],
};

/// Best guess at a category from the item name, or null when nothing matches.
String? suggestCategory(String name) {
  final n = ' ${name.toLowerCase()} ';
  for (final e in _keywords.entries) {
    if (e.value.any(n.contains)) return e.key;
  }
  return null;
}

/// Where an item of this category usually lives (mirrors category_shelf_life.default_storage).
String defaultStorage(String category) => switch (category) {
  'frozen' => 'freezer',
  'dry_canned' || 'noodles' || 'beverages' || 'snacks' || 'condiments' || 'bakery' ||
  'fruits' || 'cooking' || 'baking' || 'dry_goods' => 'shelves',
  _ => 'fridge',
};

const units = ['pcs', 'pack', 'loaf', 'bottle', 'carton', 'can', 'box', 'bag', 'bunch', 'g', 'kg', 'ml', 'L'];

String defaultUnit(String category) => switch (category) {
  'bakery' => 'loaf',
  'dairy' || 'beverages' => 'bottle',
  'meat' || 'poultry' || 'seafood' || 'noodles' || 'snacks' => 'pack',
  'dry_goods' => 'bag',
  _ => 'pcs',
};
