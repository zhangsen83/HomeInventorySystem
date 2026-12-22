
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Colour variables from the Figma file (2 · UI Design).
class AppColors {
  static const Color bg = Color(0xFFFFF7EC); // surface/background
  static const Color card = Color(0xFFFFFFFF); // surface/card
  static const Color dark = Color(0xFF1C1612); // surface/dark (camera, toasts)
  static const Color border = Color(0xFFF1E4D3); // border/default
  // Fields keep a 3:1 outline (WCAG 1.4.11); Figma's border/default is too faint on cream.
  static const Color fieldBorder = Color(0xFFA38C77);

  static const Color text = Color(0xFF2B1D14);
  static const Color textSecondary = Color(0xFF7A6A5C);
  static const Color onBrand = Color(0xFFFFFFFF);
  static const Color accent = Color(0xFFC2461F); // brand/primary
  static const Color accentDark = Color(0xFF9E3517);
  static const Color accentSoft = Color(0xFFFDE6DC);

  static const Color fresh = Color(0xFF2F7A3E);
  static const Color freshBg = Color(0xFFE6F4E4);
  static const Color soon = Color(0xFF9A5A00);
  static const Color soonBg = Color(0xFFFFEFCF);
  static const Color urgent = Color(0xFFB0263F);
  static const Color urgentBg = Color(0xFFF7E0EC);

  static const Color spending = Color(0xFF2F5BD3); // blue = money spent
  static const Color spendingBg = Color(0xFFE3EEFF);
  static const Color waste = Color(0xFFB0263F); // red = money wasted
  static const Color meterEmpty = Color(0xFFF1E4D3);
}

/// Text styles from Figma: Figtree in two weights, tabular figures so RM amounts line up.
class AppText {
  static TextStyle _f(double size, double height, FontWeight w, [double ls = 0]) =>
      GoogleFonts.figtree(
        fontSize: size,
        height: height / size,
        fontWeight: w,
        letterSpacing: size * ls / 100,
        color: AppColors.text,
        fontFeatures: const [FontFeature.tabularFigures()],
      );

  static const _semi = FontWeight.w600, _reg = FontWeight.w400;
  static final display = _f(28, 34, _semi, -1);
  static final titleL = _f(22, 28, _semi, -1);
  static final titleM = _f(18, 24, _semi, -0.5);
  static final titleS = _f(16, 22, _semi);
  static final bodyL = _f(16, 24, _reg);
  static final bodyM = _f(13, 18, _reg);
  static final bodyS = _f(12, 18, _reg);
  static final labelL = _f(16, 22, _semi);
  static final labelM = _f(13, 16, _semi);
  static final labelS = _f(12, 16, _semi);
}

ThemeData buildTheme() {
  final textTheme = TextTheme(
    headlineSmall: AppText.display,
    titleLarge: AppText.titleL,
    titleMedium: AppText.titleM,
    titleSmall: AppText.titleS,
    bodyLarge: AppText.bodyL,
    bodyMedium: AppText.bodyM,
    bodySmall: AppText.bodyS,
    labelLarge: AppText.labelL,
    labelMedium: AppText.labelM,
    labelSmall: AppText.labelS,
  );
  const pill = StadiumBorder();
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: AppColors.accent,
          surface: AppColors.card,
        ).copyWith(
          primary: AppColors.accent,
          onPrimary: AppColors.onBrand,
          error: AppColors.urgent,
          outline: AppColors.border,
        ),
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: AppText.titleM,
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero, // cards line up with the buttons around them
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.accent,
        foregroundColor: AppColors.onBrand,
        minimumSize: const Size.fromHeight(52),
        shape: pill,
        textStyle: AppText.labelL,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.text,
        backgroundColor: AppColors.card,
        minimumSize: const Size.fromHeight(52),
        shape: pill,
        side: const BorderSide(color: AppColors.border),
        textStyle: AppText.labelL,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.accent,
        minimumSize: const Size(44, 44),
        textStyle: AppText.labelM,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      hoverColor: Colors.transparent, // fields stay white under the pointer on web
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      hintStyle: AppText.bodyL.copyWith(color: AppColors.textSecondary),
      labelStyle: AppText.bodyL.copyWith(color: AppColors.textSecondary),
      floatingLabelStyle: AppText.labelM.copyWith(color: AppColors.accentDark),
      border: _field(AppColors.fieldBorder, 1),
      enabledBorder: _field(AppColors.fieldBorder, 1),
      focusedBorder: _field(AppColors.accent, 1.5),
      errorBorder: _field(AppColors.urgent, 1.5),
      focusedErrorBorder: _field(AppColors.urgent, 1.5),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: AppColors.accentSoft,
      checkmarkColor: AppColors.accent,
      side: const BorderSide(color: AppColors.border),
      shape: pill,
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 9),
      labelStyle: AppText.labelM,
      secondaryLabelStyle: AppText.labelM.copyWith(color: AppColors.accent),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.bg,
      surfaceTintColor: Colors.transparent,
      showDragHandle: true,
      dragHandleColor: AppColors.border,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
    ),
    // The Undo message: dark, floating, rounded.
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.dark,
      behavior: SnackBarBehavior.floating,
      contentTextStyle: AppText.bodyM.copyWith(color: AppColors.onBrand),
      actionTextColor: AppColors.onBrand,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
        textStyle: WidgetStatePropertyAll(AppText.labelM),
        side: const WidgetStatePropertyAll(
          BorderSide(color: AppColors.fieldBorder),
        ),
        backgroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.accentSoft
              : AppColors.card,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? AppColors.accent
              : AppColors.text,
        ),
      ),
    ),
  );
}

OutlineInputBorder _field(Color color, double width) => OutlineInputBorder(
  borderRadius: BorderRadius.circular(16),
  borderSide: BorderSide(color: color, width: width),
);
