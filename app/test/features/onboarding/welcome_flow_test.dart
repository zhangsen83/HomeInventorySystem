import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/onboarding/presentation/welcome_flow.dart';

Widget _app({required bool introSeen, required void Function() onDone}) =>
    MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(disableAnimations: true),
        child: WelcomeFlow(
          introSeen: introSeen,
          onIntroDone: () async => onDone(),
          onSignIn: (_, _) async {},
          onSignUp: (_, _) async => true,
        ),
      ),
    );

Future<void> _settle(WidgetTester t) async {
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

final _logInButton = find.widgetWithText(FilledButton, 'Log in');
final _intro1 = find.text("Know what's in your kitchen");

void main() {
  testWidgets('intro already seen goes straight to log in', (t) async {
    await t.pumpWidget(_app(introSeen: true, onDone: () {}));
    expect(_logInButton, findsOneWidget);
    expect(_intro1, findsNothing);
  });

  testWidgets('first time shows the intro', (t) async {
    await t.pumpWidget(_app(introSeen: false, onDone: () {}));
    expect(_intro1, findsOneWidget);
  });

  testWidgets('Log in from the intro shows sign-in, marks intro done once',
      (t) async {
    var done = 0;
    await t.pumpWidget(_app(introSeen: false, onDone: () => done++));
    await t.tap(find.widgetWithText(TextButton, 'Log in'));
    await _settle(t);
    expect(_logInButton, findsOneWidget);
    expect(done, 1);
  });

  testWidgets('finishing the intro and Sign up shows sign-up, done once',
      (t) async {
    var done = 0;
    await t.pumpWidget(_app(introSeen: false, onDone: () => done++));
    for (var i = 0; i < 2; i++) {
      await t.tap(find.text('Next'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.tap(find.text('Sign up'));
    await _settle(t);
    expect(find.text('Create account'), findsOneWidget);
    expect(done, 1);
    // moving between log-in and sign-up must not report again
    await t.tap(find.text('Already have an account? Log in'));
    await _settle(t);
    expect(done, 1);
  });

  testWidgets('sign-up and log-in link to each other', (t) async {
    await t.pumpWidget(_app(introSeen: true, onDone: () {}));
    await t.tap(find.text('New here? Sign up'));
    await _settle(t);
    expect(find.text('Create account'), findsOneWidget);
    await t.tap(find.text('Already have an account? Log in'));
    await _settle(t);
    expect(_logInButton, findsOneWidget);
  });
}
