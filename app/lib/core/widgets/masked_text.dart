import 'package:flutter/material.dart';

import 'package:phishguard/core/services/personal_data_masker.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';

/// A masked message, with each hidden number shown as a small locked tag
/// ("phone hidden") instead of the raw [PHONE] marker.
/// Links are shown as plain text and are never tappable.
/// [highlights]: parts of the text to mark (the words or links that raised a sign).
class MaskedText extends StatelessWidget {
  const MaskedText(
    this.text, {
    super.key,
    this.style,
    this.maxLines,
    this.overflow,
    this.highlights = const [],
    this.highlightColor,
  });

  final String text;
  final TextStyle? style;
  final int? maxLines;
  final TextOverflow? overflow;
  final List<String> highlights;

  /// Color of the highlight (the verdict's color); the theme's primary if null.
  final Color? highlightColor;

  /// For each character of [text], whether one of [highlights] covers it.
  static List<bool> marks(String text, List<String> highlights) {
    final marked = List<bool>.filled(text.length, false);
    for (final part in highlights) {
      if (part.isEmpty) continue;
      var from = 0;
      while (true) {
        final at = text.indexOf(part, from);
        if (at < 0) break;
        for (var i = at; i < at + part.length; i++) {
          marked[i] = true;
        }
        from = at + part.length;
      }
    }
    return marked;
  }

  static final _tag = RegExp(r'\[(PHONE|CARD|ACCOUNT|CIN)\]');

  /// The text with tags replaced by words, for one-line previews.
  static String plain(BuildContext context, String text) =>
      text.replaceAllMapped(_tag, (m) => '‹${_label(context.l10n, m.group(0)!)}›');

  static String _label(AppLocalizations l, String tag) => switch (tag) {
        PersonalDataMasker.phoneTag => l.tagPhone,
        PersonalDataMasker.cardTag => l.tagCard,
        PersonalDataMasker.accountTag => l.tagAccount,
        _ => l.tagCin,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final base = style ?? theme.textTheme.bodyLarge;
    final spans = <InlineSpan>[];
    final marked = marks(text, highlights);
    final color = highlightColor ?? scheme.primary;
    final markStyle = TextStyle(
      backgroundColor: color.withValues(alpha: 0.18),
      decoration: TextDecoration.underline,
      decorationColor: color,
      decorationThickness: 2,
    );

    // Plain text between tags, split into highlighted and plain runs.
    void addText(int start, int end) {
      var runStart = start;
      for (var i = start; i <= end; i++) {
        if (i == end || marked[i] != marked[runStart]) {
          if (i > runStart) {
            spans.add(TextSpan(
              text: text.substring(runStart, i),
              style: marked[runStart] ? markStyle : null,
            ));
          }
          runStart = i;
        }
      }
    }

    var last = 0;
    for (final m in _tag.allMatches(text)) {
      if (m.start > last) addText(last, m.start);
      final label = _label(context.l10n, m.group(0)!);
      spans.add(WidgetSpan(
        alignment: PlaceholderAlignment.middle,
        child: Semantics(
          label: label,
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 2),
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_rounded, size: 12, color: scheme.onPrimaryContainer),
                const SizedBox(width: 3),
                Text(label,
                    style: theme.textTheme.labelSmall?.copyWith(color: scheme.onPrimaryContainer)),
              ],
            ),
          ),
        ),
      ));
      last = m.end;
    }
    if (last < text.length) addText(last, text.length);
    return Text.rich(
      TextSpan(style: base, children: spans),
      textDirection: directionOf(text),
      maxLines: maxLines,
      overflow: overflow,
    );
  }
}
