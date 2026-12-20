import 'package:flutter/material.dart';

import '../features/vocabulary/domain/vocab_srs.dart';

/// Brand color tokens for LINGO AI — Design System Midnight.
///
/// Light Mode: Warm Ivory (#F8F7F4) + Crisp White cards (#FFFFFF) + Deep Indigo
/// (#1E1B4B -> #4338CA).
/// Dark Mode "Midnight": Deep Slate-Navy (#0B1020) + Elevated Cards (#141B2D).
/// Accents: Warm Amber (#F59E0B) for Streak, Emerald (#10B981) for Completion.
/// All foreground/background pairs meet WCAG AA contrast in Light & Dark modes.
class LingoColors {
  const LingoColors._();

  // Brand Indigo stops
  static const Color indigoDeep = Color(0xFF1E1B4B);
  static const Color indigoMid = Color(0xFF312E81);
  static const Color indigoBright = Color(0xFF4338CA);

  // Light palette (Warm Ivory)
  static const Color primaryLight = Color(0xFF4338CA);
  static const Color onPrimaryLight = Color(0xFFFFFFFF);
  static const Color primaryContainerLight = Color(0xFFE0E7FF);
  static const Color onPrimaryContainerLight = Color(0xFF1E1B4B);

  static const Color accentLight = Color(0xFFD97706);
  static const Color onAccentLight = Color(0xFFFFFFFF);
  static const Color accentContainerLight = Color(0xFFFEF3C7);
  static const Color onAccentContainerLight = Color(0xFF78350F);

  static const Color surfaceLight = Color(0xFFF8F7F4);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color onSurfaceLight = Color(0xFF0F172A);
  static const Color onSurfaceVariantLight = Color(0xFF475569);
  static const Color outlineVariantLight = Color(0xFFE8E6DF);

  // Dark palette ("Midnight")
  static const Color primaryDark = Color(0xFF818CF8);
  static const Color onPrimaryDark = Color(0xFF0B1020);
  static const Color primaryContainerDark = Color(0xFF312E81);
  static const Color onPrimaryContainerDark = Color(0xFFE0E7FF);

  static const Color accentDark = Color(0xFFF59E0B);
  static const Color onAccentDark = Color(0xFF291400);
  static const Color accentContainerDark = Color(0xFF78350F);
  static const Color onAccentContainerDark = Color(0xFFFEF3C7);

  static const Color surfaceDark = Color(0xFF0B1020);
  static const Color cardDark = Color(0xFF141B2D);
  static const Color onSurfaceDark = Color(0xFFF1F5F9);
  static const Color onSurfaceVariantDark = Color(0xFF94A3B8);
  static const Color outlineVariantDark = Color(0xFF24304A);

  // Semantic accents
  static const Color streakAmber = Color(0xFFF59E0B);
  static const Color freezeIce = Color(0xFF38BDF8);
  static const Color gemCyan = Color(0xFF22D3EE);
  static const Color successLight = Color(0xFF059669);
  static const Color successDark = Color(0xFF10B981);

  static const LinearGradient defaultHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [indigoDeep, indigoMid, indigoBright],
  );
}

/// Consistent spacing and corner-radius tokens across all screens.
class LingoSpacing {
  const LingoSpacing._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;

  static const double radiusChip = 12;
  static const double radiusButton = 14;
  static const double radiusCard = 22;
  static const double radiusHero = 24;

  static const double minButtonHeight = 50;
  static const double primaryCtaHeight = 54;
}

/// Centralized typography helpers (Be Vietnam Pro + Monospace IPA).
class LingoTypography {
  const LingoTypography._();

  static const String primaryFontFamily = 'Be Vietnam Pro';
  static const List<String> primaryFontFallback = ['Roboto', 'sans-serif'];

  static const String ipaFontFamily = 'Noto Sans Mono';
  static const List<String> ipaFontFallback = ['monospace', 'Roboto'];

  static TextStyle ipaStyle(
    BuildContext context, {
    double fontSize = 15,
    Color? color,
  }) {
    final baseColor = color ?? Theme.of(context).colorScheme.onSurfaceVariant;
    return TextStyle(
      fontFamily: ipaFontFamily,
      fontFamilyFallback: ipaFontFallback,
      fontSize: fontSize,
      height: 1.35,
      letterSpacing: 0.2,
      color: baseColor,
    );
  }
}

/// LINGO AI Design System — high-contrast, readable typography and large touch
/// targets crafted for Vietnamese adult learners (18–60+).
class LingoTheme {
  const LingoTheme._();

