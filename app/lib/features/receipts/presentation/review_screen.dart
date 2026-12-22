import 'package:flutter/material.dart';

import '../../pantry/domain/categories.dart';
import '../../pantry/domain/freshness.dart';
import '../../pantry/presentation/widgets/category_sheet.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../../onboarding/data/intro_flag.dart';
import '../domain/receipt.dart';
import '../data/speech_input.dart';
import 'widgets/voice_sheet.dart';

/// FR4: every scanned line can be checked and edited before anything is saved.
class ReviewScreen extends StatefulWidget {
  const ReviewScreen({
    super.key,
    required this.receipt,
    required this.shelfLife,
    required this.onSave,
    required this.onBack,
    this.match,
    this.speech,
  });
  final ScannedReceipt receipt;
  final Map<String, int> shelfLife;
  final Future<void> Function() onSave;
  final VoidCallback onBack;
  // Voice expiry input; both null hides the tip and the mic.
  final Future<List<ExpiryChange>> Function(
    String transcript,
    List<ReceiptLine> lines,
  )?
  match;
  final SpeechInput? speech;

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen> {
  bool _saving = false;
  String? _error;
  bool _tipClosed = false;
  int _voiceSet = 0; // dates set by voice, for the tip
  Set<String> _highlight = {};
  static const _voiceFlag = IntroFlag('voice_intro_seen');

  bool get _voice => widget.match != null && widget.speech != null;

  Future<void> _speak() async {
    final lines = _r.lines.where((l) => l.include && l.isFood).toList();
    final seen = await _voiceFlag.seen();
    if (!mounted) return;
    final changes = await showVoiceSheet(
      context,
      lines: lines,
      speech: widget.speech!,
      match: (t) => widget.match!(t, lines),
      introSeen: seen,
      onIntroSeen: _voiceFlag.markSeen,
    );
    if (changes == null || changes.isEmpty || !mounted) return;
    final before = {for (final l in _r.lines) l.id: (l.expiry, l.storage)};
    setState(() {
      for (final c in changes) {
        final l = _r.lines.firstWhere((l) => l.id == c.lineId);
        if (c.date != null) l.expiry = c.date;
        if (c.storage != null) l.storage = c.storage;
      }
      _highlight = {for (final c in changes) c.lineId!};
      _voiceSet += changes.where((c) => c.date != null).length;
    });
    final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    showUndo(
      messenger,
      message:
          '${changes.length} ${changes.length == 1 ? 'change' : 'changes'} applied',
      icon: 'check',
      onUndo: () => setState(() {
        for (final l in _r.lines) {
          final b = before[l.id];
          if (b != null) {
            l.expiry = b.$1;
            l.storage = b.$2;
          }
        }
        _highlight = {};
        _voiceSet -= changes.where((c) => c.date != null).length;
      }),
    );
  }

  ScannedReceipt get _r => widget.receipt;
  DateTime get _bought => _r.date ?? DateUtils.dateOnly(DateTime.now());

  String _expiryText(ReceiptLine l) {
    if (l.expiry != null) {
      return 'expires ${formatDate(l.expiry!).replaceFirst(RegExp(r' \d{4}$'), '')}';
    }
    final days = widget.shelfLife[l.category];
    if (days == null) return 'expiry estimated on save';
    if (days >= 180) return 'keeps for months';
    final d = _bought.add(Duration(days: days));
    return 'expires about ${formatDate(d).replaceFirst(RegExp(r' \d{4}$'), '')}';
  }

  Future<void> _edit(ReceiptLine l) async {
    final changed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LineSheet(line: l),
    );
    if (changed == true) setState(() {});
  }

