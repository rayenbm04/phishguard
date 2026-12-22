import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/widgets/motion.dart';

/// A heading for a group of content, with an optional action at the end.
class SectionHeader extends StatelessWidget {
  const SectionHeader(this.title, {super.key, this.action, this.padding});

  final String title;
  final Widget? action;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding ?? const EdgeInsets.only(top: AppSpace.xl, bottom: AppSpace.sm),
      child: Row(
        children: [
          Expanded(
            child: Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Placeholder block shown while content loads.
class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.height = 16, this.width, this.radius = AppRadius.sm});

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final box = Container(
      height: height,
      width: width,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
    if (AppMotion.reducedOf(context)) return box;
    return box
        .animate(onPlay: (controller) => controller.repeat())
        .shimmer(duration: 1400.ms, color: scheme.surfaceContainerLowest.withValues(alpha: 0.6));
  }
}

/// Skeleton of a list of checks (home and history).
class HistorySkeleton extends StatelessWidget {
  const HistorySkeleton({super.key, this.count = 3});

  final int count;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Column(
        children: [
          for (var i = 0; i < count; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: AppSpace.sm),
              child: Row(
                children: [
                  const SkeletonBox(height: 40, width: 40, radius: 12),
                  const SizedBox(width: AppSpace.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SkeletonBox(height: 14, width: 120),
                        const SizedBox(height: 8),
                        SkeletonBox(height: 12, width: i.isEven ? 220 : 170),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// An empty screen or list: what it is for and what to do.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.compact = false,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? AppSpace.lg : AppSpace.xxl),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: compact ? 52 : 68,
            height: compact ? 52 : 68,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(compact ? 16 : 22),
            ),
            child: Icon(icon, size: compact ? 26 : 32, color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpace.lg),
          Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpace.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: Text(
              message,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (action != null) ...[const SizedBox(height: AppSpace.lg), action!],
        ],
      ),
    );
  }
}

/// A short line with an icon: privacy notes, hints, small warnings.
class InfoLine extends StatelessWidget {
  const InfoLine({super.key, required this.icon, required this.text, this.color});

  final IconData icon;
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tint = color ?? theme.colorScheme.onSurfaceVariant;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: Icon(icon, size: 18, color: tint),
        ),
        const SizedBox(width: AppSpace.sm),
        Expanded(child: Text(text, style: theme.textTheme.bodySmall?.copyWith(color: tint))),
      ],
    );
  }
}

/// PhishGuard's mark: a message bubble with a check cut out of it
/// (same drawing as the app icon, see brand/mark.svg).
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 48, this.color, this.onColor});

  final double size;

  /// The bubble.
  final Color? color;

  /// The check, usually the colour behind the mark.
  final Color? onColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size.square(size),
        painter: _BubblePainter(color ?? scheme.primary, onColor ?? scheme.onPrimary),
      ),
    );
  }
}

class _BubblePainter extends CustomPainter {
  const _BubblePainter(this.color, this.onColor);

  final Color color;
  final Color onColor;

  @override
  void paint(Canvas canvas, Size size) {
    // brand/mark.svg uses a 108-unit grid; the mark spans x 26..82 and y 28..86.
    final s = size.width / 58;
    Offset p(double x, double y) => Offset((x - 25) * s, (y - 28) * s);
    final r = Radius.circular(15 * s);
    final bubble = Path()
      ..moveTo(p(41, 28).dx, p(41, 28).dy)
      ..lineTo(p(67, 28).dx, p(67, 28).dy)
      ..arcToPoint(p(82, 43), radius: r)
      ..lineTo(p(82, 59).dx, p(82, 59).dy)
      ..arcToPoint(p(67, 74), radius: r)
      ..lineTo(p(52, 74).dx, p(52, 74).dy)
      ..lineTo(p(32, 86).dx, p(32, 86).dy)
      ..quadraticBezierTo(p(33.5, 78).dx, p(33.5, 78).dy, p(30, 70.5).dx, p(30, 70.5).dy)
      ..arcToPoint(p(26, 59), radius: r)
      ..lineTo(p(26, 43).dx, p(26, 43).dy)
      ..arcToPoint(p(41, 28), radius: r)
      ..close();
    canvas.drawPath(bubble, Paint()..color = color);
    final check = Path()
      ..addPolygon([p(38.5, 52.5), p(43.5, 47.5), p(50, 54), p(64.5, 39.5), p(69.5, 44.5), p(50, 64)], true);
    canvas.drawPath(check, Paint()..color = onColor);
  }

  @override
  bool shouldRepaint(_BubblePainter old) => old.color != color || old.onColor != onColor;
}
