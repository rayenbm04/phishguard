import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_typography.dart';

/// Shape scale: the radius grows with the size and importance of the element.
abstract final class AppRadius {
  static const sm = 8.0; // chips, small tags
  static const md = 12.0; // buttons, inputs, list rows
  static const lg = 16.0; // cards
  static const xl = 24.0; // verdict header, bottom sheets, dialogs
}

/// One elevation for the whole app: cards lift a little on light backgrounds.
/// On dark backgrounds shadows do not read, so cards get a thin border instead.
abstract final class AppShadows {
  static const _card = [
    BoxShadow(color: Color(0x0F101B35), blurRadius: 8, offset: Offset(0, 2)),
  ];

  static List<BoxShadow> card(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? const [] : _card;

  /// The border that replaces the shadow in dark mode (none in light mode).
  static BoxBorder? cardBorder(BuildContext context) {
    final theme = Theme.of(context);
    return theme.brightness == Brightness.dark
        ? Border.all(color: theme.colorScheme.outlineVariant)
        : null;
  }
}

/// Spacing scale (4 pt grid).
abstract final class AppSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const page = 20.0; // side gutter of every screen
}

abstract final class AppTheme {
  static ThemeData light({bool arabic = false, bool easyRead = false}) => _build(
        brightness: Brightness.light,
        arabic: arabic,
        easyRead: easyRead,
      );

  static ThemeData dark({bool arabic = false, bool easyRead = false}) => _build(
        brightness: Brightness.dark,
        arabic: arabic,
        easyRead: easyRead,
      );

  static ThemeData _build({
    required Brightness brightness,
    required bool arabic,
    required bool easyRead,
  }) {
    final isDark = brightness == Brightness.dark;
    final seed = ColorScheme.fromSeed(seedColor: AppColors.primary, brightness: brightness);
    final scheme = isDark
        ? seed.copyWith(
            primary: AppColors.primaryDark,
            onPrimary: AppColors.backgroundDark,
            primaryContainer: const Color(0xFF1C2E5C),
            onPrimaryContainer: const Color(0xFFDCE6FF),
            secondary: const Color(0xFFB8C4DE),
            surface: AppColors.backgroundDark,
            onSurface: const Color(0xFFE8ECF5),
            onSurfaceVariant: easyRead ? const Color(0xFFCBD5E1) : const Color(0xFF94A3B8),
            surfaceContainerLowest: AppColors.surfaceDark,
            surfaceContainerLow: const Color(0xFF15213F),
            surfaceContainer: const Color(0xFF1A2747),
            surfaceContainerHigh: const Color(0xFF213052),
            surfaceContainerHighest: const Color(0xFF293A60),
            outline: const Color(0xFF5B6B8C),
            outlineVariant: const Color(0xFF22304F),
            error: AppColors.fraudulentDark,
            onError: AppColors.backgroundDark,
            inverseSurface: const Color(0xFFE8ECF5),
            onInverseSurface: AppColors.navy,
          )
        : seed.copyWith(
            primary: AppColors.primary,
            onPrimary: Colors.white,
            primaryContainer: const Color(0xFFE7EEFE),
            onPrimaryContainer: const Color(0xFF1E3A8A),
            secondary: AppColors.navy,
            surface: AppColors.background,
            onSurface: AppColors.navy,
            onSurfaceVariant: easyRead ? const Color(0xFF334155) : AppColors.textSecondary,
            surfaceContainerLowest: AppColors.surface,
            surfaceContainerLow: const Color(0xFFEFF2F8),
            surfaceContainer: const Color(0xFFE9EDF4),
            surfaceContainerHigh: const Color(0xFFE2E7F0),
            surfaceContainerHighest: const Color(0xFFDAE0EA),
            outline: const Color(0xFF94A3B8),
            outlineVariant: const Color(0xFFE2E8F0),
            error: const Color(0xFFC02A3A),
            onError: Colors.white,
            inverseSurface: AppColors.navy,
            onInverseSurface: const Color(0xFFF1F2F8),
          );

    final text = AppTypography.textTheme(
      color: scheme.onSurface,
      muted: scheme.onSurfaceVariant,
      arabic: arabic,
      easyRead: easyRead,
    );
    final buttonHeight = easyRead ? 60.0 : 52.0;
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md));

    return ThemeData(
      brightness: brightness,
      colorScheme: scheme,
      fontFamily: arabic ? AppFonts.arabic : AppFonts.latin,
      fontFamilyFallback: arabic ? const [AppFonts.latin] : const [AppFonts.arabic],
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      extensions: [isDark ? VerdictColors.dark : VerdictColors.light],
      // Same look as PgCard: a soft shadow in light mode, a thin border in dark mode.
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: isDark ? 0 : 1.5,
        shadowColor: const Color(0x33101B35),
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: isDark ? BorderSide(color: scheme.outlineVariant) : BorderSide.none,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 22),
          shape: buttonShape,
          textStyle: text.labelLarge,
          disabledBackgroundColor: scheme.surfaceContainerHigh,
          disabledForegroundColor: scheme.onSurfaceVariant,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: buttonShape,
          side: BorderSide(color: scheme.outlineVariant, width: 1.5),
          foregroundColor: scheme.onSurface,
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        height: easyRead ? 76 : 68,
        elevation: 0,
        backgroundColor: scheme.surfaceContainerLowest,
        indicatorColor: scheme.primaryContainer,
        indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        surfaceTintColor: Colors.transparent,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (states) => text.labelSmall?.copyWith(
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
            fontWeight: states.contains(WidgetState.selected) ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (states) => IconThemeData(
            size: 24,
            color: states.contains(WidgetState.selected) ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.sm)),
        side: BorderSide(color: scheme.outlineVariant),
        backgroundColor: scheme.surfaceContainerLowest,
        showCheckmark: false,
        selectedColor: scheme.primaryContainer,
        labelStyle: text.labelMedium,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          textStyle: text.labelMedium,
          selectedBackgroundColor: scheme.primaryContainer,
          selectedForegroundColor: scheme.onPrimaryContainer,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.xl)),
        titleTextStyle: text.titleLarge,
        contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        showDragHandle: true,
        dragHandleColor: scheme.outline,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
        actionTextColor: isDark ? AppColors.primary : AppColors.primaryDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpace.lg, vertical: 2),
        minVerticalPadding: easyRead ? 14 : 10,
        iconColor: scheme.onSurfaceVariant,
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodySmall,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHigh,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: scheme.surfaceContainerHighest,
        thumbColor: scheme.primary,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.outline, width: 1.6),
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        },
      ),
    );
  }
}

/// The one text-field look of the app (kept out of ThemeData on purpose:
/// every input passes through here, so they all stay identical).
abstract final class AppInputs {
  static InputDecoration decoration(
    BuildContext context, {
    String? hint,
    String? label,
    Widget? prefixIcon,
    Widget? suffixIcon,
    EdgeInsetsGeometry? padding,
  }) {
    final scheme = Theme.of(context).colorScheme;
    OutlineInputBorder border(Color color, [double width = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: color, width: width),
        );
    return InputDecoration(
      hintText: hint,
      labelText: label,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: scheme.surfaceContainerLowest,
      hintStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
      contentPadding: padding ?? const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: border(scheme.outlineVariant),
      enabledBorder: border(scheme.outlineVariant),
      focusedBorder: border(scheme.primary, 2),
      errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error, 2),
    );
  }
}
