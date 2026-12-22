import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../pantry/domain/freshness.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/icons.dart';
import '../../domain/receipt.dart';
import '../../data/speech_input.dart';

const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
const _storageLabel = {'fridge': 'Fridge', 'freezer': 'Freezer', 'shelves': 'Shelf'};

/// Voice expiry input for a scanned receipt. Returns the accepted changes, each with a line id,
/// or null if the user closed the sheet or chose to set dates by hand.
Future<List<ExpiryChange>?> showVoiceSheet(
  BuildContext context, {
  required List<ReceiptLine> lines,
  required SpeechInput speech,
  required Future<List<ExpiryChange>> Function(String transcript) match,
  required bool introSeen,
  required VoidCallback onIntroSeen,
}) => showModalBottomSheet<List<ExpiryChange>>(
  context: context,
  isScrollControlled: true,
  isDismissible: false,
  builder: (_) => _VoiceSheet(
    lines: lines,
    speech: speech,
    match: match,
    introSeen: introSeen,
    onIntroSeen: onIntroSeen,
  ),
);

enum _Stage { intro, listening, matching, review, nothing }

class _VoiceSheet extends StatefulWidget {
  const _VoiceSheet({
    required this.lines,
    required this.speech,
    required this.match,
    required this.introSeen,
    required this.onIntroSeen,
  });
  final List<ReceiptLine> lines;
  final SpeechInput speech;
  final Future<List<ExpiryChange>> Function(String) match;
  final bool introSeen;
  final VoidCallback onIntroSeen;

  @override
  State<_VoiceSheet> createState() => _VoiceSheetState();
}

class _VoiceSheetState extends State<_VoiceSheet> {
  late _Stage _stage = widget.introSeen ? _Stage.listening : _Stage.intro;
  bool _ready = false;
  String _before = ''; // words from earlier rounds ("Speak again" adds to them)
  // iPhones end listening on their own after a short pause, so one round is several sessions.
  String _heard = ''; // this round's finished sessions
  String _seg = ''; // the current session, partial until done
  int _segId = 0;
  Timer? _quiet; // runs out after 5 s with no new words: the user is done
  bool _stopping = false;
  final _levels = List<double>.filled(15, 0, growable: true); // newest last, 0..1
  double _lo = double.infinity, _hi = double.negativeInfinity;
  bool _finishing = false;
  String? _problem; // why nothing could be matched
  List<ExpiryChange> _changes = [];

  String get _words => [_heard, _seg].where((s) => s.trim().isNotEmpty).join(' ');
  String get _transcript => [_before, _words].where((s) => s.trim().isNotEmpty).join(', ');
  DateTime get _today => DateUtils.dateOnly(DateTime.now());

  @override
  void initState() {
    super.initState();
    if (_stage == _Stage.listening) _listen();
  }

  @override
  void dispose() {
    _quiet?.cancel();
    widget.speech.stop();
    super.dispose();
  }

  Future<void> _allow() async {
    widget.onIntroSeen();
    setState(() => _stage = _Stage.listening);
    await _listen();
  }

  Future<void> _listen() async {
    if (!_ready) {
      _ready = await widget.speech.init();
      if (!_ready) {
        if (mounted) {
          setState(() {
            _problem = 'The microphone is off for Simpan. Turn it on in Settings, or set the dates by hand.';
            _stage = _Stage.nothing;
          });
        }
        return;
      }
    }
    _finishing = false;
    _stopping = false;
    _heard = '';
    _heardMore();
    await _session();
  }

  void _heardMore() {
    _quiet?.cancel();
    _quiet = Timer(const Duration(seconds: 5), _stop);
  }

