import 'package:flutter/material.dart';

import 'package:phishguard/core/models/models.dart';

/// Brand and verdict colours. Components read them through the theme
/// ([ColorScheme] and [VerdictColors]), never as raw hex values.
abstract final class AppColors {
  // Brand.
  static const navy = Color(0xFF101B35);
  static const primary = Color(0xFF2563EB);
  static const background = Color(0xFFF5F7FB);
  static const surface = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFF64748B);

  // Verdicts (light theme): fills, icons and meters.
  static const safe = Color(0xFF16A36A);
  static const suspicious = Color(0xFFF59E0B);
  static const fraudulent = Color(0xFFDC3545);
  static const unsure = Color(0xFF64748B);

  // Dark theme counterparts, lighter so they keep their contrast on navy.
  static const primaryDark = Color(0xFF6B9BFF);
  static const backgroundDark = Color(0xFF0B1224);
  static const surfaceDark = navy;
  static const safeDark = Color(0xFF34D399);
  static const suspiciousDark = Color(0xFFFBBF24);
  static const fraudulentDark = Color(0xFFFF6B78);
  static const unsureDark = Color(0xFF94A3B8);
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

  // [text] is darker than [accent] where the accent fails 4.5:1 on white
  // (orange #F59E0B is 2.2:1, green #16A36A is 3.2:1).
  static const light = VerdictColors(
    fraudulent: VerdictTone(
      accent: AppColors.fraudulent,
      onAccent: Colors.white,
      text: Color(0xFFC02A3A),
      container: Color(0xFFFDECEE),
    ),
    suspicious: VerdictTone(
      accent: AppColors.suspicious,
      onAccent: AppColors.navy,
      text: Color(0xFFB45309),
      container: Color(0xFFFEF5E4),
    ),
    safe: VerdictTone(
      accent: AppColors.safe,
      onAccent: Colors.white,
      text: Color(0xFF12834F),
      container: Color(0xFFE7F6EF),
    ),
    unsure: VerdictTone(
      accent: AppColors.unsure,
      onAccent: Colors.white,
      text: Color(0xFF475569),
      container: Color(0xFFEEF1F6),
    ),
  );

  static const dark = VerdictColors(
    fraudulent: VerdictTone(
      accent: AppColors.fraudulentDark,
      onAccent: AppColors.backgroundDark,
      text: AppColors.fraudulentDark,
      container: Color(0xFF3A1C2A),
    ),
    suspicious: VerdictTone(
      accent: AppColors.suspiciousDark,
      onAccent: AppColors.backgroundDark,
      text: AppColors.suspiciousDark,
      container: Color(0xFF34291A),
    ),
    safe: VerdictTone(
      accent: AppColors.safeDark,
      onAccent: AppColors.backgroundDark,
      text: AppColors.safeDark,
      container: Color(0xFF12302A),
    ),
    unsure: VerdictTone(
      accent: AppColors.unsureDark,
      onAccent: AppColors.backgroundDark,
      text: AppColors.unsureDark,
      container: Color(0xFF1E2A40),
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
