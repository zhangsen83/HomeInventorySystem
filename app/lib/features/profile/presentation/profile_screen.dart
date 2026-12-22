import 'package:flutter/material.dart';

import '../../insights/presentation/insights_screen.dart' show BudgetDialog;
import '../../pantry/domain/freshness.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/icons.dart';
import '../../../core/widgets/widgets.dart';
import '../../notifications/data/reminders.dart';
import 'help_screen.dart';
import '../data/profile_repository.dart';

const _common = ['Peanuts', 'Shellfish', 'Gluten', 'Dairy', 'Eggs', 'Halal only'];

String initials(String? name, String email) {
  final words = (name ?? '').trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isNotEmpty) return words.take(2).map((w) => w[0].toUpperCase()).join();
  return email.isEmpty ? '?' : email[0].toUpperCase();
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.repo,
    this.reminders,
    this.onRemindersChanged,
    this.onTestReminder,
    this.onOpenHistory,
    this.onOpenReceipts,
  });
  final Future<bool> Function()? onTestReminder;
  final VoidCallback? onOpenHistory, onOpenReceipts;
  final ProfileRepository repo;
  final ReminderSettings? reminders; // null where reminders can't run
  final VoidCallback? onRemindersChanged;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Profile? _p;
  bool _error = false;
  bool? _remindOn;
  int _hour = 8;

  @override
  void initState() {
    super.initState();
    final r = widget.reminders;
    if (r != null) {
      (r.enabled(), r.hour()).wait.then((v) {
        if (!mounted) return;
        setState(() {
          _remindOn = v.$1;
          _hour = v.$2;
        });
      }).catchError((_) {});
    }
    widget.repo.load().then((p) {
      if (mounted) setState(() => _p = p);
    }).catchError((_) {
      if (mounted) setState(() => _error = true);
    });
  }

  Future<void> _try(Future<void> Function() write, VoidCallback undo) async {
    try {
      await write();
    } catch (_) {
      if (!mounted) return;
      setState(undo);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Couldn't save that. Check your connection and try again.")),
      );
    }
  }

  Future<void> _toggle(String a) async {
    final p = _p!, before = [...p.allergens];
    setState(() => p.allergens = p.allergens.contains(a)
        ? p.allergens.where((x) => x != a).toList()
        : [...p.allergens, a]);
    await _try(() => widget.repo.saveAllergens(p.allergens), () => p.allergens = before);
  }

  Future<String?> _ask(String title, String hint, {String initial = ''}) => showDialog<String>(
    context: context,
    builder: (_) => _TextDialog(title: title, hint: hint, initial: initial),
  );

  Future<void> _addAllergen() async {
    final a = (await _ask('Add an allergen or ingredient', 'e.g. Sesame'))?.trim();
    if (a == null || a.isEmpty || _p!.allergens.any((x) => x.toLowerCase() == a.toLowerCase())) return;
    await _toggle(a);
  }

  Future<void> _editName() async {
    final p = _p!, before = p.name;
    final n = await _ask('Your name', 'What should we call you?', initial: p.name ?? '');
    if (n == null) return;
    final name = n.trim().isEmpty ? null : n.trim();
    setState(() => p.name = name);
    await _try(() => widget.repo.saveName(name), () => p.name = before);
  }

  Future<void> _editBudget() async {
    final p = _p!, before = p.budget;
    final v = await showDialog<double>(context: context, builder: (_) => BudgetDialog(initial: p.budget));
    if (v == null) return;
    setState(() => p.budget = v);
    await _try(() => widget.repo.saveBudget(v), () => p.budget = before);
  }

  Future<void> _logOut() async {
    await widget.repo.signOut();
    if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text(
          'This permanently deletes your account, pantry, receipts, waste history and budget. '
          "It can't be undone.",
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Delete everything'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await widget.repo.deleteAccount();
      if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Couldn't delete your account. Try again.")),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const ScreenHeader(title: 'Profile'),
            Expanded(
              child: _error
                  ? Center(
                      child: Text("Couldn't load your profile.",
                          style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
                    )
                  : p == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        AppCard(
                          child: InkWell(
                            onTap: _editName,
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 24,
                                    backgroundColor: AppColors.accentSoft,
                                    child: Text(initials(p.name, p.email),
                                        style: AppText.titleS.copyWith(color: AppColors.accent)),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(p.name ?? 'Add your name', style: AppText.titleS),
                                        Text(p.email,
                                            style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                                      ],
                                    ),
                                  ),
                                  const AppIcon('edit', size: 18, color: AppColors.textSecondary),
                                ],
                              ),
                            ),
                          ),
                        ),
                        _section('ALLERGENS & DIET'),
                        AppCard(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  for (final a in {..._common, ...p.allergens})
                                    SelectChip(
                                      label: a,
                                      selected: p.allergens.contains(a),
                                      onTap: () => _toggle(a),
                                    ),
                                  SelectChip(label: '+ Add', selected: false, onTap: _addAllergen),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  const AppIcon('check', size: 14, color: AppColors.fresh),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text('Recipes will never use these ingredients',
                                        style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        if (_remindOn != null) ...[
                          _section('NOTIFICATIONS'),
                          AppCard(
                            child: Column(
                              children: [
                                SwitchListTile(
                                  value: _remindOn!,
                                  activeTrackColor: AppColors.accent,
                                  title: Text('Expiry reminders', style: AppText.bodyM),
                                  subtitle: Text('The day before food expires',
                                      style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
                                  onChanged: (v) async {
                                    setState(() => _remindOn = v);
                                    await widget.reminders!.setEnabled(v);
                                    widget.onRemindersChanged?.call();
                                  },
                                ),
                                if (_remindOn!)
                                  _row('clock', 'Remind me at', _hourLabel(_hour), _pickHour),
                                if (widget.onTestReminder != null)
                                  _row('bell', 'Send a test reminder', '', _test, last: true),
                              ],
                            ),
                          ),
                        ],
                        if (widget.onOpenHistory != null || widget.onOpenReceipts != null) ...[
                          _section('HISTORY'),
                          AppCard(
                            child: Column(
                              children: [
                                if (widget.onOpenHistory != null)
                                  _row('clock', 'History', 'Used & thrown away', widget.onOpenHistory,
                                      last: widget.onOpenReceipts == null),
                                if (widget.onOpenReceipts != null)
                                  _row('receipt', 'Receipts', '', widget.onOpenReceipts, last: true),
                              ],
                            ),
                          ),
                        ],
                        _section('BUDGET & PRIVACY'),
                        AppCard(
                          child: Column(
                            children: [
                              _row('chart', 'Monthly grocery budget',
                                  p.budget == null ? 'Not set' : formatRm(p.budget!), _editBudget),
                              _row('image', 'Receipt photos', 'Not kept', null,
                                  sub: 'Deleted once read. With no signal, kept on this phone until then.',
                                  last: true),
                            ],
                          ),
                        ),
                        _section('HELP'),
                        AppCard(
                          child: _row('help', 'Help & how it works', '', () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const HelpScreen()),
                          ), last: true),
                        ),
                        const SizedBox(height: 20),
                        OutlinedButton(onPressed: _logOut, child: const Text('Log out')),
                        const SizedBox(height: 4),
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: AppColors.urgent),
                          onPressed: _delete,
                          child: const Text('Delete account'),
                        ),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  static String _hourLabel(int h) => '${h % 12 == 0 ? 12 : h % 12}:00 ${h < 12 ? 'AM' : 'PM'}';

  Future<void> _test() async {
    bool? ok; // null: it failed for some reason other than permission
    try {
      ok = await widget.onTestReminder!();
    } catch (e) {
      debugPrint('Test reminder failed: $e');
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(switch (ok) {
        true => 'Test reminder sent. Check your notifications.',
        false => 'Notifications are off for Simpan. Turn them on in your phone settings.',
        null => "Couldn't send the test reminder. Try again.",
      }),
    ));
  }

  Future<void> _pickHour() async {
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: _hour, minute: 0));
    if (t == null || !mounted) return;
    setState(() => _hour = t.hour);
    await widget.reminders!.setHour(t.hour);
    widget.onRemindersChanged?.call();
  }

  Widget _section(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
    child: Text(t, style: AppText.labelS.copyWith(color: AppColors.textSecondary)),
  );

  Widget _row(String icon, String label, String value, VoidCallback? onTap,
      {String? sub, bool last = false}) => InkWell(
    onTap: onTap,
    child: Container(
      constraints: const BoxConstraints(minHeight: 52),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: last ? null : const Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          AppIcon(icon, size: 18, color: AppColors.textSecondary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppText.bodyM),
                if (sub != null) Text(sub, style: AppText.bodyS.copyWith(color: AppColors.textSecondary)),
              ],
            ),
          ),
          if (value.isNotEmpty) Text(value, style: AppText.bodyM.copyWith(color: AppColors.textSecondary)),
          if (onTap != null) ...[
            const SizedBox(width: 6),
            const AppIcon('next', size: 16, color: AppColors.textSecondary),
          ],
        ],
      ),
    ),
  );
}

class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.title, required this.hint, required this.initial});
  final String title, hint, initial;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: TextField(
      controller: _c,
      autofocus: true,
      textCapitalization: TextCapitalization.words,
      maxLength: 60,
      decoration: InputDecoration(hintText: widget.hint),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
      TextButton(onPressed: () => Navigator.pop(context, _c.text), child: const Text('Save')),
    ],
  );
}
