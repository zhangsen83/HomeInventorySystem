import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/auth/presentation/sign_in_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Widget _wrap(Future<void> Function(String, String) onSignIn) =>
    MaterialApp(home: SignInScreen(onSignIn: onSignIn));

void main() {
  testWidgets('submits email and password', (tester) async {
    final calls = <String>[];
    await tester.pumpWidget(_wrap((e, p) async => calls.add('$e|$p')));
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'a@b.co');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret123');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(calls, ['a@b.co|secret123']);
  });

  testWidgets('shows error and keeps email on bad credentials', (tester) async {
    await tester.pumpWidget(
        _wrap((e, p) async => throw const AuthException('Invalid login credentials')));
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'a@b.co');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'nope');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text("That email and password don't match. Try again or reset it."),
        findsOneWidget);
    expect(find.text('a@b.co'), findsOneWidget);
  });

  testWidgets('an unverified email is told to verify, not that the password is wrong', (tester) async {
    await tester.pumpWidget(_wrap((e, p) async =>
        throw const AuthException('Email not confirmed', code: 'email_not_confirmed')));
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'a@b.co');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'secret1');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email and tap the link to verify your account, then log in.'), findsOneWidget);
    expect(find.textContaining("don't match"), findsNothing);
  });

  testWidgets('offline shows a connection message, not bad credentials', (tester) async {
    await tester.pumpWidget(_wrap((e, p) async => throw AuthRetryableFetchException()));
    await tester.enterText(find.widgetWithText(TextField, 'Email'), 'a@b.co');
    await tester.enterText(find.widgetWithText(TextField, 'Password'), 'x');
    await tester.tap(find.text('Log in'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't sign in. Check your connection and try again."),
        findsOneWidget);
  });

  testWidgets('shows slogan and sign-up link', (tester) async {
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
        home: SignInScreen(onSignIn: (e, p) async {}, onSignUp: () => taps++)));
    expect(find.text('Simple pantry. Less waste.'), findsOneWidget);
    await tester.tap(find.text('New here? Sign up'));
    expect(taps, 1);
  });
}
