import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/logo.dart';
import '../../../core/theme/theme.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key, required this.onSignUp, required this.onLogIn});

  /// Returns true when a session came back (no email confirmation needed).
  final Future<bool> Function(String email, String password) onSignUp;
  final VoidCallback onLogIn;

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  static const _weak = 'Use at least 6 characters.';
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;
  bool _checkEmail = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy) return;
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Enter your email address.');
      return;
    }
    if (_password.text.length < 6) {
      setState(() => _error = _weak);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    var needsConfirm = false;
    try {
      needsConfirm = !await widget.onSignUp(_email.text.trim(), _password.text);
    } on AuthRetryableFetchException {
      error = "Couldn't sign up. Check your connection and try again.";
    } on AuthWeakPasswordException {
      error = _weak;
    } on AuthException catch (e) {
      error = e.code == 'user_already_exists' || e.message.contains('already registered')
          ? 'That email already has an account. Log in instead.'
          : e.message;
    } catch (_) {
      error = "Couldn't sign up. Check your connection and try again.";
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
        _checkEmail = needsConfirm;
      });
    }
  }

  List<Widget> _form() => [
    TextField(
      controller: _email,
      keyboardType: TextInputType.emailAddress,
      autofillHints: const [AutofillHints.email],
      decoration: const InputDecoration(labelText: 'Email'),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _password,
      obscureText: true,
      autofillHints: const [AutofillHints.newPassword],
      decoration: const InputDecoration(labelText: 'Password'),
      onSubmitted: (_) => _submit(),
    ),
    if (_error != null) ...[
      const SizedBox(height: 12),
      Text(_error!, style: const TextStyle(color: AppColors.urgent)),
    ],
    const SizedBox(height: 20),
    FilledButton(
      onPressed: _busy ? null : _submit,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        minimumSize: const Size.fromHeight(48),
      ),
      child: const Text('Create account'),
    ),
    // Keeps the link's pressed highlight off the button above.
    const SizedBox(height: 12),
    TextButton(
      onPressed: widget.onLogIn,
      child: const Text('Already have an account? Log in'),
    ),
  ];

  List<Widget> _confirm() => [
    const Text(
      'If this is a new account, check your email to confirm it, then log in.',
      textAlign: TextAlign.center,
    ),
    const SizedBox(height: 20),
    FilledButton(
      onPressed: widget.onLogIn,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        minimumSize: const Size.fromHeight(48),
      ),
      child: const Text('Go to log in'),
    ),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const BrandHeader(),
                const SizedBox(height: 24),
                ..._checkEmail ? _confirm() : _form(),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
