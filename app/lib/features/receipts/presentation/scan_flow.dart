import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../../pantry/presentation/add_item_screen.dart';
import '../../pantry/domain/freshness.dart';
import '../../pantry/data/pantry_repository.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../domain/receipt.dart';
import '../data/receipt_queue.dart';
import '../data/receipt_repository.dart';
import 'review_screen.dart';
import 'widgets/capture_screen.dart';
import '../data/speech_input.dart';

typedef PickPhoto = Future<Uint8List?> Function(ImageSource source);

Future<Uint8List?> _pickWithPicker(ImageSource source) async {
  // ~2000px and q85 keeps receipts sharp and well under the API's 8 MB limit.
  final f = await ImagePicker().pickImage(source: source, maxWidth: 2000, imageQuality: 85);
  return f?.readAsBytes();
}

enum _Stage { capture, confirm, reading, waiting, review, saved }

/// Scan a receipt, review the lines, save: FR1, FR2, FR4, FR5. Pops `true` once something was saved.
class ScanFlow extends StatefulWidget {
  const ScanFlow({
    super.key,
    required this.receipts,
    required this.pantry,
    this.pick,
    this.speech,
    this.queue,
    this.queuedId,
    this.onPlanMeals,
  });
  final VoidCallback? onPlanMeals; // after saving: go cook with what expires soon
  final ReceiptRepository receipts;
  final PantryRepository pantry;
  final PickPhoto? pick; // null = the real camera and gallery; tests and previews pass their own
  final ReceiptQueue? queue; // keeps photos taken with no signal
  final String? queuedId; // start by reading this kept photo instead of taking one
  final SpeechInput? speech; // null = the phone's own speech recogniser

  @override
  State<ScanFlow> createState() => _ScanFlowState();
}

class _ScanFlowState extends State<ScanFlow> {
  _Stage _stage = _Stage.capture;
  ScannedReceipt? _receipt;
  ReceiptError? _error; // set when reading failed, on the step it failed
  Map<String, int> _shelf = {};
  Uint8List? _photo; // only in memory, and only until it has been read (NFR8)
  ScanStep? _done; // the last step the server confirmed
  int _run = 0; // bumped on Cancel, so a late answer from a cancelled read is ignored
  bool _saved = false;
  late final SpeechInput _speech = widget.speech ?? DeviceSpeechInput();

  @override
  void initState() {
    super.initState();
    widget.pantry.shelfLifeDays().then((m) {
      if (mounted) setState(() => _shelf = m);
    }).catchError((_) {});
    final id = widget.queuedId;
    if (id != null) {
      _stage = _Stage.reading;
      widget.queue!.read(id).then((bytes) {
        _photo = bytes;
        _read(bytes, fromQueue: id);
      });
    }
  }

  PickPhoto get _pick => widget.pick ?? _pickWithPicker;

  // Every photo, from the camera or the gallery, is checked on the confirm screen first.
  void _confirm(Uint8List bytes) => setState(() {
    _photo = bytes;
    _stage = _Stage.confirm;
  });

  Future<void> _gallery() async {
    final bytes = await _pick(ImageSource.gallery);
    if (bytes != null && mounted) _confirm(bytes);
  }

  Future<void> _read(Uint8List bytes, {String? fromQueue}) async {
    final run = ++_run;
    setState(() {
      _stage = _Stage.reading;
      _done = null;
      _error = null;
    });
    try {
      final r = await widget.receipts.scan(bytes, onStep: (s) {
        if (mounted && run == _run) setState(() => _done = s);
      });
      // Read: the photo has done its job and is deleted (NFR8).
      if (fromQueue != null) await widget.queue!.remove(fromQueue);
      if (!mounted || run != _run) return;
      setState(() {
        _receipt = r;
        _photo = null;
        _stage = _Stage.review;
      });
    } on ReceiptError catch (e) {
      if (!mounted || run != _run) return;
      if (e.offline && widget.queue != null) {
        if (fromQueue == null) await widget.queue!.add(bytes);
        if (mounted) setState(() => _stage = _Stage.waiting);
      } else {
        setState(() => _error = e);
      }
    } catch (_) {
      if (mounted && run == _run) {
        setState(() => _error = ReceiptError('Something went wrong reading the receipt.',
            step: _done == null ? ScanStep.sent : ScanStep.values[(_done!.index + 1).clamp(0, 2)]));
      }
    }
  }

