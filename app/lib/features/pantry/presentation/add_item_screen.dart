import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/categories.dart';
import '../domain/freshness.dart';
import '../domain/pantry_item.dart';
import '../data/pantry_repository.dart';
import 'widgets/category_sheet.dart';
import 'widgets/storage_chips.dart';


// Opens on the date already chosen, so a wrong pick is one tap from fixed.
Future<DateTime?> Function(BuildContext) _pickFrom(DateTime? current) => (c) => showDatePicker(
  context: c,
  initialDate: current ?? DateTime.now(),
  firstDate: DateTime(2000),
  lastDate: DateTime(2100),
);

const _nameError = 'Give it a name so we can remind you before it expires.';

/// Which field a validation message belongs to, so it shows right under that field.
enum _Field { name, qty, price, date, other }

/// Pops `true` after a successful save.
class AddItemScreen extends StatefulWidget {
  const AddItemScreen({super.key, required this.repo, this.item, this.pickDate});
  final PantryRepository repo;
  /// Set to edit this item with the same form; saving then changes only what was changed.
  final PantryItem? item;
  final Future<DateTime?> Function(BuildContext)? pickDate; // injectable for tests

  @override
  State<AddItemScreen> createState() => _AddItemScreenState();
}

class _AddItemScreenState extends State<AddItemScreen> {
  final _name = TextEditingController();
  final _qty = TextEditingController(text: '1');
  final _price = TextEditingController();
  Map<String, int> _shelf = {};
  String _category = 'other';
  String _unit = 'pcs';
  Storage _storage = Storage.fridge;
  // Once the user picks one themselves, the name stops overriding it.
  bool _pickedCategory = false, _pickedStorage = false, _pickedUnit = false;
  bool _estimate = true;
  DateTime? _printed;
  String? _error;
  _Field? _errorAt;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    widget.repo
        .shelfLifeDays()
        .then((m) {
          if (mounted) setState(() => _shelf = m);
        })
        .catchError((_) {}); // without shelf lives, the user enters the date
    final i = widget.item;
    if (i != null) {
      _name.text = i.name;
      _category = i.category;
      _storage = i.storage;
      _unit = i.unit;
      _qty.text = trimNum(i.quantity);
      _price.text = i.unitPrice.toStringAsFixed(2);
      _estimate = false;
      _printed = i.expiryDate;
      // What the item already has was chosen: typing its name must not change them.
      _pickedCategory = _pickedStorage = _pickedUnit = true;
    }
    _name.addListener(_suggest);
    _name.addListener(() => _clearError(_Field.name));
    _qty.addListener(() => _clearError(_Field.qty));
    _price.addListener(() => _clearError(_Field.price));
  }

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  // Shelf lives loaded but none for this category: the user must enter the date.
  bool get _noEstimate => _shelf.isNotEmpty && _shelf[_category] == null;

  void _suggest() {
    if (_pickedCategory) return;
    final c = suggestCategory(_name.text) ?? 'other';
    if (c != _category) setState(() => _setCategory(c));
  }

  // Typing in a field takes back the message that was about it.
  void _clearError(_Field f) {
    if (_errorAt == f && _error != null) {
      setState(() {
        _error = null;
        _errorAt = null;
      });
    }
  }

  void _setCategory(String c) {
    _category = c;
    if (!_pickedStorage) _storage = Storage.values.byName(defaultStorage(c));
    if (!_pickedUnit) _unit = defaultUnit(c);
    _fitQtyToUnit();
  }

  Future<void> _chooseCategory() async {
    final c = await showCategorySheet(context, selected: _category);
    if (c == null || !mounted) return;
    setState(() {
      _pickedCategory = true;
      _setCategory(c);
    });
  }

  Future<void> _chooseUnit() async {
    final u = await showModalBottomSheet<String>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Unit', style: AppText.titleM),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final u in units)
                    SelectChip(label: u, selected: u == _unit, onTap: () => Navigator.pop(c, u)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    if (u != null && mounted) {
      setState(() {
        _unit = u;
        _pickedUnit = true;
        _fitQtyToUnit();
      });
    }
  }

  bool get _decimals => qtyAcceptsDecimals(_unit, widget.item?.unit == _unit ? widget.item!.quantity : 0);

  void _step(int dir) {
    final u = qtyStep(_unit);
    final v = parseAmount(_qty.text) ?? 0;
    setState(() => _qty.text = trimNum(round2((v + dir * u.step).clamp(u.min, 9999))));
  }

  // Counted units are whole numbers: a fraction typed for kg becomes the nearest whole count.
  void _fitQtyToUnit() {
    if (qtyAcceptsDecimals(_unit)) return;
    final v = parseAmount(_qty.text);
    if (v != null && v != v.roundToDouble() || (v ?? 1) < 1) {
      _qty.text = trimNum(((v ?? 1).roundToDouble()).clamp(1, 9999));
    }
  }

  Future<void> _pick() async {
    final d = await (widget.pickDate ?? _pickFrom(_printed))(context);
    if (d != null && mounted) {
      setState(() {
        _printed = d;
        _estimate = false;
      });
    }
  }

  Future<void> _save() async {
    final name = _name.text.trim();
    final rawQty = parseAmount(_qty.text);
    final qty = rawQty == null ? null : round2(rawQty);
    final rawPrice = _price.text.trim().isEmpty ? 0.0 : parseAmount(_price.text);
    final price = rawPrice == null ? null : round2(rawPrice);
    String? err;
    _Field? at;
    if (name.isEmpty) {
      err = _nameError;
      at = _Field.name;
    } else if (name.length > 120) {
      err = 'Keep the name under 120 characters.';
      at = _Field.name;
    } else if (qty == null || qty <= 0) {
      err = 'Enter a quantity above 0.';
      at = _Field.qty;
    } else if (price == null || price < 0) {
      err = 'Enter a price of 0 or more.';
      at = _Field.price;
    } else if (_estimate ? _noEstimate : _printed == null) {
      err = 'Add the date printed on the pack.';
      at = _Field.date;
    }
    if (err != null) {
      setState(() {
        _error = err;
        _errorAt = at;
      });
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
      _errorAt = null;
    });
    try {
      final i = widget.item;
      if (i != null) {
        // Only changed fields: an unchanged quantity must not touch purchased_qty.
        await widget.repo.update(
          i.id,
          name: name != i.name ? name : null,
          category: _category != i.category ? _category : null,
          unit: _unit != i.unit ? _unit : null,
          storage: _storage != i.storage ? _storage : null,
          quantity: qty != i.quantity ? qty : null,
          unitPrice: price != i.unitPrice ? price : null,
          expiryDate: _printed != i.expiryDate ? _printed : null,
        );
        if (mounted) Navigator.pop(context, true);
        return;
      }
      await widget.repo.add(
        name: name,
        category: _category,
        storage: _storage,
        quantity: qty!, // already rounded to numeric(10,2)
        unit: _unit,
        unitPrice: price!,
        expiryDate: _estimate ? null : _printed,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = widget.item == null ? "Couldn't add it. Try again." : "Couldn't save. Try again.";
          _errorAt = _Field.other;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final nameErr = _errorAt == _Field.name;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(title: widget.item == null ? 'Add item' : 'Edit item', close: true),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  _nameRow(nameErr),
                  if (nameErr) _errorLine(_error!),
                  _gap(),
                  _label('Category'),
                  _categoryField(),
                  _gap(),
                  _label('Stored in'),
                  StorageChips(
                    selected: _storage,
                    onChanged: (s) => setState(() {
                      _storage = s;
                      _pickedStorage = true;
                    }),
                  ),
                  _gap(),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 8, child: _qtyField()),
                      const SizedBox(width: 10),
                      Expanded(flex: 4, child: _priceField()),
                    ],
                  ),
                  _gap(),
                  _label('Expiry date'),
                  _expiryCard(),
                  if (_errorAt == _Field.date || _errorAt == _Field.other) _errorLine(_error!),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
              decoration: const BoxDecoration(
                color: AppColors.card,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(widget.item == null ? 'Add to pantry' : 'Save'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gap() => const SizedBox(height: 18);

  Widget _label(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(s, style: AppText.labelM.copyWith(color: AppColors.textSecondary)),
  );

  Widget _errorLine(String s) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 1),
          child: AppIcon('alert', size: 14, color: AppColors.urgent),
        ),
        const SizedBox(width: 6),
        Expanded(child: Text(s, style: AppText.bodyS.copyWith(color: AppColors.urgent))),
      ],
    ),
  );

  Widget _box({required Widget child, Color border = AppColors.fieldBorder, double width = 1}) =>
      Container(
        height: 52,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border, width: width),
        ),
        child: child,
      );

  Widget _nameRow(bool error) => Row(
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      // Shows the category's icon only; the Category field below is the one place to change it.
      ExcludeSemantics(
        child: _box(child: SizedBox(width: 50, child: Center(child: FoodIcon(_category)))),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _label('Item name'),
            TextField(
              controller: _name,
              textCapitalization: TextCapitalization.sentences,
              style: AppText.bodyL,
              decoration: InputDecoration(
                hintText: 'e.g. Gardenia Bread 400g',
                enabledBorder: error
                    ? OutlineInputBorder(
                        borderRadius: BorderRadius.circular(16),
                        borderSide: const BorderSide(color: AppColors.urgent, width: 1.5),
                      )
                    : null,
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _categoryField() => Semantics(
    label: 'Category, ${categoryLabel(_category)}',
    button: true,
    excludeSemantics: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: _chooseCategory,
      child: _box(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(
            children: [
              FoodIcon(_category, size: 22),
              const SizedBox(width: 10),
              Text(categoryLabel(_category), style: AppText.bodyL),
              if (!_pickedCategory && _category != 'other') ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text('Suggested', style: AppText.labelS.copyWith(color: AppColors.accent)),
                ),
              ],
              const Spacer(),
              const AppIcon('down', size: 18, color: AppColors.textSecondary),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _round(String icon, String tip, VoidCallback onTap) => IconButton(
    tooltip: tip,
    constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
    style: IconButton.styleFrom(backgroundColor: AppColors.accentSoft),
    onPressed: onTap,
    icon: AppIcon(icon, size: 16, color: AppColors.accent),
  );

  Widget _qtyField() {
    final bad = _errorAt == _Field.qty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Quantity'),
        _box(
          border: bad ? AppColors.urgent : AppColors.fieldBorder,
          width: bad ? 1.5 : 1,
          child: Row(
            children: [
              const SizedBox(width: 6),
              _round('minus', 'Less', () => _step(-1)),
              // Number and unit each have a fixed-size box: the number stays centred in its slot,
              // the unit reads from the left of its pill and the chevron is pinned to the right.
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: 34,
                      child: TextField(
                        controller: _qty,
                        keyboardType: quantityKeyboard(decimals: _decimals),
                        inputFormatters: quantityFormatters(decimals: _decimals),
                        textAlign: TextAlign.center,
                        style: AppText.labelL,
                        decoration: const InputDecoration(
                          isDense: true,
                          filled: false,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: SizedBox(
                        width: 68,
                        child: Semantics(
                          button: true,
                          label: 'Unit, $_unit',
                          excludeSemantics: true,
                          // Its own Material, so the fill shows above the white box and the ripple too.
                          child: Material(
                            color: AppColors.bg,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                              side: const BorderSide(color: AppColors.border),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: InkWell(
                              onTap: _chooseUnit,
                              child: Container(
                              height: 32,
                              padding: const EdgeInsets.only(left: 8, right: 6),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _unit,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.labelM,
                                    ),
                                  ),
                                  const AppIcon('down', size: 12, color: AppColors.textSecondary),
                                ],
                              ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              _round('plus', 'More', () => _step(1)),
              const SizedBox(width: 6),
            ],
          ),
        ),
        if (bad) _errorLine(_error!),
      ],
    );
  }

  Widget _priceField() {
    final bad = _errorAt == _Field.price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label('Price paid'),
        TextField(
          controller: _price,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: amountFormatters,
          style: AppText.bodyL,
          decoration: InputDecoration(
            hintText: '0.00',
            // Always visible, unlike prefixText, so an empty field still reads as ringgit.
            prefixIcon: Padding(
              padding: const EdgeInsets.only(left: 16, right: 6),
              child: Text('RM', style: AppText.bodyL.copyWith(color: AppColors.textSecondary)),
            ),
            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
            enabledBorder: bad
                ? OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: const BorderSide(color: AppColors.urgent, width: 1.5),
                  )
                : null,
          ),
        ),
        if (bad) _errorLine(_error!),
      ],
    );
  }

  Widget _expiryCard() {
    final days = _shelf[_category];
    final today = DateUtils.dateOnly(DateTime.now());
    final String title, sub, ask, action;
    final bool tag;
    int? left; // days until the date, when there is one
    if (!_estimate && _printed != null) {
      left = DateUtils.dateOnly(_printed!).difference(today).inDays;
      title = formatDate(_printed!);
      final kept = widget.item != null && _printed == widget.item!.expiryDate;
      sub = kept && widget.item!.estimated ? 'Estimated when added' : 'From the pack';
      ask = 'Not sure of the date?';
      action = 'Use estimate';
      tag = false;
    } else if (!_noEstimate) {
      left = days;
      title = days == null ? 'Estimated when you save' : formatDate(today.add(Duration(days: days)));
      sub = days == null
          ? 'From how long this kind of food usually keeps'
          : 'Usual for ${categoryLabel(_category).toLowerCase()} items';
      ask = 'Have the printed date?';
      action = 'Enter date';
      tag = true;
    } else {
      title = 'Add a date';
      sub = "We don't have an estimate for this one";
      ask = 'Printed on the pack?';
      action = 'Enter date';
      tag = false;
    }
    return AppCard(
      // The whole card reopens the picker; the ripple sits above the card's fill.
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: _pick,
          child: Padding(
            padding: EdgeInsets.fromLTRB(14, 14, 14, widget.item == null ? 4 : 14),
            child: Column(
              children: [
                Row(
                  children: [
                    _daysTile(left),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: AppText.titleM),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              if (tag) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentSoft,
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    'Estimated',
                                    style: AppText.labelS.copyWith(color: AppColors.accent),
                                  ),
                                ),
                                const SizedBox(width: 6),
                              ],
                              Flexible(
                                child: Text(
                                  sub,
                                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    const AppIcon('edit', size: 16, color: AppColors.textSecondary),
                  ],
                ),
                // Editing: the card itself changes the date; "use estimate" only applies to new items.
                if (widget.item == null) ...[
                const SizedBox(height: 12),
                const Divider(height: 1, color: AppColors.border),
                Row(
                  children: [
                    Expanded(child: Text(ask, style: AppText.bodyS)),
                    TextButton(
                      onPressed: action == 'Use estimate'
                          ? () => setState(() {
                              _estimate = true;
                              _printed = null;
                            })
                          : _pick,
                      child: Text(action),
                    ),
                  ],
                ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The countdown you can't miss: the days left, coloured like the pantry's expiry pills
  /// (red 1 day or less, amber up to 5, green after). A clock when there's no date yet.
  Widget _daysTile(int? d) {
    final (fg, bg) = d == null
        ? (AppColors.text, AppColors.bg)
        : d <= 1
        ? (AppColors.urgent, AppColors.urgentBg)
        : d <= 5
        ? (AppColors.soon, AppColors.soonBg)
        : (AppColors.fresh, AppColors.freshBg);
    final (big, small) = switch (d) {
      null => ('', ''),
      0 => ('0', 'today'),
      < 0 => ('${-d}', d == -1 ? 'day ago' : 'days ago'),
      1 => ('1', 'day'),
      _ => ('$d', 'days'),
    };
    return Semantics(
      label: d == null ? null : '$big $small',
      excludeSemantics: d != null,
      child: Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
        child: d == null
            ? const Center(child: AppIcon('clock', size: 22))
            : Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(big, style: AppText.titleL.copyWith(color: fg, height: 1)),
                  ),
                  const SizedBox(height: 2),
                  Text(small, style: AppText.labelS.copyWith(color: fg)),
                ],
              ),
      ),
    );
  }
}
