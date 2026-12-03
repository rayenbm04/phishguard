import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:phishguard/core/widgets/motion.dart';

/// One part of a [DonutChart].
@immutable
class DonutSegment {
  const DonutSegment(this.value, this.color);
  final double value;
  final Color color;
}

/// A ring split into [segments], drawn once with a sweep (no sweep when motion
/// is reduced). [center] sits in the hole. Decorative for screen readers: the
/// figures it shows are always given in text next to it.
class DonutChart extends StatelessWidget {
  const DonutChart({super.key, required this.segments, this.center, this.size = 140});

  final List<DonutSegment> segments;
  final Widget? center;
  final double size;

  @override
  Widget build(BuildContext context) {
    final track = Theme.of(context).colorScheme.surfaceContainerHigh;
    Widget ring(double progress) => CustomPaint(
          painter: _DonutPainter(segments, track, progress, size * 0.13),
          child: Center(child: center),
        );
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: AppMotion.reducedOf(context)
            ? ring(1)
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: 1),
                duration: const Duration(milliseconds: 900),
                curve: Curves.easeOutCubic,
                builder: (_, t, _) => ring(t),
              ),
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter(this.segments, this.track, this.progress, this.stroke);

  final List<DonutSegment> segments;
  final Color track;
  final double progress;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = (Offset.zero & size).deflate(stroke / 2);
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke;
    canvas.drawArc(rect, 0, 2 * math.pi, false, paint..color = track);

    final total = segments.fold<double>(0, (sum, s) => sum + s.value);
    if (total <= 0) return;
    final shown = segments.where((s) => s.value > 0).length;
    // A small gap between parts, none when there is only one.
    final gap = shown > 1 ? 0.035 : 0.0;
    var start = -math.pi / 2;
    for (final segment in segments) {
      if (segment.value <= 0) continue;
      final sweep = 2 * math.pi * segment.value / total;
      final visible = (sweep - gap) * progress;
      if (visible > 0) {
        canvas.drawArc(rect, start + gap / 2, visible, false, paint..color = segment.color);
      }
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(_DonutPainter old) =>
      old.progress != progress || old.segments != segments || old.track != track;
}

/// One bar of a [BarTrend]: [value] in total, of which [highlight] is shown in
/// the highlight colour (stacked at the bottom).
@immutable
class TrendBar {
  const TrendBar({required this.value, required this.highlight, this.label});
  final int value;
  final int highlight;

  /// Shown under the bar; null leaves the place empty.
  final String? label;
}

/// Vertical bars over time, each split in two parts. Heights are relative to
/// the highest bar; an empty day keeps a thin mark so the time axis stays readable.
class BarTrend extends StatelessWidget {
  const BarTrend({
    super.key,
    required this.bars,
    required this.color,
    required this.highlightColor,
    required this.semanticLabel,
    this.height = 140,
  });

  final List<TrendBar> bars;
  final Color color;
  final Color highlightColor;

  /// What the chart shows, in words, for screen readers.
  final String semanticLabel;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final peak = bars.fold<int>(0, (m, b) => math.max(m, b.value));
    final reduced = AppMotion.reducedOf(context);
    final gap = bars.length > 14 ? 2.0 : 6.0;

    Widget chart(double t) => Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final bar in bars)
              Expanded(
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: gap / 2),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (bar.value == 0)
                        Container(
                          height: 3,
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHigh,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        )
                      else
                        ClipRRect(
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          child: Column(
                            children: [
                              Container(
                                height: height * t * (bar.value - bar.highlight) / peak,
                                color: color,
                              ),
                              Container(
                                height: height * t * bar.highlight / peak,
                                color: highlightColor,
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );

    return Semantics(
      label: semanticLabel,
      excludeSemantics: true,
      child: Column(
        children: [
          SizedBox(
            height: height,
            child: peak == 0 || reduced
                ? chart(1)
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 700),
                    curve: Curves.easeOutCubic,
                    builder: (_, t, _) => chart(t),
                  ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              for (final bar in bars)
                Expanded(
                  child: Text(
                    bar.label ?? '',
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.visible,
                    softWrap: false,
                    style: theme.textTheme.labelSmall?.copyWith(fontSize: 11),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