  void _addLine() async {
    final l = ReceiptLine(
      name: '',
      quantity: 1,
      unitPrice: 0,
      category: 'other',
    );
    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _LineSheet(line: l, adding: true),
    );
    if (ok == true && l.name.trim().isNotEmpty) setState(() => _r.lines.add(l));
  }

  Future<void> _save() async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onSave();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error =
              "Couldn't save the receipt. Check your connection and try again.";
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final food = _r.lines.where((l) => l.isFood).toList();
    final other = _r.lines.where((l) => !l.isFood).toList();
    final included = _r.lines.where((l) => l.include).toList();
    final total = included.fold<double>(0, (s, l) => s + l.total);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              child: Row(
                children: [
                  CircleIconButton(
                    icon: 'back',
                    label: 'Back',
                    onPressed: widget.onBack,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Review items', style: AppText.titleM),
                        Text(
                          'Check each line, then add them',
                          style: AppText.bodyS.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(onPressed: _addLine, child: const Text('+ Add')),
                ],
              ),
            ),
            if (_voice && !_tipClosed) _tip(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x14000000),
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _r.store ?? 'Receipt',
                          textAlign: TextAlign.center,
                          style: AppText.titleS,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatDate(_bought)} · ${food.length} ${food.length == 1 ? 'item' : 'items'}',
                          textAlign: TextAlign.center,
                          style: AppText.bodyS.copyWith(
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const _Dashes(),
                        for (final l in food) _line(l),
                        if (other.isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            'Not added to your pantry',
                            style: AppText.labelS.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                          for (final l in other) _otherLine(l),
                        ],
                        const _Dashes(),
                        Row(
                          children: [
                            Expanded(
                              child: Text('Total', style: AppText.labelL),
                            ),
                            Text(formatRm(total), style: AppText.titleM),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      style: AppText.bodyS.copyWith(color: AppColors.urgent),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      // As the bottom bar, so the Undo message floats above it instead of covering it.
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.card,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _saving || included.isEmpty ? null : _save,
                  child: Text(
                    _saving
                        ? 'Saving…'
                        : 'Add ${included.length} ${included.length == 1 ? 'item' : 'items'} to pantry',
                  ),
                ),
              ),
              if (_voice) ...[
                const SizedBox(width: 12),
                Semantics(
                  label: 'Speak expiry dates',
                  button: true,
                  excludeSemantics: true,
                  child: Material(
                    color: AppColors.accentSoft,
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _saving ? null : _speak,
                      child: const SizedBox.square(
                        dimension: 52,
                        child: Center(
                          child: AppIcon(
                            'mic',
                            size: 24,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _tip() => Container(
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    padding: const EdgeInsets.only(left: 12),
    decoration: BoxDecoration(
      color: AppColors.accentSoft,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Row(
      children: [
        const AppIcon('mic', size: 18, color: AppColors.accent),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            _voiceSet > 0
                ? '$_voiceSet ${_voiceSet == 1 ? 'date' : 'dates'} set by voice · tap the mic to add more'
                : 'Tap the mic to say expiry dates',
            style: AppText.bodyM,
          ),
        ),
        IconButton(
          tooltip: 'Close tip',
          onPressed: () => setState(() => _tipClosed = true),
          icon: const AppIcon(
            'close',
            size: 16,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    ),
  );

  Widget _line(ReceiptLine l) {
    final where = l.storage == null
        ? ''
        : ' · ${const {'fridge': 'Fridge', 'freezer': 'Freezer', 'shelves': 'Shelf'}[l.storage]}';
    final meta =
        '${formatQty(l.quantity, l.unit)} · ${categoryLabel(l.category)}$where · ${_expiryText(l)}';
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            FoodIcon(l.category, name: l.name, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                l.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppText.bodyL.copyWith(
                  decoration: l.include ? null : TextDecoration.lineThrough,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(formatRm(l.total), style: AppText.labelL),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            const SizedBox(width: 30),
            Expanded(
              child: Text(
                meta,
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ),
            const AppIcon('down', size: 14, color: AppColors.textSecondary),
          ],
        ),
      ],
    );
    if (!l.needsReview) {
      final lit = _highlight.contains(l.id);
      return InkWell(
        onTap: () => _edit(l),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: lit ? AppColors.accentSoft : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
          ),
          child: body,
        ),
      );
    }
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.soonBg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(onTap: () => _edit(l), child: body),
          const SizedBox(height: 8),
          Text(
            "The quantity and price on this line don't add up to what was charged. Is it right?",
            style: AppText.bodyS.copyWith(color: AppColors.soon),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 44),
                  textStyle: AppText.labelM,
                  foregroundColor: AppColors.accent,
                  side: const BorderSide(color: AppColors.accent),
                ),
                onPressed: () => setState(() => l.needsReview = false),
                icon: const AppIcon('check', size: 16, color: AppColors.accent),
                label: const Text('Looks right'),
              ),
              TextButton(
                onPressed: () => _edit(l),
                child: const Text('Fix it'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _otherLine(ReceiptLine l) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            l.name,
            style: AppText.bodyM.copyWith(
              color: l.include ? AppColors.text : AppColors.textSecondary,
            ),
          ),
        ),
        TextButton(
          onPressed: () => setState(() => l.include = !l.include),
          child: Text(l.include ? 'Leave out' : 'Add anyway'),
        ),
      ],
    ),
  );
}

class _Dashes extends StatelessWidget {
  const _Dashes();

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: LayoutBuilder(
      builder: (_, c) => Row(
        children: [
          for (var i = 0; i < c.maxWidth ~/ 8; i++)
            Container(
              width: 4,
              height: 1,
              margin: const EdgeInsets.only(right: 4),
              color: AppColors.border,
            ),
        ],
      ),
    ),
  );
}

