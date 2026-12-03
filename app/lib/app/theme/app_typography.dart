import 'package:flutter/material.dart';

/// Inter for French and English, Noto Sans Arabic for Arabic. Each falls back
/// on the other, so a French interface still shows an Arabic message correctly
/// (and the reverse).
abstract final class AppFonts {
  static const latin = 'Inter';
  static const arabic = 'NotoSansArabic';
}

/// The type scale of the design system:
/// - page title 28/34 semibold (headlineMedium)
/// - section title 20/26 semibold (titleLarge)
/// - card title 16/22 semibold (titleMedium)
/// - body 15/22 (bodyMedium), secondary 13/18 (bodySmall)
/// - key figures 40/44 bold with tabular digits (displaySmall)
/// - labels 12/16 medium (labelSmall), in sentence case.
abstract final class AppTypography {
  /// [arabic]: the interface is in Arabic, so Noto Sans Arabic leads.
  /// [easyRead]: taller lines and slightly heavier body text.
  static TextTheme textTheme({
    required Color color,
    required Color muted,
    required bool arabic,
    bool easyRead = false,
  }) {
    final family = arabic ? AppFonts.arabic : AppFonts.latin;
    final fallback = arabic ? const [AppFonts.latin] : const [AppFonts.arabic];
    // Arabic script needs more room above and below the line.
    final lineBoost = (arabic ? 0.12 : 0.0) + (easyRead ? 0.1 : 0.0);
    final bodyWeight = easyRead ? FontWeight.w500 : FontWeight.w400;

    TextStyle style(
      double size,
      FontWeight weight,
      double lineHeight, {
      double spacing = 0,
      Color? tint,
      bool tabular = false,
    }) =>
        TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: size,
          fontWeight: weight,
          height: lineHeight / size + lineBoost,
          // Inter is drawn for text sizes; large sizes read better a little tighter.
          letterSpacing: arabic ? 0 : spacing,
          color: tint ?? color,
          fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
        );

    return TextTheme(
      displayLarge: style(56, FontWeight.w700, 60, spacing: -1.2, tabular: true),
      displayMedium: style(48, FontWeight.w700, 52, spacing: -1, tabular: true),
      displaySmall: style(40, FontWeight.w700, 44, spacing: -0.8, tabular: true),
      headlineLarge: style(32, FontWeight.w700, 38, spacing: -0.6),
      headlineMedium: style(28, FontWeight.w600, 34, spacing: -0.5),
      headlineSmall: style(22, FontWeight.w600, 28, spacing: -0.3),
      titleLarge: style(20, FontWeight.w600, 26, spacing: -0.2),
      titleMedium: style(16, FontWeight.w600, 22, spacing: -0.1),
      titleSmall: style(14, FontWeight.w600, 20),
      bodyLarge: style(16, bodyWeight, 24),
      bodyMedium: style(15, bodyWeight, 22),
      bodySmall: style(13, FontWeight.w400, 18, tint: muted),
      labelLarge: style(15, FontWeight.w600, 20),
      labelMedium: style(13, FontWeight.w500, 18),
      labelSmall: style(12, FontWeight.w500, 16, tint: muted),
    );
  }
}
