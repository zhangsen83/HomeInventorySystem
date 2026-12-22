import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../pantry/domain/freshness.dart';
import '../../pantry/domain/pantry_item.dart';
import '../../pantry/data/pantry_repository.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/recipe.dart';
import 'recipe_detail_screen.dart';
import '../data/recipe_repository.dart';

/// Generated recipes outlive tab switches, so the Recipes tab can reload its pantry freely.
class RecipeCache extends ValueNotifier<List<Recipe>?> {
  RecipeCache() : super(null);
}

/// "Dutch Lady Milk 1L" -> "Dutch Lady Milk": sizes and counts don't help pick an ingredient.
String shortName(String name) {
  final words = name.split(RegExp(r'\s+')).where((w) => !RegExp(r'\d|^[×x]$').hasMatch(w)).toList();
  return words.isEmpty ? name : words.join(' ');
}

/// Tile behind a recipe picture, and the picture, from words in the title.
(Color, Widget) recipeArt(Recipe r, int index, {double size = 34}) {
  final t = r.title.toLowerCase();
  final icon = t.contains('rice') || t.contains('egg')
      ? 'fried-egg'
      : t.contains('pudding') || t.contains('dessert') || t.contains('cake')
      ? 'pudding'
      : t.contains('pasta') || t.contains('noodle') || t.contains('mee') || t.contains('spaghetti')
      ? 'pasta'
      : null;
  const tints = [Color(0xFFFCE4E9), Color(0xFFFFEFCF), Color(0xFFE3EEFF)];
  return (
    tints[index % tints.length],
    icon == null
        ? AppIcon('pot', size: size * .8, color: AppColors.text)
        : FoodPicture(icon, size: size),
  );
}

/// The dish photo filling its box, or the drawn [art] while it loads, offline, or with no photo.
Widget recipePicture(Recipe r, Widget art) => r.photoUrl == null
    ? Center(child: art)
    : Image.network(
        r.photoUrl!,
        fit: BoxFit.cover,
        width: double.infinity,
        height: double.infinity,
        semanticLabel: 'Photo of ${r.title}',
        loadingBuilder: (_, child, progress) => progress == null ? child : Center(child: art),
        errorBuilder: (_, _, _) => Center(child: art),
      );

/// The dish photo across the top of a recipe card, with the cooking time on it.
class RecipePhoto extends StatelessWidget {
  const RecipePhoto(this.recipe, this.index, {super.key, this.height = 168});
  final Recipe recipe;
  final int index;
  final double height;

