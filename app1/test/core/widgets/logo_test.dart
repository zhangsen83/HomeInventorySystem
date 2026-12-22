import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/core/widgets/logo.dart';
import 'package:simpan/core/theme/theme.dart';

void main() {
  testWidgets('BrandHeader shows the slogan', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BrandHeader())));
    expect(find.text('Simple pantry. Less waste.'), findsOneWidget);
  });

  testWidgets('Wordmark colours sim accent and pan text', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Wordmark())));
    final root = tester.widget<Text>(find.byType(Text)).textSpan! as TextSpan;
    final spans = root.children!.cast<TextSpan>();
    expect(spans.map((s) => s.text), ['sim', 'pan']);
    expect(spans[0].style!.color, AppColors.accent);
    expect(spans[1].style!.color, AppColors.text);
  });

  testWidgets('LogoMark lays out at its size', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: LogoMark(size: 40)))));
    expect(tester.getSize(find.byType(LogoMark)), const Size(40, 40));
  });

  testWidgets('LogoMark paints the mark at 62/96 of the tile', (tester) async {
    await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: Center(child: LogoMark(size: 96)))));
    final paint = find.descendant(
        of: find.byType(LogoMark), matching: find.byType(CustomPaint));
    expect(tester.getSize(paint.last), const Size(62, 62));
  });
}
