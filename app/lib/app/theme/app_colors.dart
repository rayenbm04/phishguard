import 'package:flutter/material.dart';

import 'package:phishguard/core/models/models.dart';

/// Brand and verdict colours. Components read them through the theme
/// ([ColorScheme] and [VerdictColors]), never as raw hex values.
abstract final class AppColors {
  // Brand: deep emerald on warm white. [navy] keeps its name for its callers;
  // it is now the deep forest of the brand card and the splash.
  static const navy = Color(0xFF0E2E23);
  static const navyEnd = Color(0xFF134A37);
  static const primary = Color(0xFF006346);
  static const background = Color(0xFFFCFAF6);
  static const surface = Color(0xFFFEFEFB);
  static const textSecondary = Color(0xFF46504B);

  // Verdicts (light theme): fills, icons and meters.
  static const safe = Color(0xFF45961F);
  static const suspicious = Color(0xFFED8D1E);
  static const fraudulent = Color(0xFFC92324);
  static const unsure = Color(0xFF948464);

  // Dark theme counterparts, lighter so they keep their contrast.
  static const primaryDark = Color(0xFF52C399);
  static const backgroundDark = Color(0xFF0A130F);
  static const surfaceDark = Color(0xFF121C18);
  static const safeDark = Color(0xFF86CF57);
  static const suspiciousDark = Color(0xFFFAAB3F);
  static const fraudulentDark = Color(0xFFF75D59);
  static const unsureDark = Color(0xFFB9A987);

  /// Astryx's translucent neutral fill: secondary buttons, chips, tracks.
  static const neutral = Color(0x0F19211E);
  static const neutralDark = Color(0x1AEAF0EB);
}

/// The colours of one verdict level: [accent] for the badge and the meter,
/// [onAccent] for the icon drawn on it, [text] for words (meets 4.5:1 on the
/// surface), [container] for the tinted header behind the verdict.
@immutable
class VerdictTone {
  const VerdictTone({
    required this.accent,
    required this.onAccent,
    required this.text,
    required this.container,
  });

  final Color accent;
  final Color onAccent;
  final Color text;
  final Color container;

  static VerdictTone lerp(VerdictTone a, VerdictTone b, double t) => VerdictTone(
        accent: Color.lerp(a.accent, b.accent, t)!,
        onAccent: Color.lerp(a.onAccent, b.onAccent, t)!,
        text: Color.lerp(a.text, b.text, t)!,
        container: Color.lerp(a.container, b.container, t)!,
      );
}

/// Verdict colours as a theme extension: `VerdictColors.of(context).of(level)`.
/// Red for a scam, amber for suspicious, a leaf green for safe (apart from the
/// brand emerald) and a muted ochre for unsure. A verdict is never shown by
/// colour alone: its icon and word go with it.
@immutable
class VerdictColors extends ThemeExtension<VerdictColors> {
  const VerdictColors({
    required this.fraudulent,
    required this.suspicious,
    required this.safe,
    required this.unsure,
  });

  final VerdictTone fraudulent;
  final VerdictTone suspicious;
  final VerdictTone safe;
  final VerdictTone unsure;

  // [text] is darker (lighter in dark mode) than [accent], so words keep 4.5:1.
  static const light = VerdictColors(
    fraudulent: VerdictTone(
      accent: AppColors.fraudulent,
      onAccent: Color(0xFFFFF8F7),
      text: Color(0xFFA91518),
      container: Color(0xFFFFEAE8),
    ),
    suspicious: VerdictTone(
      accent: AppColors.suspicious,
      onAccent: Color(0xFF2E1604),
      text: Color(0xFF924A03),
      container: Color(0xFFFFEDD3),
    ),
    safe: VerdictTone(
      accent: AppColors.safe,
      onAccent: Color(0xFF081B05),
      text: Color(0xFF226310),
      container: Color(0xFFE2F8D7),
    ),
    unsure: VerdictTone(
      accent: AppColors.unsure,
      onAccent: Color(0xFF1F1A10),
      text: Color(0xFF61533C),
      container: Color(0xFFF3EEE3),
    ),
  );

  static const dark = VerdictColors(
    fraudulent: VerdictTone(
      accent: AppColors.fraudulentDark,
      onAccent: Color(0xFF200A08),
      text: Color(0xFFFF8880),
      container: Color(0xFF3F1917),
    ),
    suspicious: VerdictTone(
      accent: AppColors.suspiciousDark,
      onAccent: Color(0xFF260F00),
      text: Color(0xFFFFBC64),
      container: Color(0xFF3A230B),
    ),
    safe: VerdictTone(
      accent: AppColors.safeDark,
      onAccent: Color(0xFF051702),
      text: Color(0xFF9CDD76),
      container: Color(0xFF192D0C),
    ),
    unsure: VerdictTone(
      accent: AppColors.unsureDark,
      onAccent: Color(0xFF161107),
      text: Color(0xFFCABCA1),
      container: Color(0xFF2A261E),
    ),
  );

  static VerdictColors of(BuildContext context) =>
      Theme.of(context).extension<VerdictColors>() ?? light;

  VerdictTone tone(VerdictLevel level) => switch (level) {
        VerdictLevel.fraudulent => fraudulent,
        VerdictLevel.suspicious => suspicious,
        VerdictLevel.safe => safe,
        VerdictLevel.unsure => unsure,
      };

  @override
  VerdictColors copyWith({
    VerdictTone? fraudulent,
    VerdictTone? suspicious,
    VerdictTone? safe,
    VerdictTone? unsure,
  }) =>
      VerdictColors(
        fraudulent: fraudulent ?? this.fraudulent,
        suspicious: suspicious ?? this.suspicious,
        safe: safe ?? this.safe,
        unsure: unsure ?? this.unsure,
      );

  @override
  VerdictColors lerp(ThemeExtension<VerdictColors>? other, double t) {
    if (other is! VerdictColors) return this;
    return VerdictColors(
      fraudulent: VerdictTone.lerp(fraudulent, other.fraudulent, t),
      suspicious: VerdictTone.lerp(suspicious, other.suspicious, t),
      safe: VerdictTone.lerp(safe, other.safe, t),
      unsure: VerdictTone.lerp(unsure, other.unsure, t),
    );
  }
}
