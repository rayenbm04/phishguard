import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/widgets/motion.dart';

/// The one card of the app: white surface, radius 16, a single soft shadow
/// (a thin border in dark mode). With [onTap] it presses in and shows a ripple.
class PgCard extends StatelessWidget {
  const PgCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AppSpace.lg),
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(AppRadius.lg);
    Widget card = DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? scheme.surfaceContainerLowest,
        borderRadius: radius,
        boxShadow: AppShadows.card(context),
        border: AppShadows.cardBorder(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: radius,
        clipBehavior: Clip.antiAlias,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(onTap: onTap, child: Padding(padding: padding, child: child)),
      ),
    );
    if (onTap != null) card = Pressable(scale: 0.98, child: card);
    return card;
  }
}

/// A key figure: the number counts up once, the label says what it counts.
/// [accent] marks the figure's meaning (a verdict colour) with a small dot,
/// never with colour alone: the label always names it.
class StatTile extends StatelessWidget {
  const StatTile({super.key, required this.value, required this.label, this.accent});

  final int value;
  final String label;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final reduced = AppMotion.reducedOf(context);
    final style = theme.textTheme.headlineMedium?.copyWith(
      fontWeight: FontWeight.w700,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    return Semantics(
      label: '$value $label',
      excludeSemantics: true,
      child: PgCard(
        padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            reduced
                ? Text('$value', style: style)
                : TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: value.toDouble()),
                    duration: const Duration(milliseconds: 700),
                    curve: AppDurations.enter,
                    builder: (_, v, _) => Text('${v.round()}', style: style),
                  ),
            const SizedBox(height: AppSpace.xs),
            Row(
              children: [
                if (accent != null) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 6),
                ],
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Something could not be loaded: what happened, and a way to try again.
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry, this.retryLabel});

  final String message;
  final VoidCallback? onRetry;
  final String? retryLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PgCard(
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: theme.colorScheme.error),
          const SizedBox(width: AppSpace.md),
          Expanded(child: Text(message, style: theme.textTheme.bodyMedium)),
          if (onRetry != null && retryLabel != null)
            TextButton(onPressed: onRetry, child: Text(retryLabel!)),
        ],
      ),
    );
  }
}
