import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../theme/theme.dart';

/// A line icon from assets/icons, tinted to [color].
class AppIcon extends StatelessWidget {
  const AppIcon(this.name, {super.key, this.size = 24, this.color = AppColors.text});
  final String name;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/icons/$name.svg',
    width: size,
    height: size,
    colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
    excludeFromSemantics: true,
  );
}

// Colour food icons where Figma has one; line icons for the rest.
const _food = {
  'bakery': 'bread', 'dairy': 'milk', 'eggs': 'egg', 'poultry': 'chicken',
  'fruits': 'banana', 'vegetables': 'spinach', 'noodles': 'pasta',
  'dry_goods': 'rice', 'snacks': 'pudding', 'other': 'basket',
};
const _line = {
  'meat': 'cat_meat', 'seafood': 'cat_seafood', 'frozen': 'cat_frozen',
  'dry_canned': 'cat_canned', 'cooking': 'pot', 'baking': 'cat_baking',
  'beverages': 'cat_beverages', 'condiments': 'cat_condiments',
};

// A few names have a closer picture than their category's (cheese is dairy, garlic is vegetables).
const _byName = {
  'cheese': 'cheese', 'cheddar': 'cheese', 'garlic': 'garlic', 'bawang putih': 'garlic',
  'banana': 'banana', 'pisang': 'banana', 'egg': 'egg', 'telur': 'egg', 'rice': 'rice',
  'beras': 'rice', 'pasta': 'pasta', 'spaghetti': 'pasta', 'pudding': 'pudding',
};

/// The item's picture, picked by name, then category. Decorative: the item name is the label.
class FoodIcon extends StatelessWidget {
  const FoodIcon(this.category, {super.key, this.size = 28, this.name = ''});
  final String category, name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final n = name.toLowerCase();
    final byName = _byName.entries.where((e) => n.contains(e.key)).firstOrNull?.value;
    if (byName != null) {
      return SvgPicture.asset('assets/food/$byName.svg',
          width: size, height: size, excludeFromSemantics: true);
    }
    final line = _line[category];
    if (line != null) {
      return SizedBox.square(
        dimension: size,
        child: Center(child: AppIcon(line, size: size * .8, color: AppColors.textSecondary)),
      );
    }
    return SvgPicture.asset(
      'assets/food/${_food[category] ?? 'basket'}.svg',
      width: size,
      height: size,
      excludeFromSemantics: true,
    );
  }
}

/// One picture from assets/food by file name ("pasta", "fried-egg").
class FoodPicture extends StatelessWidget {
  const FoodPicture(this.asset, {super.key, this.size = 28});
  final String asset;
  final double size;

  @override
  Widget build(BuildContext context) => SvgPicture.asset(
    'assets/food/$asset.svg',
    width: size,
    height: size,
    excludeFromSemantics: true,
  );
}
