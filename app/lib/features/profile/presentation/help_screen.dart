import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';

// Answers describe what the app actually does; keep them in step with the code.
const _questions = [
  (
    'Scanning a receipt that won\'t read',
    'Lay the receipt flat on a dark surface, fit the whole thing in the photo including the total, '
        'and turn on a light if the room is dim. If it still won\'t read, tap Manual on the scan '
        'screen and add the items by hand.',
  ),
  (
    'Why some dates are estimated',
    'Receipts don\'t print expiry dates, so Simpan uses how long each kind of food usually keeps '
        'and counts from the day you bought it. Estimated dates show a ~ in front, like "~2 days". '
        'Open an item and change the date, or say the dates aloud after a scan, to use the real one.',
  ),
  (
    'How your budget is worked out',
    'Spending is what you paid for each item on your receipts, after discounts. Set a monthly budget '
        'in Profile or Insights; Insights then shows how much is left and warns you if your spending so '
        'far would take you over by the end of the month.',
  ),
  (
    'What counts as food waste',
    'Only what you mark as thrown away. Simpan asks how much went in the bin and multiplies that by '
        'what you paid. Removing an item that was added by mistake doesn\'t count as waste.',
  ),
  (
    'Editing or deleting an item',
    'Open the item from Pantry or Home and tap the pencil to edit it, or use "Remove from pantry" at '
        'the bottom. Swipe an item left in Pantry to mark it used or thrown away.',
  ),
  (
    'Your receipt photos and privacy',
    'Receipt photos are read once to get the items, then deleted. With no signal, the photo waits '
        'on your phone until it can be read, then it is deleted too. Your pantry, spending and '
        'waste are stored in your own account and only you can see them. Voice input turns speech into '
        'text on your phone; only the words are sent, to match them to your items.',
  ),
];

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});

  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim().toLowerCase();
    final shown = _questions
        .where((e) => q.isEmpty || e.$1.toLowerCase().contains(q) || e.$2.toLowerCase().contains(q))
        .toList();
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Help'),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  TextField(
                    onChanged: (v) => setState(() => _q = v),
                    style: AppText.bodyM,
                    decoration: InputDecoration(
                      hintText: 'Search help',
                      prefixIcon: const Padding(
                        padding: EdgeInsets.only(left: 14, right: 8),
                        child: AppIcon('search', size: 18, color: AppColors.textSecondary),
                      ),
                      prefixIconConstraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                      contentPadding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(q.isEmpty ? 'POPULAR QUESTIONS' : 'RESULTS',
                      style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 8),
                  if (shown.isEmpty)
                    Text('Nothing matches "${_q.trim()}". Try another word.',
                        style: AppText.bodyM.copyWith(color: AppColors.textSecondary))
                  else
                    AppCard(
                      child: Column(
                        children: [
                          for (final (n, (title, answer)) in shown.indexed)
                            InkWell(
                              onTap: () => Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => _Answer(title: title, answer: answer)),
                              ),
                              child: Container(
                                constraints: const BoxConstraints(minHeight: 52),
                                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                                decoration: BoxDecoration(
                                  border: n == shown.length - 1
                                      ? null
                                      : const Border(bottom: BorderSide(color: AppColors.border)),
                                ),
                                child: Row(
                                  children: [
                                    Expanded(child: Text(title, style: AppText.bodyL)),
                                    const AppIcon('next', size: 16, color: AppColors.textSecondary),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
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

class _Answer extends StatelessWidget {
  const _Answer({required this.title, required this.answer});
  final String title, answer;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          const ScreenHeader(title: 'Help'),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppText.titleL),
                const SizedBox(height: 12),
                Text(answer, style: AppText.bodyL),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
