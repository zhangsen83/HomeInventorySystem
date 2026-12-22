import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/onboarding/presentation/widgets/intro_art.dart';
import 'package:simpan/features/onboarding/presentation/intro_screen.dart';

Widget _app({VoidCallback? onSignUp, VoidCallback? onLogIn}) => MaterialApp(
  home: MediaQuery(
    data: const MediaQueryData(disableAnimations: true),
    child: IntroScreen(onSignUp: onSignUp ?? () {}, onLogIn: onLogIn ?? () {}),
  ),
);

Future<void> _next(WidgetTester tester) async {
  await tester.tap(find.text('Next'));
  await tester.pump(); // the page animation's clock starts on the next frame
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  testWidgets('page 1 shows its heading', (tester) async {
    await tester.pumpWidget(_app());
    expect(find.text("Know what's in your kitchen"), findsOneWidget);
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('Next twice reaches page 3 with Sign up', (tester) async {
    await tester.pumpWidget(_app());
    await _next(tester);
    expect(find.text('Scan a receipt, skip the typing'), findsOneWidget);
    await _next(tester);
    expect(find.text('Use it before it goes off'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
  });

  testWidgets('Sign up and already-have-account callbacks', (tester) async {
    var up = 0, login = 0;
    await tester.pumpWidget(_app(onSignUp: () => up++, onLogIn: () => login++));
    await _next(tester);
    await _next(tester);
    await tester.tap(find.text('Sign up'));
    await tester.tap(find.text('I already have an account'));
    expect([up, login], [1, 1]);
  });

  testWidgets('Log in on page 1 calls onLogIn', (tester) async {
    var login = 0;
    await tester.pumpWidget(_app(onLogIn: () => login++));
    await tester.tap(find.text('Log in'));
    expect(login, 1);
  });

  testWidgets('no overflow on a 320x568 screen', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    expect(tester.takeException(), isNull);
    await _next(tester);
    expect(tester.takeException(), isNull);
    await _next(tester);
    expect(tester.takeException(), isNull);
  });

  for (final c in [(const Size(375, 667), 2.0), (const Size(320, 568), 1.3)]) {
    testWidgets('no overflow at ${c.$1} text x${c.$2}', (tester) async {
      tester.view.physicalSize = c.$1;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(
            size: c.$1,
            textScaler: TextScaler.linear(c.$2),
            disableAnimations: true,
          ),
          child: IntroScreen(onSignUp: () {}, onLogIn: () {}),
        ),
      ));
      expect(tester.takeException(), isNull);
      await _next(tester);
      expect(tester.takeException(), isNull);
      await _next(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('I already have an account'), findsOneWidget);
    });
  }

  testWidgets('heading is a header and dots announce the page', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_app());
    expect(
      tester.getSemantics(find.text("Know what's in your kitchen")),
      matchesSemantics(label: "Know what's in your kitchen", isHeader: true),
    );
    expect(find.bySemanticsLabel('Page 1 of 3'), findsOneWidget);
    handle.dispose();
  });

  testWidgets('animated Next twice lands on page 3 with its art and dot', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: IntroScreen(onSignUp: () {}, onLogIn: () {})));
    await tester.pump(const Duration(seconds: 2));
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.text('Next'));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.byType(UseFirstArt), findsOneWidget);
    expect(find.bySemanticsLabel('Page 3 of 3'), findsOneWidget);
  });

  testWidgets('text block sits directly above the dots at normal size', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app());
    final body = tester.getRect(find.text('Fridge, freezer and shelves in one list.'));
    final dots = tester.getRect(find.bySemanticsLabel('Page 1 of 3'));
    expect(dots.top - body.bottom, lessThan(40));
  });
}