  Future<void> _cancel() async {
    final stop = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Stop reading this receipt?'),
        content: const Text("The photo won't be saved."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep reading')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (stop == true && mounted && _stage == _Stage.reading) {
      _run++; // whatever the server sends back now is thrown away
      _restart();
    }
  }

  Future<void> _manual() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => AddItemScreen(repo: widget.pantry)),
    );
    if (added == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _save() async {
    await widget.receipts.confirm(_receipt!);
    if (mounted) {
      setState(() {
        _saved = true;
        _stage = _Stage.saved;
      });
    }
  }

  void _restart() => setState(() {
    _stage = _Stage.capture;
    _receipt = null;
    _error = null;
    _photo = null;
    _done = null;
  });

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: _stage != _Stage.review,
    onPopInvokedWithResult: (didPop, _) async {
      if (didPop || _stage != _Stage.review) return;
      final leave = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Discard this scan?'),
          content: const Text('Nothing from this receipt has been saved yet.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep reviewing')),
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      if (leave == true && context.mounted) Navigator.pop(context, _saved);
    },
    child: switch (_stage) {
      _Stage.capture => CaptureScreen(
        onPhoto: _confirm,
        onGallery: _gallery,
        onManual: _manual,
        testShot: widget.pick == null ? null : () => widget.pick!(ImageSource.camera),
      ),
      _Stage.confirm => _Confirm(photo: _photo!, onRetake: _restart, onUse: () => _read(_photo!)),
      _Stage.reading => _Reading(
        photo: _photo,
        done: _done,
        error: _error,
        onCancel: _cancel,
        onRetake: _restart,
        onTryAgain: () => _read(_photo!),
        onManual: _manual,
      ),
      _Stage.waiting => _Waiting(photo: _photo, onAnother: _restart, onDone: () => Navigator.pop(context, _saved)),
      _Stage.review => ReviewScreen(
        receipt: _receipt!,
        shelfLife: _shelf,
        onSave: _save,
        onBack: () => Navigator.maybePop(context),
        match: widget.receipts.matchExpiry,
        speech: _speech,
      ),
      _Stage.saved => _Saved(
        receipt: _receipt!,
        shelfLife: _shelf,
        onDone: () => Navigator.pop(context, true),
        onAnother: _restart,
        onPlanMeals: widget.onPlanMeals == null
            ? null
            : () {
                Navigator.pop(context, true);
                widget.onPlanMeals!();
              },
      ),
    },
  );
}

