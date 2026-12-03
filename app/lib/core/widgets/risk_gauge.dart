import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/widgets/motion.dart';

/// The risk score as a dial: a 270° arc filled up to the score in the
/// verdict's colour, the number in the middle. It fills once when it appears
/// (not when motion is reduced). The verdict's name is always shown next to
/// it, so the colour is never the only cue.
class RiskGauge extends StatelessWidget {
  const RiskGauge({
    super.key,
    required this.score,
    required this.level,
    required this.label,
    this.size = 120,
  });

  final int score;
  final VerdictLevel level;

  /// "Risk score" in the interface language.
  final String label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final target = score.clamp(0, 100).toDouble();
    return Semantics(
      label: '$label: $score / 100',
      excludeSemantics: true,
      child: SizedBox.square(
        dimension: size,
        child: AppMotion.reducedOf(context)
            ? _dial(context, target)
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: target),
                duration: const Duration(milliseconds: 1000),
                curve: Curves.easeOutCubic,
                builder: (context, value, _) => _dial(context, value),
              ),
      ),
    );
  }

  Widget _dial(BuildContext context, double value) {
    final theme = Theme.of(context);
    final tone = VerdictColors.of(context).tone(level);
    return CustomPaint(
      painter: _GaugePainter(
        value: value / 100,
        color: tone.accent,
        track: theme.colorScheme.onSurface.withValues(alpha: 0.08),
        stroke: size * 0.085,
      ),
      child: Padding(
        padding: EdgeInsets.all(size * 0.2),
        child: FittedBox(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${value.round()}',
                style: theme.textTheme.displaySmall?.copyWith(color: tone.text, height: 1),
              ),
              Text('/ 100', style: theme.textTheme.labelSmall),
            ],
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  const _GaugePainter({
    required this.value,
    required this.color,
    required this.track,
    required this.stroke,
  });

  final double value;
  final Color color;
  final Color track;
  final double stroke;

  static const _start = math.pi * 0.75; // Bottom left.
  static const _sweep = math.pi * 1.5; // 270°, open at the bottom.

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    Paint arc(Color c) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, _start, _sweep, false, arc(track));
    if (value > 0) canvas.drawArc(rect, _start, _sweep * value.clamp(0, 1), false, arc(color));
  }

  @override
  bool shouldRepaint(_GaugePainter old) =>
      old.value != value || old.color != color || old.track != track || old.stroke != stroke;
}
