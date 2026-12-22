import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/auth/presentation/sign_up_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Widget _wrap(Future<bool> Function(String, String) onSignUp, {VoidCallback? onLogIn}) =>
    MaterialApp(home: SignUpScreen(onSignUp: onSignUp, onLogIn: onLogIn ?? () {}));

Future<void> _fill(WidgetTester t, String email, String pw) async {
  await t.enterText(find.widgetWithText(TextField, 'Email'), email);
  await t.enterText(find.widgetWithText(TextField, 'Password'), pw);
}

void main() {
  testWidgets('submits trimmed email', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(_wrap((e, p) async {
      calls.add('$e|$p');
      return true;
    }));
    await _fill(tester, ' a@b.co ', 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(calls, ['a@b.co|secret123']);
  });

  testWidgets('short password is rejected without a call', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_wrap((e, p) async {
      calls++;
      return true;
    }));
    await _fill(tester, 'a@b.co', 'abc');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Use at least 6 characters.'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('empty or invalid email is rejected without a call', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_wrap((e, p) async {
      calls++;
      return true;
    }));
    for (final email in ['', '   ', 'nope']) {
      await _fill(tester, email, 'secret123');
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your email address.'), findsOneWidget);
    }
    expect(calls, 0);
  });

  testWidgets('double tap while pending makes one call', (tester) async {
    var calls = 0;
    final done = Completer<bool>();
    await tester.pumpWidget(_wrap((e, p) {
      calls++;
      return done.future;
    }));
    await _fill(tester, 'a@b.co', 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pump();
    await tester.tap(find.text('Create account'), warnIfMissed: false);
    await tester.pump();
    done.complete(true);
    await tester.pumpAndSettle();
    expect(calls, 1);
  });

  testWidgets('already registered message', (tester) async {
    await tester.pumpWidget(_wrap((e, p) async =>
        throw const AuthException('User already registered', code: 'user_already_exists')));
    await _fill(tester, 'a@b.co', 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('That email already has an account. Log in instead.'), findsOneWidget);
  });

  testWidgets('offline shows connection message', (tester) async {
    await tester.pumpWidget(_wrap((e, p) async => throw AuthRetryableFetchException()));
    await _fill(tester, 'a@b.co', 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't sign up. Check your connection and try again."),
        findsOneWidget);
  });

  testWidgets('no session shows check-email state', (tester) async {
    var logIns = 0;
    await tester.pumpWidget(_wrap((e, p) async => false, onLogIn: () => logIns++));
    await _fill(tester, 'a@b.co', 'secret123');
    await tester.tap(find.text('Create account'));
    await tester.pumpAndSettle();
    expect(find.text('If this is a new account, check your email to confirm it, then log in.'),
        findsOneWidget);
    await tester.tap(find.text('Go to log in'));
    expect(logIns, 1);
  });

  testWidgets('320x568 does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap((e, p) async => true));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