/// Edit one line: name, quantity, price, category and expiry. Pops true when saved.
class _LineSheet extends StatefulWidget {
  const _LineSheet({required this.line, this.adding = false});
  final ReceiptLine line;
  final bool adding;

  @override
  State<_LineSheet> createState() => _LineSheetState();
}

class _LineSheetState extends State<_LineSheet> {
  late final _name = TextEditingController(text: widget.line.name);
  late final _qty = TextEditingController(text: trimNum(widget.line.quantity));
  late final _qtyDecimals = qtyAcceptsDecimals(widget.line.unit, widget.line.quantity);
  late final _price = TextEditingController(
    text: widget.line.unitPrice == 0
        ? ''
        : widget.line.unitPrice.toStringAsFixed(2),
  );
  late String _category = widget.line.category;
  late DateTime? _expiry = widget.line.expiry;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _qty.dispose();
    _price.dispose();
    super.dispose();
  }

  void _done() {
    final name = _name.text.trim();
    final q = parseAmount(_qty.text),
        p = _price.text.trim().isEmpty ? 0.0 : parseAmount(_price.text);
    if (name.isEmpty || q == null || round2(q) <= 0 || p == null || p < 0) {
      setState(() => _error = 'Check the name, quantity and price.');
      return;
    }
    final l = widget.line;
    if (l.category != _category) l.unit = defaultUnit(_category);
    l
      ..name = name
      ..quantity = round2(q)
      ..unitPrice = round2(p)
      ..category = _category
      ..expiry = _expiry
      ..needsReview = false;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    const num = TextInputType.numberWithOptions(decimal: true);
    final label = AppText.labelM.copyWith(color: AppColors.textSecondary);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          16 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.adding ? 'Add a line' : 'Edit line',
                style: AppText.titleM,
              ),
              const SizedBox(height: 16),
              Text('Name', style: label),
              const SizedBox(height: 6),
              TextField(
                controller: _name,
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Quantity', style: label),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _qty,
                          keyboardType: quantityKeyboard(decimals: _qtyDecimals),
                          inputFormatters: quantityFormatters(decimals: _qtyDecimals),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Price each', style: label),
                        const SizedBox(height: 6),
                        TextField(
                          controller: _price,
                          keyboardType: num,
                          inputFormatters: amountFormatters,
                          decoration: const InputDecoration(prefixText: 'RM '),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text('Category', style: label),
              const SizedBox(height: 6),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  alignment: Alignment.centerLeft,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  side: const BorderSide(color: AppColors.fieldBorder),
                ),
                onPressed: () async {
                  final c = await showCategorySheet(
                    context,
                    selected: _category,
                  );
                  if (c != null) setState(() => _category = c);
                },
                child: Row(
                  children: [
                    FoodIcon(_category, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        categoryLabel(_category),
                        style: AppText.bodyL,
                      ),
                    ),
                    const AppIcon(
                      'down',
                      size: 16,
                      color: AppColors.textSecondary,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Text('Expiry date', style: label),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _expiry == null
                          ? 'Estimated from the category'
                          : formatDate(_expiry!),
                      style: AppText.bodyL,
                    ),
                  ),
                  if (_expiry != null)
                    TextButton(
                      onPressed: () => setState(() => _expiry = null),
                      child: const Text('Use estimate'),
                    ),
                  TextButton(
                    onPressed: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: _expiry ?? DateTime.now(),
                        firstDate: DateTime(2000),
                        lastDate: DateTime(2100),
                      );
                      if (d != null) setState(() => _expiry = d);
                    },
                    child: const Text('Enter date'),
                  ),
                ],
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: AppText.bodyS.copyWith(color: AppColors.urgent),
                ),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: _done,
                child: Text(widget.adding ? 'Add line' : 'Done'),
              ),
              if (!widget.adding)
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.urgent,
                  ),
                  onPressed: () {
                    widget.line.include = !widget.line.include;
                    Navigator.pop(context, true);
                  },
                  child: Text(
                    widget.line.include
                        ? "Don't add this line"
                        : 'Add this line back',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
