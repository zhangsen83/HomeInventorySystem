import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/widgets/logo.dart';
import '../../../core/theme/theme.dart';

class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key, required this.onSignIn, this.onSignUp});

  final Future<void> Function(String email, String password) onSignIn;
  final VoidCallback? onSignUp;

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      await widget.onSignIn(_email.text.trim(), _password.text);
    } on AuthRetryableFetchException {
      error = "Couldn't sign in. Check your connection and try again.";
    } on AuthException catch (e) {
      // Signed up but never clicked the link: say so, rather than blaming the password.
      error = e.code == 'email_not_confirmed'
          ? 'Check your email and tap the link to verify your account, then log in.'
          : "That email and password don't match. Try again or reset it.";
    } catch (_) {
      error = "Couldn't sign in. Check your connection and try again.";
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _error = error;
      });
    }
  }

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
                  autofillHints: const [AutofillHints.password],
                  decoration: const InputDecoration(labelText: 'Password'),
                  onSubmitted: (_) => _busy ? null : _submit(),
                ),
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: const TextStyle(color: AppColors.urgent),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    minimumSize: const Size.fromHeight(48),
                  ),
                  child: const Text('Log in'),
                ),
                if (widget.onSignUp != null) ...[
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: widget.onSignUp,
                    child: const Text('New here? Sign up'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
