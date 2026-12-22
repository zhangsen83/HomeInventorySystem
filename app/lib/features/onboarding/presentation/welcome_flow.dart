import 'package:flutter/material.dart';

import '../../auth/presentation/sign_in_screen.dart';
import '../../auth/presentation/sign_up_screen.dart';
import 'intro_screen.dart';

enum _Step { intro, logIn, signUp }

class WelcomeFlow extends StatefulWidget {
  const WelcomeFlow({
    super.key,
    required this.introSeen,
    required this.onIntroDone,
    required this.onSignIn,
    required this.onSignUp,
  });

  final bool introSeen;
  final Future<void> Function() onIntroDone;
  final Future<void> Function(String, String) onSignIn;
  final Future<bool> Function(String, String) onSignUp;

  @override
  State<WelcomeFlow> createState() => _WelcomeFlowState();
}

class _WelcomeFlowState extends State<WelcomeFlow> {
  late _Step _step = widget.introSeen ? _Step.logIn : _Step.intro;

  void _go(_Step next) {
    // Leaving the intro is the only time it can be marked seen; later switches don't repeat it.
    if (_step == _Step.intro) widget.onIntroDone();
    setState(() => _step = next);
  }

  @override
  Widget build(BuildContext context) {
    final Widget screen = switch (_step) {
      _Step.intro => IntroScreen(
        onSignUp: () => _go(_Step.signUp),
        onLogIn: () => _go(_Step.logIn),
      ),
      _Step.logIn => SignInScreen(
        onSignIn: widget.onSignIn,
        onSignUp: () => _go(_Step.signUp),
      ),
      _Step.signUp => SignUpScreen(
        onSignUp: widget.onSignUp,
        onLogIn: () => _go(_Step.logIn),
      ),
    };
    return AnimatedSwitcher(
      duration: MediaQuery.disableAnimationsOf(context)
          ? Duration.zero
          : const Duration(milliseconds: 200),
      child: KeyedSubtree(key: ValueKey(_step), child: screen),
    );
  }
}