/// The photo just taken or picked, full size, to check before it is sent.
class _Confirm extends StatelessWidget {
  const _Confirm({required this.photo, required this.onRetake, required this.onUse});
  final Uint8List photo;
  final VoidCallback onRetake, onUse;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.dark,
    body: SafeArea(
      child: Column(
        children: [
          DarkHeader(title: 'Check photo', leading: darkIconButton('back', 'Retake', onRetake)),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(24),
                child: ColoredBox(
                  color: const Color(0xFF232B26),
                  child: SizedBox.expand(
                    child: Image.memory(photo, fit: BoxFit.contain, semanticLabel: 'Your receipt photo', errorBuilder: _noPreview),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onRetake,
                    style: _onDark,
                    child: const Text('Retake'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: FilledButton(onPressed: onUse, child: const Text('Use photo'))),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Reading progress as the server confirms it: Photo sent, Text read, Items found. A failed step
/// turns red with its reason and the way forward.
class _Reading extends StatelessWidget {
  const _Reading({
    required this.photo,
    required this.done,
    required this.error,
    required this.onCancel,
    required this.onRetake,
    required this.onTryAgain,
    required this.onManual,
  });
  final Uint8List? photo;
  final ScanStep? done;
  final ReceiptError? error;
  final VoidCallback onCancel, onRetake, onTryAgain, onManual;

  static const _labels = {
    ScanStep.sent: 'Photo sent',
    ScanStep.text: 'Text read',
    ScanStep.items: 'Items found',
  };

  @override
  Widget build(BuildContext context) {
    final failed = error != null;
    final soft = AppColors.onBrand.withValues(alpha: .75);
    return Scaffold(
      backgroundColor: AppColors.dark,
      body: SafeArea(
        child: Column(
          children: [
            DarkHeader(
              title: failed ? "Couldn't read it" : 'Reading receipt',
              leading: failed ? darkIconButton('close', 'Close', () => Navigator.maybePop(context)) : null,
              trailing: failed
                  ? null
                  : TextButton(
                      onPressed: onCancel,
                      style: TextButton.styleFrom(foregroundColor: AppColors.onBrand),
                      child: const Text('Cancel'),
                    ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                children: [
                  if (photo != null)
                    Center(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.memory(photo!, height: 200, fit: BoxFit.cover,
                            semanticLabel: 'The receipt being read', errorBuilder: _noPreview),
                      ),
                    ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .06),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(children: [for (final s in ScanStep.values) _row(s)]),
                  ),
                  const SizedBox(height: 16),
                  Semantics(
                    liveRegion: true,
                    child: Text(
                      failed ? error!.message : "Usually 5–10 seconds. You'll check every item before it's saved.",
                      textAlign: TextAlign.center,
                      style: (failed ? AppText.bodyM : AppText.bodyS).copyWith(
                        color: failed ? AppColors.onBrand : soft,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (failed)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                child: Column(
                  children: [
                    // An unreadable photo needs a new one; anything else can resend the same photo.
                    FilledButton(
                      onPressed: error!.unreadable ? onRetake : onTryAgain,
                      child: Text(error!.unreadable ? 'Retake photo' : 'Try again'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(
                      onPressed: onManual,
                      style: _onDark,
                      child: const Text('Enter items manually'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _row(ScanStep s) {
    final isDone = done != null && s.index <= done!.index;
    final isFailed = error != null && error!.step == s;
    final isNow = error == null && !isDone && s.index == (done == null ? 0 : done!.index + 1);
    final muted = !isDone && !isFailed && !isNow;
    final color = muted ? AppColors.onBrand.withValues(alpha: .45) : AppColors.onBrand;
    final state = isDone ? 'done' : isFailed ? 'failed' : isNow ? 'in progress' : 'waiting';
    return Semantics(
      label: '${_labels[s]}, $state',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            SizedBox.square(
              dimension: 24,
              child: isDone
                  ? const DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.fresh, shape: BoxShape.circle),
                      child: Center(child: AppIcon('check', size: 14, color: AppColors.onBrand)),
                    )
                  : isFailed
                  ? const DecoratedBox(
                      decoration: BoxDecoration(color: AppColors.urgent, shape: BoxShape.circle),
                      child: Center(child: AppIcon('close', size: 13, color: AppColors.onBrand)),
                    )
                  : isNow
                  ? const Padding(
                      padding: EdgeInsets.all(2),
                      child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.accent),
                    )
                  : DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: color, width: 1.5),
                      ),
                    ),
            ),
            const SizedBox(width: 14),
            Expanded(child: Text(_labels[s]!, style: AppText.bodyL.copyWith(color: color))),
          ],
        ),
      ),
    );
  }
}

const _monthNames = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];

class _Saved extends StatelessWidget {
  const _Saved({
    required this.receipt,
    required this.shelfLife,
    required this.onDone,
    required this.onAnother,
    this.onPlanMeals,
  });
  final VoidCallback? onPlanMeals;
  final ScannedReceipt receipt;
  final Map<String, int> shelfLife;
  final VoidCallback onDone, onAnother;

  @override
  Widget build(BuildContext context) {
    final lines = receipt.lines.where((l) => l.include).toList();
    final total = lines.fold<double>(0, (s, l) => s + l.total);
    final date = receipt.date ?? DateTime.now();
    final today = DateUtils.dateOnly(DateTime.now());
    final soon = lines.where((l) {
      final shelf = shelfLife[l.category];
      final expiry = l.expiry ??
          (shelf == null ? null : DateUtils.dateOnly(date).add(Duration(days: shelf)));
      return expiry != null && expiry.difference(today).inDays <= 3;
    }).length;
    Widget row(String k, String v, {Color? color, bool bold = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(k, style: (bold ? AppText.labelL : AppText.bodyL).copyWith(
              color: bold ? AppColors.text : AppColors.textSecondary,
            )),
          ),
          Text(v, style: AppText.labelL.copyWith(color: color)),
        ],
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
                children: [
                  Center(
                    child: Container(
                      width: 88,
                      height: 88,
                      decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                      child: const Center(child: AppIcon('check', size: 40, color: AppColors.onBrand)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text('Nice haul!', textAlign: TextAlign.center, style: AppText.display),
                  const SizedBox(height: 8),
                  Text(
                    "${lines.length} ${lines.length == 1 ? 'item is' : 'items are'} in your pantry. "
                    "We'll remind you before anything goes off.",
                    textAlign: TextAlign.center,
                    style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 24),
                  AppCard(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(receipt.store ?? 'Receipt', style: AppText.titleS),
                            ),
                            Text(
                              formatDate(date),
                              style: AppText.bodyS.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                        const Divider(height: 20, color: AppColors.border),
                        row('Items tracked', '${lines.length}'),
                        row('Added to ${_monthNames[date.month - 1]} spending', formatRm(total)),
                        row(
                          'Use within 3 days',
                          '$soon ${soon == 1 ? 'item' : 'items'}',
                          color: soon > 0 ? AppColors.urgent : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Column(
                children: [
                  if (soon > 0 && onPlanMeals != null) ...[
                    FilledButton(
                      onPressed: onPlanMeals,
                      child: Text('Plan meals with the $soon expiring'),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: onDone, child: const Text('Done')),
                  ] else ...[
                    FilledButton(onPressed: onDone, child: const Text('Done')),
                    const SizedBox(height: 10),
                    OutlinedButton(onPressed: onAnother, child: const Text('Scan another receipt')),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// No signal: the photo is kept on the phone and read later, instead of a scary error.
class _Waiting extends StatelessWidget {
  const _Waiting({required this.photo, required this.onAnother, required this.onDone});
  final Uint8List? photo;
  final VoidCallback onAnother, onDone;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          const ScreenHeader(title: 'Scan receipt', close: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              children: [
                if (photo != null)
                  Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Image.memory(photo!, height: 220, fit: BoxFit.cover,
                          semanticLabel: 'The saved receipt photo', errorBuilder: _noPreview),
                    ),
                  ),
                const SizedBox(height: 20),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.soonBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text('Waiting for connection',
                        style: AppText.labelS.copyWith(color: AppColors.soon)),
                  ),
                ),
                const SizedBox(height: 12),
                Text('Receipt saved', textAlign: TextAlign.center, style: AppText.titleL),
                const SizedBox(height: 8),
                Text(
                  "You're offline. We'll keep the photo on this phone and read it when you're back "
                  'online, then delete it. Nothing is lost.',
                  textAlign: TextAlign.center,
                  style: AppText.bodyL.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(
              children: [
                FilledButton(onPressed: onAnother, child: const Text('Scan another receipt')),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: onDone, child: const Text('Done')),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

// A photo that can't be shown (an unusual format) still gets read; show a plain stand-in.
Widget _noPreview(BuildContext context, Object error, StackTrace? stack) => const SizedBox(
  width: 160,
  height: 200,
  child: Center(child: AppIcon('receipt', size: 40, color: AppColors.onBrand)),
);

// The app's outlined button is white-filled for light screens; on the dark ones it is see-through.
final _onDark = OutlinedButton.styleFrom(
  foregroundColor: AppColors.onBrand,
  backgroundColor: Colors.transparent,
  side: BorderSide(color: AppColors.onBrand.withValues(alpha: .45)),
);
