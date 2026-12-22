import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../onboarding/data/intro_flag.dart';
import '../../onboarding/presentation/welcome_flow.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.signedIn, required this.introSeen});

  final Widget signedIn;
  final bool introSeen;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  // Local copy: the launch-time flag goes stale once the intro is left in this run.
  late bool _seen = widget.introSeen;

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, _) => auth.currentSession == null
          ? WelcomeFlow(
              introSeen: _seen,
              onIntroDone: () async {
                _seen = true;
                await const IntroFlag().markSeen();
              },
              onSignIn: (email, password) =>
                  auth.signInWithPassword(email: email, password: password),
              onSignUp: (email, password) async {
                final res = await auth.signUp(email: email, password: password);
                // Supabase answers a sign-up for an email that already has an account like a new one
                // (so emails can't be probed), but with no identities. Say so instead of "check your email".
                if (res.session == null && (res.user?.identities?.isEmpty ?? false)) {
                  throw const AuthException('User already registered', code: 'user_already_exists');
                }
                return res.session != null;
              },
            )
          : widget.signedIn,
    );
  }
}
