"""Compare our category shelf-life defaults with USDA FoodKeeper and print merged values.

Usage: python3 server/scripts/foodkeeper_compare.py ~/Downloads/FoodKeeper-Data.xls
Data: FSIS FoodKeeper (foodsafety.gov FoodKeeper app), catalog.data.gov/dataset/fsis-foodkeeper-data
Needs: pip install xlrd
"""
import re
import statistics
import sys

import xlrd

# Our current defaults (server/sql/05_seed.sql) and default storage (08_storage.sql, 10_pantry_categories.sql).
OURS = {
    'dairy': (7, 'fridge'), 'eggs': (21, 'fridge'), 'meat': (3, 'fridge'), 'poultry': (2, 'fridge'),
    'seafood': (2, 'fridge'), 'bakery': (4, 'shelves'), 'fruits': (7, 'boxes'), 'vegetables': (5, 'fridge'),
    'frozen': (90, 'freezer'), 'dry_canned': (365, 'shelves'), 'noodles': (180, 'shelves'),
    'cooking': (365, 'shelves'), 'baking': (365, 'shelves'), 'dry_goods': (365, 'shelves'),
    'beverages': (180, 'shelves'), 'snacks': (90, 'shelves'), 'condiments': (180, 'shelves'),
    'other': (14, 'fridge'),
}

# FoodKeeper Category_ID + name pattern -> our category. First match wins; unmatched products are skipped.
RULES = [
    ('eggs',       {7},      r'^eggs / in shell'),
    ('cooking',    {7},      r'coconut milk'),
    ('dairy',      {7},      r'^(?!egg)'),
    ('meat',       {10},     r''),
    ('poultry',    {15},     r'^(?!giblets)'),
    ('seafood',    {20, 21}, r'^(?!.*(cooked|live|caviar))'),
    ('bakery',     {2},      r'commercial|bagel / fresh|pastries|doughnut'),
    ('bakery',     {9},      r'commercially baked'),
    ('fruits',     {18},     r'^(?!applesauce|coconut / shredded)'),
    ('vegetables', {19},     r'^(?!kimchi|marinated|basil / dried)'),
    ('frozen',     {8},      r''),
    ('dry_canned', {23},     r'^canned goods|fruit cocktail|milk / canned'),
    ('noodles',    {9},      r'pasta / dry|dry egg noodles'),
    ('cooking',    {3},      r'oil|shortening|tamarind|garlic'),
    ('cooking',    {6},      r'vinegar|curry paste|oyster sauce|soy sauce'),
    ('baking',     {3},      r'baking|flour|sugar|yeast|cocoa|chocolate|extract|cornstarch|mix|gelatin|frosting'),
    ('dry_goods',  {3},      r'spice|herbs / dried|seasoning|chili powder'),
    ('dry_goods',  {9},      r'rice|beans / dried|lentils|peas / dried|oats|quinoa / uncooked|whole grain|mung bean / dry'),
    ('dry_goods',  {23},     r'mushrooms / dried'),
    ('beverages',  {5},      r'^(?!.*(fresh squeezed|homemade|freshly|wine|liquor|fresh$))'),
    ('snacks',     {23},     r'cracker|chips|pretzel|nuts|almonds|cashews|peanuts|pecans|macadamia|walnut|popcorn|gummy|marshmallow|fruits, dried|cereal / ready'),
    ('condiments', {6},      r''),
]
COLUMN = {'fridge': 'Refrigerate', 'freezer': 'Freeze', 'shelves': 'Pantry', 'boxes': 'Pantry'}
DAYS = {'days': 1, 'day': 1, 'weeks': 7, 'week': 7, 'months': 365 / 12, 'month': 365 / 12, 'years': 365, 'year': 365}


def max_days(row, col, head):
    """USDA's "use within" limit (top of the range) from the date of purchase (DOP_ columns),
    else the plain column; None if not a number of days/weeks/months/years."""
    for prefix in ('DOP_', ''):
        hi, unit = row[head.index(f'{prefix}{col}_Max')], row[head.index(f'{prefix}{col}_Metric')]
        mult = DAYS.get(str(unit).strip().lower())
        if hi != '' and mult:
            return float(hi) * mult
    return None


def main(path):
    sheet = xlrd.open_workbook(path).sheet_by_name('Product')
    head = sheet.row_values(0)
    found = {c: [] for c in OURS}
    for r in range(1, sheet.nrows):
        row = sheet.row_values(r)
        cat_id, text = int(row[1]), f"{row[2]} / {row[3]}".strip(' /').lower()
        ours = next((c for c, ids, pat in RULES if cat_id in ids and re.search(pat, text)), None)
        if ours:
            d = max_days(row, COLUMN[OURS[ours][1]], head)
            if d:
                found[ours].append(d)

    print('category    storage  ours  fk_n  fk_min  fk_median  fk_max  merged')
    merged = {}
    for c, (days, storage) in OURS.items():
        v = found[c]
        fk = round(statistics.median(v)) if v else None
        # Merge: cap our estimate at FoodKeeper's typical limit; keep ours when shorter (Malaysian heat shortens shelf life).
        merged[c] = min(days, fk) if fk else days
        print(f"{c:<11} {storage:<8} {days:>4}  {len(v):>4}  {round(min(v)) if v else '-':>6}  "
              f"{fk if fk else '-':>9}  {round(max(v)) if v else '-':>6}  {merged[c]:>6}")
    return merged


if __name__ == '__main__':
    result = main(sys.argv[1])
    assert all(d > 0 for d in result.values()), 'shelf life must be positive (table check constraint)'
