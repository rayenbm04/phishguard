import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_typography.dart';

/// Shape scale (Astryx roles): inner 8, element 10, container 16, page 24.
abstract final class AppRadius {
  static const sm = 8.0; // chips, small tags
  static const md = 10.0; // buttons, inputs, list rows
  static const lg = 16.0; // cards
  static const xl = 24.0; // verdict header, bottom sheets, dialogs
}

/// Astryx's card: a 1 px hairline and no resting shadow, in both themes.
/// Shadows are kept for things that float (sheets, snack bars).
abstract final class AppShadows {
  static List<BoxShadow> card(BuildContext context) => const [];

  static BoxBorder? cardBorder(BuildContext context) =>
      Border.all(color: Theme.of(context).colorScheme.outlineVariant);
}

/// Astryx's translucent neutral fill (secondary buttons, chips, tracks).
Color neutralFill(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark ? AppColors.neutralDark : AppColors.neutral;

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
            onPrimary: const Color(0xFF03160F),
            primaryContainer: const Color(0xFF123226),
            onPrimaryContainer: const Color(0xFF71D4AD),
            secondary: const Color(0xFFBCC3BD),
            surface: AppColors.backgroundDark,
            onSurface: const Color(0xFFF1F0EC),
            onSurfaceVariant: easyRead ? const Color(0xFFDCE1DC) : const Color(0xFFBCC3BD),
            surfaceContainerLowest: AppColors.surfaceDark,
            surfaceContainerLow: const Color(0xFF19231F),
            surfaceContainer: const Color(0xFF1E2925),
            surfaceContainerHigh: const Color(0xFF25302B),
            surfaceContainerHighest: const Color(0xFF2C3833),
            // Astryx: control border for inputs, a translucent hairline for cards.
            outline: const Color(0xFF38433E),
            outlineVariant: const Color(0x17EAF0EB),
            error: AppColors.fraudulentDark,
            onError: const Color(0xFF200A08),
            inverseSurface: const Color(0xFFEAECE5),
            onInverseSurface: const Color(0xFF121E18),
          )
        : seed.copyWith(
            primary: AppColors.primary,
            onPrimary: const Color(0xFFF6FDFA),
            primaryContainer: const Color(0xFFD8F5E7),
            onPrimaryContainer: const Color(0xFF00402E),
            secondary: const Color(0xFF19211E),
            surface: AppColors.background,
            onSurface: const Color(0xFF19211E),
            onSurfaceVariant: easyRead ? const Color(0xFF2F3834) : AppColors.textSecondary,
            surfaceContainerLowest: AppColors.surface,
            surfaceContainerLow: const Color(0xFFF0F2EB),
            surfaceContainer: const Color(0xFFE7ECE3),
            surfaceContainerHigh: const Color(0xFFDFE4DA),
            surfaceContainerHighest: const Color(0xFFD6DCD1),
            // Astryx: control border for inputs, a translucent hairline for cards.
            outline: const Color(0xFFCED3CA),
            outlineVariant: const Color(0x1A19211E),
            error: AppColors.fraudulent,
            onError: const Color(0xFFFFF8F7),
            inverseSurface: const Color(0xFF19251F),
            onInverseSurface: const Color(0xFFF6F5F1),
          );

    final text = AppTypography.textTheme(
      color: scheme.onSurface,
      muted: scheme.onSurfaceVariant,
      arabic: arabic,
      easyRead: easyRead,
    );
    final buttonHeight = easyRead ? 60.0 : 52.0;
    final buttonShape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md));
    final neutral = isDark ? AppColors.neutralDark : AppColors.neutral;
    // Astryx paints hover and press as a light overlay on the fill, no ripple.
    WidgetStateProperty<Color?> overlay(Color ink) => WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.pressed)) return ink.withValues(alpha: 0.14);
          if (states.contains(WidgetState.hovered) || states.contains(WidgetState.focused)) {
            return ink.withValues(alpha: 0.08);
          }
          return null;
        });
    final disabledBg = neutral;
    final disabledFg = scheme.onSurfaceVariant;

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
      splashFactory: NoSplash.splashFactory,
      // Same look as PgCard: Astryx's 1 px hairline, no resting shadow.
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLowest,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      // Astryx Button. Primary: solid emerald.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: buttonShape,
          elevation: 0,
          textStyle: text.labelLarge,
          disabledBackgroundColor: disabledBg,
          disabledForegroundColor: disabledFg,
        ).copyWith(overlayColor: overlay(scheme.onPrimary)),
      ),
      // Secondary: a translucent neutral fill, no border.
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: Size(64, buttonHeight),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: buttonShape,
          side: BorderSide.none,
          backgroundColor: neutral,
          foregroundColor: scheme.onSurface,
          disabledForegroundColor: disabledFg,
          textStyle: text.labelLarge,
        ).copyWith(overlayColor: overlay(scheme.onSurface)),
      ),
      // Ghost: no fill until hovered or pressed.
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ).copyWith(overlayColor: overlay(scheme.onSurface)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
        ).copyWith(overlayColor: overlay(scheme.onSurface)),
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
      // Astryx toggle buttons: neutral fill, the selected one inverts.
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
        side: BorderSide.none,
        color: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? scheme.inverseSurface : neutral,
        ),
        showCheckmark: false,
        checkmarkColor: scheme.onInverseSurface,
        // The selected chip has a dark fill, so its label must turn light.
        labelStyle: text.labelMedium?.copyWith(
          color: WidgetStateColor.resolveWith(
            (states) =>
                states.contains(WidgetState.selected) ? scheme.onInverseSurface : scheme.onSurface,
          ),
        ),
        secondaryLabelStyle: text.labelMedium?.copyWith(color: scheme.onInverseSurface),
        iconTheme: IconThemeData(size: 16, color: scheme.onSurfaceVariant),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      ),
      // Astryx segmented control: a neutral track, the selected item on the surface.
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          textStyle: text.labelMedium,
          backgroundColor: neutral,
          foregroundColor: scheme.onSurfaceVariant,
          selectedBackgroundColor: scheme.surfaceContainerLowest,
          selectedForegroundColor: scheme.onSurface,
          side: BorderSide(color: scheme.outlineVariant),
          shape: buttonShape,
          padding: const EdgeInsets.symmetric(horizontal: 8),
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
        dragHandleColor: scheme.onSurfaceVariant.withValues(alpha: 0.4),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: scheme.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: scheme.onInverseSurface),
        actionTextColor: isDark ? AppColors.primary : AppColors.primaryDark,
        elevation: 4,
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
        linearTrackColor: neutral,
        circularTrackColor: Colors.transparent,
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: scheme.primary,
        inactiveTrackColor: neutral,
        thumbColor: scheme.primary,
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        side: BorderSide(color: scheme.onSurfaceVariant, width: 1.6),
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
      // Astryx field: surface fill, the 1 px control border, emerald on focus.
      border: border(scheme.outline),
      enabledBorder: border(scheme.outline),
      focusedBorder: border(scheme.primary, 2),
      errorBorder: border(scheme.error),
      focusedErrorBorder: border(scheme.error, 2),
    );
  }
}
