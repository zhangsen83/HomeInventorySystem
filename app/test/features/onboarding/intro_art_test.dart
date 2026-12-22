import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/features/onboarding/presentation/widgets/intro_art.dart';

Widget _wrap(Widget child, {bool reduce = false}) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: reduce),
    child: Center(child: SizedBox(width: 120, height: 107, child: child)),
  ),
);

List<double> _opacities(WidgetTester tester, Type art) => [
  ...tester.widgetList<Opacity>(
    find.descendant(of: find.byType(art), matching: find.byType(Opacity)),
  ),
].map((o) => o.opacity).toList();

void main() {
  testWidgets('reduce motion shows everything at once, nothing running', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const FridgeArt(), reduce: true));
    await tester.pump();
    expect(_opacities(tester, FridgeArt).every((o) => o == 1.0), isTrue);
    expect(
      find.descendant(
        of: find.byType(FridgeArt),
        matching: find.byType(FadeTransition),
      ),
      findsNothing,
    );
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('tick layer is hidden at t=0 and visible after 1600ms', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const FridgeArt()));
    final ticks = _opacities(tester, FridgeArt);
    expect(ticks.last, 0.0);
    await tester.pump(const Duration(milliseconds: 1600));
    expect(_opacities(tester, FridgeArt).every((o) => o == 1.0), isTrue);
    // dispose cancels float/timers (test fails on pending timers otherwise)
    await tester.pumpWidget(const SizedBox());
  });

  for (final art in <String, Widget>{
    'FridgeArt': const FridgeArt(),
    'ReceiptArt': const ReceiptArt(),
    'UseFirstArt': const UseFirstArt(),
  }.entries) {
    testWidgets('${art.key} renders in a 120x107 box', (tester) async {
      await tester.pumpWidget(_wrap(art.value));
      await tester.pump(const Duration(milliseconds: 1700));
      expect(tester.takeException(), isNull);
      expect(
        tester.getSize(find.byType(FittedBox).first),
        const Size(120, 107),
      );
      await tester.pumpWidget(const SizedBox());
    });
  }

  testWidgets('UseFirstArt strike is fully drawn with reduce motion', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const UseFirstArt(), reduce: true));
    await tester.pump();
    expect(tester.hasRunningAnimations, isFalse);
  });
}