  Future<void> _session() async {
    final id = ++_segId;
    _seg = '';
    await widget.speech.listen(
      onWords: (w, done) {
        if (!mounted || id != _segId) return;
        if (w.trim().isNotEmpty && w != _seg) _heardMore();
        setState(() => _seg = w);
      },
      onDone: () => _sessionEnded(id),
      onLevel: (l) {
        if (!mounted) return;
        // Android sends about -2..10 dB, iOS about -60..0 dBFS: scale to what this phone has sent.
        _lo = math.min(_lo, l);
        _hi = math.max(_hi, l);
        final v = ((l - _lo) / math.max(_hi - _lo, 8)).clamp(0.0, 1.0);
        setState(() => _levels
          ..removeAt(0)
          ..add(v));
      },
    );
  }

  // The phone stopped listening: carry on after a breath, end after Stop or 5 quiet seconds.
  void _sessionEnded(int id) {
    if (!mounted || id != _segId || _stage != _Stage.listening) return;
    _heard = _words;
    _seg = '';
    if (_stopping || !(_quiet?.isActive ?? false)) {
      _finish();
    } else {
      _session();
    }
  }

  Future<void> _stop() async {
    if (_stopping) return;
    _stopping = true;
    _quiet?.cancel();
    await widget.speech.stop();
    // Some phones send no final result after stop(); go on with what was heard.
    Timer(const Duration(milliseconds: 800), _finish);
  }