  @override
  Widget build(BuildContext context) {
    final (tint, art) = recipeArt(recipe, index, size: height * .36);
    return Container(
      height: height,
      color: tint,
      child: Stack(
        fit: StackFit.expand,
        children: [
          recipePicture(recipe, art),
          Positioned(
            top: 10,
            right: 10,
            child: Container(
              padding: const EdgeInsets.fromLTRB(8, 4, 10, 4),
              decoration: BoxDecoration(
                color: AppColors.dark.withValues(alpha: .75),
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AppIcon('clock', size: 13, color: AppColors.onBrand),
                  const SizedBox(width: 4),
                  Text('${recipe.minutes} min', style: AppText.labelS.copyWith(color: AppColors.onBrand)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Expiry colours as [ExpiryPill] uses them: red <= 1 day, amber 2-5 days, green later.
(Color, Color) expiryColors(int d) => d <= 1
    ? (AppColors.urgent, AppColors.urgentBg)
    : d <= 5
    ? (AppColors.soon, AppColors.soonBg)
    : (AppColors.fresh, AppColors.freshBg);

/// One pantry item a recipe uses: its picture, short name, and how soon it expires when that's soon.
class UseChip extends StatelessWidget {
  const UseChip(this.item, {super.key});
  final PantryItem item;

  @override
  Widget build(BuildContext context) {
    final soon = item.daysLeft <= 5;
    final (color, bg) = expiryColors(item.daysLeft);
    return Container(
      padding: const EdgeInsets.fromLTRB(6, 3, 10, 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          FoodIcon(item.category, size: 18, name: item.name),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              soon ? '${shortName(item.name)} · ${labelFor(item.daysLeft).toLowerCase()}' : shortName(item.name),
              overflow: TextOverflow.ellipsis,
              style: AppText.labelS.copyWith(color: color),
            ),
          ),
        ],
      ),
    );
  }
}

const _times = <int?>[null, 15, 30, 60];
const _meals = <String?>[null, 'breakfast', 'lunch', 'dinner', 'snack'];
String _timeLabel(int? m) => m == null ? 'Any time' : m == 60 ? 'Under 1 hour' : 'Under $m min';
String _mealLabel(String? m) => m == null ? 'Any meal' : '${m[0].toUpperCase()}${m.substring(1)}';

class RecipesScreen extends StatefulWidget {
  const RecipesScreen({
    super.key,
    required this.pantry,
    required this.recipes,
    required this.cache,
    this.trailing,
  });
  final PantryRepository pantry;
  final RecipeRepository recipes;
  final RecipeCache cache;
  final Widget? trailing; // top right of the header: bell and profile button

  @override
  State<RecipesScreen> createState() => _RecipesScreenState();
}

class _RecipesScreenState extends State<RecipesScreen> with SingleTickerProviderStateMixin {
  static const _minutesKey = 'recipes.minutes', _mealKey = 'recipes.meal';
  static const _maxPicks = 10; // the server takes at most ten

  List<PantryItem> _items = [];
  final Set<String> _picked = {};
  List<String> _allergens = [];
  int? _minutes;
  String? _meal;
  bool _loading = false;
  bool _editing = false; // the picker reopened after recipes came in
  String? _error;
  bool _offline = false;
  List<CookedRecipe> _cooked = [];
  // Drives the loading look: the pot stirs and the placeholder cards breathe.
  late final AnimationController _pulse;

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  // What is worth cooking soon: not yet expired, within 5 days.
  List<PantryItem> get _soon => _items.where((i) => i.daysLeft >= 0 && i.daysLeft <= 5).take(8).toList();

  // The swipe row: food to use up, then anything else picked from the pantry.
  List<PantryItem> get _row {
    final soon = _soon;
    return [...soon, ..._items.where((i) => _picked.contains(i.id) && !soon.contains(i))];
  }

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
    _loadItems(pickDefaults: true);
    widget.recipes.cooked().then((c) {
      if (mounted) setState(() => _cooked = c);
    }).catchError((_) {}); // history is a nice-to-have
    widget.recipes.allergens().then((a) {
      if (mounted) setState(() => _allergens = a);
    }).catchError((_) {});
    SharedPreferences.getInstance().then((p) {
      final m = p.getInt(_minutesKey), meal = p.getString(_mealKey);
      if (mounted) {
        setState(() {
          _minutes = _times.contains(m) ? m : null;
          _meal = _meals.contains(meal) ? meal : null;
        });
      }
    }).catchError((_) {}); // falls back to Any
  }

  Future<void> _loadItems({bool pickDefaults = false}) async {
    try {
      final items = await widget.pantry.activeItems();
      if (!mounted) return;
      setState(() {
        _items = items;
        _picked.removeWhere((id) => !items.any((i) => i.id == id));
        if (pickDefaults) _picked.addAll(_soon.where((i) => i.daysLeft <= 3).take(3).map((i) => i.id));
      });
    } catch (_) {}
  }

  Future<void> _generate() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    if (!MediaQuery.disableAnimationsOf(context)) _pulse.repeat(reverse: true);
    try {
      widget.cache.value = await widget.recipes.generate(_picked.toList(), maxMinutes: _minutes, meal: _meal);
      _editing = false;
    } catch (e) {
      _error = e is RecipeError ? e.message : "Couldn't get recipes right now. Try again in a moment.";
      _offline = e is RecipeError && e.offline;
    }
    _pulse.stop();
    if (mounted) setState(() => _loading = false);
  }

  void _toggle(PantryItem i) => setState(() {
    if (_picked.contains(i.id)) {
      _picked.remove(i.id);
    } else if (_picked.length < _maxPicks) {
      _picked.add(i.id);
    }
  });

  @override
  Widget build(BuildContext context) {
    final list = widget.cache.value;
    final picker = list == null || _editing;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Recipes', style: AppText.titleL),
                            const SizedBox(height: 2),
                            Text(
                              "Cook what's about to go off",
                              style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      ?widget.trailing,
                    ],
                  ),
                  const SizedBox(height: 20),
                  if (picker) ..._picker() else _choices(),
                  if (_loading) ...[
                    const SizedBox(height: 24),
                    ..._skeletons(),
                  ] else if (_error != null) ...[
                    const SizedBox(height: 20),
                    _errorCard(),
                    ..._madeBefore(),
                  ] else if (list == null) ...[
                    if (_cooked.isEmpty && _items.isNotEmpty) _empty(),
                    ..._madeBefore(),
                  ]
                  else ...[
                    const SizedBox(height: 24),
                    Text(
                      list.length == 1 ? '1 recipe for you' : '${list.length} recipes for you',
                      style: AppText.titleM,
                    ),
                    const SizedBox(height: 12),
                    if (list.isEmpty)
                      _note('No recipe fit without your allergens. Try other ingredients.')
                    else
                      for (final (i, r) in list.indexed) _card(r, i),
                  ],
                ],
              ),
            ),
            if (!picker && !_loading)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accentSoft,
                    foregroundColor: AppColors.accentDark,
                  ),
                  onPressed: _generate,
                  child: const Text('Get new ideas'),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Food to use up, time and meal, and the button: everything a request needs.
  List<Widget> _picker() {
    final row = _row;
    final more = _items.where((i) => i.daysLeft >= 0).length > row.length;
    return [
      Row(
        children: [
          Expanded(child: Text('Use up first', style: AppText.titleS)),
          if (more || row.isEmpty)
            TextButton(
              onPressed: _items.isEmpty ? null : _pickMore,
              child: const Text('+ More from pantry'),
            ),
        ],
      ),
      const SizedBox(height: 8),
      if (row.isEmpty)
        Text(
          _items.isEmpty
              ? 'Add some food to your pantry first.'
              : "Nothing is close to expiring, so we'll use what you have.",
          style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
        )
      else
        SizedBox(
          height: 48,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none, // the next pill peeks in from the edge
            itemCount: row.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, n) => _FoodPill(row[n], selected: _picked.contains(row[n].id), onTap: () => _toggle(row[n])),
          ),
        ),
      const SizedBox(height: 14),
      Row(
        children: [
          _OptionButton(
            icon: 'clock',
            label: _timeLabel(_minutes),
            onTap: () => _choose('How long can you cook?', _times, _timeLabel, _minutes, (v) {
              _minutes = v;
              SharedPreferences.getInstance().then((p) => v == null ? p.remove(_minutesKey) : p.setInt(_minutesKey, v));
            }),
          ),
          const SizedBox(width: 8),
          _OptionButton(
            icon: 'pot',
            label: _mealLabel(_meal),
            onTap: () => _choose('Which meal?', _meals, _mealLabel, _meal, (v) {
              _meal = v;
              SharedPreferences.getInstance().then((p) => v == null ? p.remove(_mealKey) : p.setString(_mealKey, v));
            }),
          ),
        ],
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed: _loading || _items.isEmpty ? null : _generate,
        // While loading it stays rust, with a spinner, so it reads as working rather than switched off.
        style: _loading
            ? FilledButton.styleFrom(
                disabledBackgroundColor: AppColors.accent,
                disabledForegroundColor: AppColors.onBrand,
              )
            : null,
        child: _loading
            ? const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2.2, color: AppColors.onBrand),
                  ),
                  SizedBox(width: 10),
                  Text('Finding recipes…'),
                ],
              )
            : const Text('Get 3 recipes'),
      ),
      if (_allergens.isNotEmpty) ...[
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const AppIcon('check', size: 14, color: AppColors.fresh),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                'Excluding ${_allergens.join(', ').toLowerCase()} · from your profile',
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ],
      if (_editing && !_loading)
        Center(
          child: TextButton(
            onPressed: () => setState(() => _editing = false),
            child: const Text('Keep these recipes'),
          ),
        ),
    ];
  }

  /// The picker folded to one line once recipes are in, so the photos get the screen.
  Widget _choices() {
    final names = _items.where((i) => _picked.contains(i.id)).map((i) => shortName(i.name)).toList();
    final parts = [
      names.isEmpty ? 'what expires soonest' : names.join(', '),
      ?_meal,
      if (_minutes != null) _timeLabel(_minutes).toLowerCase(),
    ];
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                text: 'Using ',
                style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
                children: [TextSpan(text: parts.join(' · '), style: AppText.labelM.copyWith(color: AppColors.text))],
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: _loading ? null : () => setState(() => _editing = true),
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  /// A short list of choices in a sheet; [apply] runs inside setState.
  Future<void> _choose<T>(String title, List<T> options, String Function(T) label, T current, void Function(T) apply) async {
    final picked = await showModalBottomSheet<(T,)>(
      context: context,
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(title, style: AppText.titleM),
            ),
            for (final o in options)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                title: Text(label(o), style: AppText.labelL),
                trailing: o == current ? const AppIcon('check', size: 18, color: AppColors.accent) : null,
                selected: o == current,
                onTap: () => Navigator.pop(ctx, (o,)),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
    if (picked != null && mounted) setState(() => apply(picked.$1));
  }

  /// The whole pantry, to pick food that isn't about to expire.
  Future<void> _pickMore() async {
    final choices = _items.where((i) => i.daysLeft >= 0).toList()..sort((a, b) => a.daysLeft.compareTo(b.daysLeft));
    final picked = {..._picked};
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.bg,
      showDragHandle: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .8),
          child: SafeArea(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                  child: Text('Cook with', style: AppText.titleM),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Text(
                    '${picked.length} of $_maxPicks picked',
                    style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                  ),
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final i in choices)
                        CheckboxListTile(
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                          controlAffinity: ListTileControlAffinity.trailing,
                          activeColor: AppColors.accent,
                          secondary: FoodIcon(i.category, size: 28, name: i.name),
                          title: Text(shortName(i.name), style: AppText.labelL),
                          subtitle: Text(
                            labelFor(i.daysLeft),
                            style: AppText.bodyS.copyWith(color: expiryColors(i.daysLeft).$1),
                          ),
                          value: picked.contains(i.id),
                          onChanged: picked.contains(i.id) || picked.length < _maxPicks
                              ? (on) => set(() => on! ? picked.add(i.id) : picked.remove(i.id))
                              : null,
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Done')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (done == true && mounted) {
      setState(() => _picked
        ..clear()
        ..addAll(picked));
    }
  }

  Future<void> _saveCooked(Recipe r) async {
    await widget.recipes.saveCooked(r);
    final c = await widget.recipes.cooked();
    if (mounted) setState(() => _cooked = c);
  }

  void _open(Recipe r, int index) => Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => RecipeDetailScreen(
        recipe: r,
        index: index,
        pantry: widget.pantry,
        items: _items,
        onCooked: _saveCooked,
      ),
    ),
  ).then((_) => _loadItems()); // cooking may have used things up

  static const _mon = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// "Cooked before": works offline and when the service is down.
  List<Widget> _madeBefore() {
    if (_cooked.isEmpty) return [];
    return [
      const SizedBox(height: 28),
      Text('Or cook one you made before', style: AppText.titleM),
      const SizedBox(height: 12),
      for (final (n, c) in _cooked.take(3).indexed)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: AppCard(
            child: InkWell(
              onTap: () => _open(c.recipe, n),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  children: [
                    Builder(builder: (_) {
                      final (tint, art) = recipeArt(c.recipe, n, size: 26);
                      return Container(
                        width: 56,
                        height: 56,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(color: tint, borderRadius: BorderRadius.circular(12)),
                        child: recipePicture(c.recipe, art),
                      );
                    }),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(c.recipe.title, style: AppText.labelL),
                          Text(
                            '${c.recipe.minutes} min · cooked ${c.at.day} ${_mon[c.at.month - 1]}',
                            style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const AppIcon('next', size: 18, color: AppColors.textSecondary),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
  }

  /// Before the first request: what a tap on the button brings.
  Widget _empty() => Padding(
    padding: const EdgeInsets.only(top: 40),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: const BoxDecoration(color: AppColors.soonBg, shape: BoxShape.circle),
          child: const Center(child: AppIcon('pot', size: 34, color: AppColors.text)),
        ),
        const SizedBox(height: 14),
        Text('Three ideas, ready in seconds', style: AppText.titleS, textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(
          'Each one uses the food you picked, with a photo, the time it takes and the steps.',
          textAlign: TextAlign.center,
          style: AppText.bodyM.copyWith(color: AppColors.textSecondary),
        ),
      ],
    ),
  );

  Widget _note(String text) => AppCard(
    padding: const EdgeInsets.all(16),
    child: Text(text, style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
  );

  List<Widget> _skeletons() {
    final names = _items.where((i) => _picked.contains(i.id)).map((i) => shortName(i.name));
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(color: AppColors.border, borderRadius: BorderRadius.circular(6)),
    );
    return [
      Row(
        children: [
          // A pot being stirred: a small rock either way.
          AnimatedBuilder(
            animation: _pulse,
            builder: (_, child) => Transform.rotate(
              angle: (Curves.easeInOut.transform(_pulse.value) - .5) * math.pi / 9,
              alignment: Alignment.bottomCenter,
              child: child,
            ),
            child: Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(color: AppColors.soonBg, shape: BoxShape.circle),
              child: const Center(child: AppIcon('pot', size: 20, color: AppColors.accent)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              names.isEmpty ? 'Cooking up ideas…' : 'Cooking up ideas with your ${names.join(', ')}…',
              style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: 12),
      for (var i = 0; i < 2; i++)
        FadeTransition(
          // The second card trails the first a little, so the pair reads as one wave.
          opacity: Tween(begin: 1.0, end: .45).animate(
            CurvedAnimation(parent: _pulse, curve: Interval(i * .15, 1, curve: Curves.easeInOut)),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(height: 168, color: AppColors.border.withValues(alpha: .6)),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [bar(180, 14), bar(240, 10), bar(120, 20)],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
    ];
  }

  Widget _errorCard() => AppCard(
    padding: const EdgeInsets.all(20),
    child: Column(
      children: [
        Container(
          width: 48,
          height: 48,
          // Offline is the user's network, not a fault: amber, not red.
          decoration: BoxDecoration(
            color: _offline ? AppColors.soonBg : AppColors.urgentBg,
            shape: BoxShape.circle,
          ),
          child: Center(
            child: AppIcon('alert', size: 22, color: _offline ? AppColors.soon : AppColors.urgent),
          ),
        ),
        const SizedBox(height: 12),
        Text(_offline ? "You're offline" : "Couldn't get recipes right now",
            style: AppText.titleS, textAlign: TextAlign.center),
        const SizedBox(height: 6),
        Text(
          _error!,
          textAlign: TextAlign.center,
          style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: 12),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: AppColors.accentSoft,
            foregroundColor: AppColors.accentDark,
          ),
          onPressed: _generate,
          child: const Text('Try again'),
        ),
      ],
    ),
  );

  Widget _card(Recipe r, int index) {
    final used = r.uses(_items);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: AppCard(
        child: InkWell(
          onTap: () => _open(r, index),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              RecipePhoto(r, index),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.title, style: AppText.titleS),
                    const SizedBox(height: 4),
                    Text(
                      [if (r.summary.isNotEmpty) r.summary, '${r.servings} servings'].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                    ),
                    if (used.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [for (final p in used.take(4)) UseChip(p)],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A food in the swipe row: picture, short name, days left; rust outline when picked.
class _FoodPill extends StatelessWidget {
  const _FoodPill(this.item, {required this.selected, required this.onTap});
  final PantryItem item;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: Material(
      color: selected ? const Color(0xFFFFF3EE) : AppColors.card,
      shape: StadiumBorder(
        side: BorderSide(color: selected ? AppColors.accent : AppColors.border, width: selected ? 1.5 : 1),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 14, 0),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              FoodIcon(item.category, size: 26, name: item.name),
              const SizedBox(width: 8),
              Text(shortName(item.name), style: AppText.labelM),
              const SizedBox(width: 6),
              Text(
                labelFor(item.daysLeft),
                style: AppText.labelS.copyWith(color: expiryColors(item.daysLeft).$1),
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                const AppIcon('check', size: 14, color: AppColors.accent),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

/// "Any time ▾": the current choice, which opens a short list.
class _OptionButton extends StatelessWidget {
  const _OptionButton({required this.icon, required this.label, required this.onTap});
  final String icon, label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.card,
    shape: const StadiumBorder(side: BorderSide(color: AppColors.border)),
    child: InkWell(
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.fromLTRB(12, 0, 10, 0),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppIcon(icon, size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 6),
            Text(label, style: AppText.labelM),
            const SizedBox(width: 4),
            const AppIcon('down', size: 14, color: AppColors.textSecondary),
          ],
        ),
      ),
    ),
  );
}