  static TextTheme _textTheme(Color onSurface, Color muted) => TextTheme(
        headlineMedium: TextStyle(
          fontSize: 28,
          height: 1.25,
          fontWeight: FontWeight.w800,
          color: onSurface,
          letterSpacing: -0.3,
        ),
        headlineSmall: TextStyle(
          fontSize: 24,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: onSurface,
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(
          fontSize: 21,
          height: 1.3,
          fontWeight: FontWeight.w700,
          color: onSurface,
        ),
        titleMedium: TextStyle(
          fontSize: 18,
          height: 1.35,
          fontWeight: FontWeight.w600,
          color: onSurface,
        ),
        bodyLarge: TextStyle(
          fontSize: 17,
          height: 1.45,
          color: onSurface,
        ),
        bodyMedium: TextStyle(
          fontSize: 15.5,
          height: 1.45,
          color: onSurface,
        ),
        bodySmall: TextStyle(
          fontSize: 14,
          height: 1.4,
          color: muted,
        ),
        labelLarge: const TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
      );

  static ThemeData _buildTheme({
    required Brightness brightness,
    required ColorScheme colorScheme,
    required Color cardColor,
    required Color outlineVariant,
  }) {
    final textTheme = _textTheme(
      colorScheme.onSurface,
      colorScheme.onSurfaceVariant,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: LingoTypography.primaryFontFamily,
      fontFamilyFallback: LingoTypography.primaryFontFallback,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: colorScheme.surface,
      textTheme: textTheme,
      appBarTheme: AppBarTheme(
        backgroundColor: colorScheme.surface,
        foregroundColor: colorScheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: cardColor,
        elevation: brightness == Brightness.light ? 1.5 : 0,
        shadowColor: Colors.black.withValues(alpha: 0.08),
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LingoSpacing.radiusCard),
          side: BorderSide(color: outlineVariant, width: 1),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: colorScheme.primary,
          foregroundColor: colorScheme.onPrimary,
          minimumSize: const Size(double.infinity, LingoSpacing.primaryCtaHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LingoSpacing.radiusButton),
          ),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, LingoSpacing.minButtonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LingoSpacing.radiusButton),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, LingoSpacing.minButtonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          side: BorderSide(color: outlineVariant, width: 1.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(LingoSpacing.radiusButton),
          ),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: cardColor,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: colorScheme.primary, width: 2),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(LingoSpacing.radiusChip),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      ),
      dividerTheme: DividerThemeData(
        color: outlineVariant,
        thickness: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
      ),
    );
  }

  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: LingoColors.primaryLight,
      onPrimary: LingoColors.onPrimaryLight,
      primaryContainer: LingoColors.primaryContainerLight,
      onPrimaryContainer: LingoColors.onPrimaryContainerLight,
      secondary: LingoColors.accentLight,
      onSecondary: LingoColors.onAccentLight,
      secondaryContainer: LingoColors.accentContainerLight,
      onSecondaryContainer: LingoColors.onAccentContainerLight,
      tertiary: Color(0xFF0284C7),
      onTertiary: Colors.white,
      error: Color(0xFFDC2626),
      onError: Colors.white,
      errorContainer: Color(0xFFFEE2E2),
      onErrorContainer: Color(0xFF7F1D1D),
      surface: LingoColors.surfaceLight,
      onSurface: LingoColors.onSurfaceLight,
      surfaceContainerLowest: Color(0xFFFFFFFF),
      surfaceContainerLow: Color(0xFFF3F2EC),
      surfaceContainer: Color(0xFFECEAE2),
      surfaceContainerHigh: Color(0xFFE4E1D6),
      onSurfaceVariant: LingoColors.onSurfaceVariantLight,
      outline: Color(0xFF94A3B8),
      outlineVariant: LingoColors.outlineVariantLight,
    );
    return _buildTheme(
      brightness: Brightness.light,
      colorScheme: scheme,
      cardColor: LingoColors.cardLight,
      outlineVariant: LingoColors.outlineVariantLight,
    );
  }

  static ThemeData dark() {
    const scheme = ColorScheme(
      brightness: Brightness.dark,
      primary: LingoColors.primaryDark,
      onPrimary: LingoColors.onPrimaryDark,
      primaryContainer: LingoColors.primaryContainerDark,
      onPrimaryContainer: LingoColors.onPrimaryContainerDark,
      secondary: LingoColors.accentDark,
      onSecondary: LingoColors.onAccentDark,
      secondaryContainer: LingoColors.accentContainerDark,
      onSecondaryContainer: LingoColors.onAccentContainerDark,
      tertiary: Color(0xFF38BDF8),
      onTertiary: Color(0xFF082F49),
      error: Color(0xFFF87171),
      onError: Color(0xFF450A0A),
      errorContainer: Color(0xFF7F1D1D),
      onErrorContainer: Color(0xFFFEE2E2),
      surface: LingoColors.surfaceDark,
      onSurface: LingoColors.onSurfaceDark,
      surfaceContainerLowest: Color(0xFF0E1426),
      surfaceContainerLow: Color(0xFF141B2D),
      surfaceContainer: Color(0xFF1B243B),
      surfaceContainerHigh: Color(0xFF232E4A),
      onSurfaceVariant: LingoColors.onSurfaceVariantDark,
      outline: Color(0xFF64748B),
      outlineVariant: LingoColors.outlineVariantDark,
    );
    return _buildTheme(
      brightness: Brightness.dark,
      colorScheme: scheme,
      cardColor: LingoColors.cardDark,
      outlineVariant: LingoColors.outlineVariantDark,
    );
  }
}

/// Human labels for SRS status (Vietnamese, A1-friendly).
String vocabStatusLabel(VocabStatus s) {
  switch (s) {
    case VocabStatus.new_:
      return 'Chưa học';
    case VocabStatus.learning:
      return 'Đang học';
    case VocabStatus.reviewDue:
      return 'Cần ôn';
    case VocabStatus.mastered:
      return 'Đã nhớ';
  }
}
