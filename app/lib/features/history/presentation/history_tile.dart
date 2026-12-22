import 'package:flutter/material.dart';

import 'package:phishguard/app/theme/app_colors.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/masked_text.dart';
import 'package:phishguard/core/widgets/verdict_badge.dart';
import 'package:phishguard/features/history/data/history_repository.dart';

/// Name and icon of a content type, in the user's language.
extension ContentKindText on AppLocalizations {
  String kindLabel(ContentKind kind) => switch (kind) {
        ContentKind.text => kindText,
        ContentKind.link => kindLink,
        ContentKind.screenshot => kindScreenshot,
        ContentKind.shared => kindShared,
        ContentKind.selected => kindSelected,
      };
}

IconData kindIcon(ContentKind kind) => switch (kind) {
      ContentKind.text => Icons.chat_bubble_outline_rounded,
      ContentKind.link => Icons.link_rounded,
      ContentKind.screenshot => Icons.image_outlined,
      ContentKind.shared => Icons.ios_share_rounded,
      ContentKind.selected => Icons.text_fields_rounded,
    };

/// One past check: shape badge, verdict, time, a line of the message, how it
/// was given, and the score.
class HistoryTile extends StatelessWidget {
  const HistoryTile({super.key, required this.entry, required this.onTap, this.showDay = false});

  final HistoryEntry entry;
  final VoidCallback onTap;

  /// Show the day as well as the time (home screen); the history screen groups by day.
  final bool showDay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final verdict = entry.verdict;
    final tone = VerdictColors.of(context).tone(verdict.level);
    final when = showDay ? formatMoment(context, verdict.checkedAt) : formatTime(context, verdict.checkedAt);
    final source = sourceAppName(entry.sourceApp);
    final kind = entry.shownKind;
    final origin = [
      if (kind != null) l.kindLabel(kind),
      if (source.isNotEmpty) source,
    ].join(' · ');

    return PgCard(
      onTap: onTap,
      padding: const EdgeInsets.fromLTRB(AppSpace.md, AppSpace.md, AppSpace.md, AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          VerdictBadge(level: verdict.level, size: 40, semanticLabel: l.levelLabel(verdict.level)),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.levelLabel(verdict.level),
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(color: tone.text),
                      ),
                    ),
                    const SizedBox(width: AppSpace.sm),
                    Text(when, style: theme.textTheme.bodySmall),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  MaskedText.plain(context, entry.maskedText).replaceAll('\n', ' '),
                  textDirection: directionOf(entry.maskedText),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: AppSpace.sm),
                Row(
                  children: [
                    if (kind != null) ...[
                      Icon(kindIcon(kind), size: 14, color: scheme.onSurfaceVariant),
                      const SizedBox(width: AppSpace.xs),
                    ],
                    Expanded(
                      child: Text(
                        origin,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall,
                      ),
                    ),
                    Semantics(
                      label: '${l.riskScore} ${verdict.riskScore} / 100',
                      excludeSemantics: true,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: tone.container,
                          borderRadius: BorderRadius.circular(AppRadius.sm),
                        ),
                        child: Text(
                          '${verdict.riskScore}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: tone.text,
                            fontWeight: FontWeight.w700,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
