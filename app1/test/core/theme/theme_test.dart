import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:simpan/core/theme/theme.dart';

void main() {
  test('theme uses Simpan warm palette', () {
    final t = buildTheme();
    expect(t.scaffoldBackgroundColor, const Color(0xFFFFF7EC));
    expect(t.colorScheme.primary, const Color(0xFFC2461F));
    expect(AppColors.urgent, const Color(0xFFB0263F));
  });

  test('fonts resolve to the right family and weight', () {
    final t = buildTheme().textTheme;
    // Figtree in two weights only: Regular for body, SemiBold for titles and labels.
    for (final s in [t.headlineSmall, t.titleLarge, t.labelLarge, t.bodyMedium]) {
      expect(s!.fontFamily, contains('Figtree'));
    }
    expect(t.titleLarge!.fontWeight, FontWeight.w600);
    expect(t.labelLarge!.fontWeight, FontWeight.w600);
    expect(t.bodyMedium!.fontWeight, FontWeight.w400);
    expect(t.bodyMedium!.fontSize, 13);
    expect(t.bodyMedium!.fontFeatures, contains(const FontFeature.tabularFigures()));
  });

  testWidgets('themed app pumps without font fetching', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: buildTheme(), home: const Text('x')));
    expect(find.text('x'), findsOneWidget);
  });
}