  Future<void> _finish() async {
    if (_finishing || !mounted || _stage != _Stage.listening) return;
    _finishing = true;
    _quiet?.cancel();
    _segId++; // ignore anything a session still sends
    final text = _transcript.trim();
    if (_words.trim().isEmpty) {
      setState(() {
        _problem = "We didn't hear anything. Say the item, then when it expires, like “milk Friday”.";
        _stage = _Stage.nothing;
      });
      return;
    }
    setState(() => _stage = _Stage.matching);
    try {
      final found = await widget.match(text);
      if (!mounted) return;
      for (final c in found) {
        // A date that has passed needs the user's word before it is used.
        if (c.date != null && c.date!.isBefore(_today)) c.accepted = false;
        if (c.lineId == null) c.accepted = false;
      }
      setState(() {
        if (found.isEmpty) {
          // Drop words that gave nothing, so the next try isn't mixed with them.
          _problem = 'We heard “$_words”, but no date. Say the item, then when it expires, like “milk Friday”.';
          _stage = _Stage.nothing;
        } else {
          _changes = found;
          _before = text;
          _stage = _Stage.review;
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _before = text;
        _problem = '$e Your words are kept: “$text”.';
        _stage = _Stage.nothing;
      });
    }
  }

  void _again() {
    setState(() => _stage = _Stage.listening);
    _listen();
  }

  ReceiptLine? _line(String? id) => widget.lines.where((l) => l.id == id).firstOrNull;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: AnimatedSize(
        duration: const Duration(milliseconds: 200),
        alignment: Alignment.bottomCenter,
        child: switch (_stage) {
          _Stage.intro => _intro(),
          _Stage.listening || _Stage.matching => _listening(),
          _Stage.review => _review(),
          _Stage.nothing => _nothing(),
        },
      ),
    ),
  );

  Widget _header(String title) => Row(
    children: [
      Expanded(child: Text(title, style: AppText.titleM)),
      Semantics(
        label: 'Close',
        button: true,
        excludeSemantics: true,
        child: Material(
          color: AppColors.card,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () => Navigator.pop(context),
            child: const SizedBox.square(dimension: 36, child: Center(child: AppIcon('close', size: 18))),
          ),
        ),
      ),
    ],
  );

  Widget _tile(String icon, Color fg, Color bg) => Container(
    width: 56,
    height: 56,
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(16)),
    child: Center(child: AppIcon(icon, size: 28, color: fg)),
  );

  Widget _intro() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _tile('mic', AppColors.accent, AppColors.accentSoft),
      const SizedBox(height: 16),
      Text('Say your expiry dates', style: AppText.titleL),
      const SizedBox(height: 8),
      Text(
        'Read the dates off your packs, like “milk Friday, eggs three weeks”. '
        'Simpan matches each one to an item on this receipt.',
        style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
      ),
      const SizedBox(height: 16),
      Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const AppIcon('check', size: 16, color: AppColors.textSecondary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'The recording stays on your phone. Only the words are sent, to match them to your items.',
                style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(onPressed: _allow, child: const Text('Allow microphone')),
      Center(
        child: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Set dates by hand instead'),
        ),
      ),
    ],
  );

  Widget _listening() {
    final matching = _stage == _Stage.matching;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _header('Speak expiry dates'),
        const SizedBox(height: 12),
        Semantics(
          liveRegion: true,
          child: Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Text(
                matching ? 'Matching to your ${widget.lines.length} items…' : 'Listening…',
                style: AppText.labelM.copyWith(color: AppColors.accent),
              ),
            ],
          ),
        ),
        SizedBox(height: 72, child: Center(child: _Wave(levels: matching ? null : _levels))),
        Text(
          _words.isEmpty ? 'Say the item, then when it expires' : '“$_words”',
          style: AppText.titleM.copyWith(
            color: _words.isEmpty ? AppColors.textSecondary : AppColors.text,
          ),
        ),
        const SizedBox(height: 16),
        if (!matching) ...[
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Try saying', style: AppText.labelS),
                const SizedBox(height: 4),
                Text(
                  'milk Friday · eggs three weeks · beans March 2028',
                  style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(onPressed: _stop, child: const Text('Stop')),
        ],
      ],
    );
  }

  Widget _nothing() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _tile('alert', AppColors.soon, AppColors.soonBg),
      const SizedBox(height: 16),
      Text('No dates heard', style: AppText.titleL),
      const SizedBox(height: 8),
      Text(_problem ?? '', style: AppText.bodyL.copyWith(color: AppColors.textSecondary)),
      const SizedBox(height: 20),
      FilledButton(onPressed: _again, child: const Text('Try again')),
      Center(
        child: TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Set dates by hand'),
        ),
      ),
    ],
  );

  Widget _review() {
    final ok = _changes.where((c) => c.lineId != null && !_needsLook(c)).toList();
    final look = _changes.where(_needsLook).toList();
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .85),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _header('Review changes'),
          const SizedBox(height: 8),
          if (_words.isNotEmpty) ...[
            Text('From “$_words”', style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
          ],
          Flexible(
            child: ListView(
              shrinkWrap: true,
              children: [
                if (ok.isNotEmpty)
                  Container(
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      children: [
                        for (final (i, c) in ok.indexed) _row(c, divider: i < ok.length - 1),
                      ],
                    ),
                  ),
                if (look.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text('Needs a look', style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
                  for (final c in look) _issue(c),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(foregroundColor: AppColors.accent),
                  onPressed: _again,
                  icon: const AppIcon('mic', size: 18, color: AppColors.accent),
                  label: const Text('Speak again'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton(
                  onPressed: _accepted.isEmpty ? null : () => Navigator.pop(context, _accepted),
                  child: Text('Apply ${_accepted.length}'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<ExpiryChange> get _accepted =>
      _changes.where((c) => c.accepted && c.lineId != null).toList();

  // Unresolved: no line yet, or a passed date not yet confirmed.
  bool _needsLook(ExpiryChange c) =>
      c.lineId == null || (!c.accepted && c.date != null && c.date!.isBefore(_today));

  String _value(ExpiryChange c) {
    final d = c.date;
    final date = d == null ? null : '${_days[d.weekday - 1]}, ${formatDate(d)}';
    final store = c.storage == null ? null : _storageLabel[c.storage];
    return [?store, ?date ?? (store != null ? 'date still estimated' : null)].join(' · ');
  }

  String _meta(ExpiryChange c) => [
    if (c.date != null) 'Date from the pack' else 'Storage changed',
    if (c.saidTwice) 'said twice, using the last',
  ].join(' · ');

  Widget _check(ExpiryChange c) => Semantics(
    checked: c.accepted,
    label: 'Apply this change',
    child: InkWell(
      onTap: () => setState(() => c.accepted = !c.accepted),
      child: SizedBox.square(
        dimension: 44,
        child: Center(
          child: Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: c.accepted ? AppColors.accent : AppColors.card,
              borderRadius: BorderRadius.circular(6),
              border: c.accepted ? null : Border.all(color: AppColors.fieldBorder, width: 1.5),
            ),
            child: c.accepted
                ? const Center(child: AppIcon('check', size: 14, color: AppColors.onBrand))
                : null,
          ),
        ),
      ),
    ),
  );

  Widget _row(ExpiryChange c, {required bool divider}) => Container(
    padding: const EdgeInsets.fromLTRB(2, 6, 12, 6),
    decoration: BoxDecoration(
      border: divider ? const Border(bottom: BorderSide(color: AppColors.border)) : null,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _check(c),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(_line(c.lineId)?.name ?? c.heard, style: AppText.labelL),
                const SizedBox(height: 2),
                Text(_value(c), style: AppText.bodyM),
                Text(_meta(c), style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Widget _issue(ExpiryChange c) {
    final passed = c.lineId != null;
    final title = passed ? _line(c.lineId)!.name : '“${c.heard}”';
    final why = passed
        ? 'This date has already passed'
        : c.candidates.length > 1
        ? 'Matches ${c.candidates.length} items. Which one?'
        : 'Not on this receipt';
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: passed ? AppColors.soonBg : AppColors.card,
        borderRadius: BorderRadius.circular(16),
        border: passed ? null : Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppText.labelL),
          const SizedBox(height: 2),
          Text(_value(c), style: AppText.bodyM),
          Text(why, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (passed) ...[
                _choice(
                  onPressed: () => setState(() => c.accepted = true),
                  child: const Text('Keep date'),
                ),
                _choice(onPressed: () => _pickDate(c), child: const Text('Change')),
              ] else if (c.candidates.length > 1)
                for (final id in c.candidates)
                  if (_line(id) != null)
                    _choice(
                      onPressed: () => setState(() {
                        c.lineId = id;
                        c.accepted = c.date == null || !c.date!.isBefore(_today);
                      }),
                      child: Text(_line(id)!.name),
                    )
                  else
                    const SizedBox.shrink()
              else
                _choice(onPressed: () => _chooseLine(c), child: const Text('Choose item')),
            ],
          ),
        ],
      ),
    );
  }

  // Outlined so the fixes read as buttons, not plain text.
  Widget _choice({required VoidCallback onPressed, required Widget child}) => OutlinedButton(
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.accent,
      side: const BorderSide(color: AppColors.accent),
      visualDensity: VisualDensity.compact,
    ),
    onPressed: onPressed,
    child: child,
  );

  Future<void> _pickDate(ExpiryChange c) async {
    final d = await showDatePicker(
      context: context,
      initialDate: _today,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (d != null) {
      setState(() {
        c.date = d;
        c.accepted = true;
      });
    }
  }

  Future<void> _chooseLine(ExpiryChange c) async {
    final id = await showDialog<String>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('Which item is “${c.heard}”?'),
        children: [
          for (final l in widget.lines)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, l.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(l.name, style: AppText.bodyL),
              ),
            ),
        ],
      ),
    );
    if (id != null) {
      setState(() {
        c.lineId = id;
        c.accepted = c.date == null || !c.date!.isBefore(_today);
      });
    }
  }
}

/// Sound bars: the last few mic levels scrolling right to left, flat while matching ([levels] null).
class _Wave extends StatelessWidget {
  const _Wave({required this.levels});
  final List<double>? levels;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (var i = 0; i < 15; i++)
        AnimatedContainer(
          duration: const Duration(milliseconds: 80),
          width: 4,
          height: levels == null ? 6 : math.max(6, 56 * levels![i]),
          margin: const EdgeInsets.symmetric(horizontal: 2.5),
          decoration: BoxDecoration(
            color: levels == null ? AppColors.border : AppColors.accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
    ],
  );
}
