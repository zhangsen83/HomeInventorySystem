import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../../pantry/domain/freshness.dart';
import '../data/receipt_repository.dart';
import '../domain/receipt.dart';

const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];

/// Every receipt saved in Simpan, newest first, grouped by month. Read-only.
class ReceiptsScreen extends StatefulWidget {
  const ReceiptsScreen({super.key, required this.repo, this.today});
  final ReceiptRepository repo;
  final DateTime? today; // tests pin the date

  @override
  State<ReceiptsScreen> createState() => _ReceiptsScreenState();
}

class _ReceiptsScreenState extends State<ReceiptsScreen> {
  List<SavedReceipt>? _list;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final l = await widget.repo.saved();
      if (mounted) {
        setState(() {
          _list = l;
          _error = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = widget.today ?? DateTime.now();
    final list = _list ?? const <SavedReceipt>[];
    final thisMonth = list.where((r) => r.date.year == today.year && r.date.month == today.month);
    final groups = <(String, List<SavedReceipt>)>[];
    for (final r in list) {
      final m = '${_months[r.date.month - 1]} ${r.date.year}';
      if (groups.isEmpty || groups.last.$1 != m) groups.add((m, []));
      groups.last.$2.add(r);
    }
    final sub = AppText.bodyS.copyWith(color: AppColors.textSecondary);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Receipts'),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _load,
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  children: [
                    if (_list != null && list.isNotEmpty)
                      Text(
                        '${formatRm(thisMonth.fold(0.0, (s, r) => s + r.total))} this month · '
                        '${thisMonth.length} ${thisMonth.length == 1 ? 'receipt' : 'receipts'}',
                        style: sub,
                      ),
                    if (_error)
                      _message("Couldn't load your receipts. Pull to try again.")
                    else if (_list == null)
                      const Padding(
                        padding: EdgeInsets.only(top: 48),
                        child: Center(child: CircularProgressIndicator()),
                      )
                    else if (list.isEmpty)
                      _message('No receipts yet. Scan one and it will be kept here.')
                    else
                      for (final (month, rs) in groups) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
                          child: Text(month, style: AppText.labelM.copyWith(color: AppColors.textSecondary)),
                        ),
                        AppCard(
                          child: Column(
                            children: [
                              for (final (n, r) in rs.indexed)
                                Material(
                                  color: Colors.transparent,
                                  child: InkWell(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(builder: (_) => ReceiptScreen(receipt: r)),
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                                      decoration: BoxDecoration(
                                        border: n == 0
                                            ? null
                                            : const Border(top: BorderSide(color: AppColors.border)),
                                      ),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 36,
                                            height: 36,
                                            decoration: BoxDecoration(
                                              color: AppColors.bg,
                                              borderRadius: BorderRadius.circular(10),
                                            ),
                                            child: const Center(child: AppIcon('receipt', size: 18)),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(r.store ?? 'Receipt', style: AppText.labelL),
                                                Text(
                                                  '${_short(r.date)} · ${r.lines.length} '
                                                  '${r.lines.length == 1 ? 'item' : 'items'}',
                                                  style: sub,
                                                ),
                                              ],
                                            ),
                                          ),
                                          Text(formatRm(r.total), style: AppText.labelL),
                                          const SizedBox(width: 6),
                                          const AppIcon('next', size: 16, color: AppColors.textSecondary),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _short(DateTime d) => '${d.day} ${_months[d.month - 1].substring(0, 3)}';

  Widget _message(String s) => Padding(
    padding: const EdgeInsets.only(top: 48),
    child: Text(s, textAlign: TextAlign.center, style: AppText.bodyL.copyWith(color: AppColors.textSecondary)),
  );
}

/// One saved receipt, laid out like the paper one: store, date, each line, then the total.
class ReceiptScreen extends StatelessWidget {
  const ReceiptScreen({super.key, required this.receipt});
  final SavedReceipt receipt;

  @override
  Widget build(BuildContext context) {
    final r = receipt;
    final mono = AppText.bodyM.copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
    final sub = AppText.bodyS.copyWith(color: AppColors.textSecondary);
    Widget dashes() => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: LayoutBuilder(
        builder: (_, c) => Text(
          '-' * (c.maxWidth / 6).floor(),
          maxLines: 1,
          overflow: TextOverflow.clip,
          style: AppText.bodyS.copyWith(color: AppColors.border, letterSpacing: 1),
        ),
      ),
    );
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            ScreenHeader(title: r.store ?? 'Receipt'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 20, 18, 22),
                    decoration: BoxDecoration(
                      color: AppColors.card,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(r.store ?? 'Receipt', textAlign: TextAlign.center, style: AppText.titleM),
                        const SizedBox(height: 2),
                        Text('${formatDate(r.date)} · saved in Simpan', textAlign: TextAlign.center, style: sub),
                        dashes(),
                        for (final l in r.lines)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(l.name, style: AppText.bodyM),
                                      Text(
                                        '${formatQty(l.qty, l.unit)} × ${l.unitPrice.toStringAsFixed(2)}'
                                        '${l.discount > 0 ? ' · less ${l.discount.toStringAsFixed(2)}' : ''}',
                                        style: sub,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Text(SavedReceipt.lineTotal(l).toStringAsFixed(2), style: mono),
                              ],
                            ),
                          ),
                        dashes(),
                        Row(
                          children: [
                            Expanded(child: Text('TOTAL', style: AppText.labelL)),
                            Text(formatRm(r.total), style: AppText.titleM),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'As you confirmed it after scanning. The photo itself isn\u2019t kept.',
                    textAlign: TextAlign.center,
                    style: sub,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
