import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:phishguard/app/router.dart';
import 'package:phishguard/app/theme/app_theme.dart';
import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/providers.dart';
import 'package:phishguard/core/services/share_receiver.dart';
import 'package:phishguard/core/utils/formatters.dart';
import 'package:phishguard/core/utils/l10n.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/analysis/domain/analysis_state.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/home/presentation/draft_controller.dart';

/// Analyze: one field for the message or the link, two ways to fill it
/// (paste, screenshot), and the Check button. A text shared from another app
/// lands here and waits for the user.
class AnalyzeScreen extends ConsumerStatefulWidget {
  const AnalyzeScreen({super.key});

  @override
  ConsumerState<AnalyzeScreen> createState() => _AnalyzeScreenState();
}

class _AnalyzeScreenState extends ConsumerState<AnalyzeScreen> {
  late final TextEditingController _text;
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(text: ref.read(draftProvider).text);
    _focus.addListener(() => setState(() {})); // The field's frame follows the focus.
    // Opened from the dashboard: the first build of the tab takes the keyboard.
    WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocusIfAsked());
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _takeFocusIfAsked() {
    if (!mounted || !ref.read(analyzeIntentProvider).focusPending) return;
    _focus.requestFocus();
    ref.read(analyzeIntentProvider.notifier).focusHandled();
  }

  Future<void> _paste() async {
    final l = context.l10n;
    final messenger = ScaffoldMessenger.of(context);
    String? text;
    try {
      text = await ref.read(clipboardProvider).read();
    } catch (_) {
      text = null;
    }
    if (!mounted) return;
    if (text == null) {
      messenger.showSnackBar(SnackBar(content: Text(l.nothingToPaste)));
      return;
    }
    if (text.length > MaskedMessage.maxLength) {
      text = text.substring(0, MaskedMessage.maxLength);
      messenger.showSnackBar(SnackBar(content: Text(l.shareTruncated)));
    }
    ref.read(draftProvider.notifier).replace(text);
  }

  /// True while the analysis screen opened by Check is on top: a second tap
  /// (or a double tap) must not start the same check twice.
  bool _checking = false;

  Future<void> _check() async {
    final draft = ref.read(draftProvider);
    if (_checking || draft.isEmpty) return;
    _checking = true;
    _focus.unfocus();
    try {
      await context.push(
        AppRoutes.analysis,
        extra: CheckRequest(text: draft.text, sourceApp: draft.sourceApp),
      );
    } finally {
      _checking = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final draft = ref.watch(draftProvider);
    final mode = ref.watch(analyzeIntentProvider.select((i) => i.mode));

    // Text replaced from outside the field (share, paste): show it.
    ref.listen<Draft>(draftProvider, (previous, next) {
      if (previous?.revision != next.revision && _text.text != next.text) {
        _text.value = TextEditingValue(
          text: next.text,
          selection: TextSelection.collapsed(offset: next.text.length),
        );
      }
    });
    ref.listen<bool>(analyzeIntentProvider.select((i) => i.focusPending), (_, pending) {
      if (pending) WidgetsBinding.instance.addPostFrameCallback((_) => _takeFocusIfAsked());
    });

    final hasText = draft.text.trim().isNotEmpty;
    final hidden = hasText ? ref.watch(maskerProvider).countItems(draft.text) : 0;

    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.xl, AppSpace.page, AppSpace.xl),
          children: [
            Semantics(
              header: true,
              child: Text(l.homeHeadline, style: theme.textTheme.headlineMedium),
            ).entrance(context),
            const SizedBox(height: AppSpace.xs),
            Text(l.homeSubtitle,
                    style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant))
                .entrance(context, index: 1),
            const SizedBox(height: AppSpace.xl),
            SegmentedButton<ComposerMode>(
              key: const Key('composerMode'),
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: ComposerMode.message,
                  icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                  label: Text(l.modeMessage, key: const Key('mode-message')),
                ),
                ButtonSegment(
                  value: ComposerMode.link,
                  icon: const Icon(Icons.link_rounded, size: 18),
                  label: Text(l.modeLink, key: const Key('mode-link')),
                ),
              ],
              selected: {mode},
              onSelectionChanged: (s) => ref.read(analyzeIntentProvider.notifier).setMode(s.first),
            ).entrance(context, index: 2),
            const SizedBox(height: AppSpace.md),
            _Composer(
              controller: _text,
              focusNode: _focus,
              draft: draft,
              mode: mode,
              onChanged: ref.read(draftProvider.notifier).edit,
              onPaste: _paste,
              onScreenshot: () => context.push(AppRoutes.screenshot),
              onClear: () {
                ref.read(draftProvider.notifier).clear();
                _focus.requestFocus();
              },
            ).entrance(context, index: 3),
            const SizedBox(height: AppSpace.md),
            InfoLine(
              icon: Icons.lock_outline_rounded,
              text: hidden > 0 ? l.privacyNoteCount(hidden) : l.privacyNoteNone,
            ),
            const SizedBox(height: AppSpace.xl),
            Pressable(
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('checkButton'),
                  onPressed: hasText ? _check : null,
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(l.checkButton),
                ),
              ),
            ),
            const SizedBox(height: AppSpace.xl),
            InfoLine(icon: Icons.share_rounded, text: l.shareTip),
          ],
        ),
      ),
    );
  }
}

/// The message field with its tools. A shared text shows where it came from.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.draft,
    required this.mode,
    required this.onChanged,
    required this.onPaste,
    required this.onScreenshot,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Draft draft;
  final ComposerMode mode;
  final ValueChanged<String> onChanged;
  final VoidCallback onPaste;
  final VoidCallback onScreenshot;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    final hasText = draft.text.isNotEmpty;
    final source = sourceAppName(draft.sourceApp);
    final link = mode == ComposerMode.link;

    return AnimatedContainer(
      duration: AppDurations.medium,
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: focusNode.hasFocus ? scheme.primary : scheme.outlineVariant,
          width: 1.5,
        ),
        // A soft focus ring, so the field clearly "listens" while typing.
        boxShadow: [
          if (focusNode.hasFocus)
            BoxShadow(color: scheme.primary.withValues(alpha: 0.14), spreadRadius: 4)
          else
            ...AppShadows.card(context),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (draft.shared)
            Padding(
              padding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.md, AppSpace.lg, 0),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Container(
                  key: const Key('sharedChip'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(AppRadius.sm),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(draft.via == ShareVia.selection ? Icons.text_fields_rounded : Icons.share_rounded,
                          size: 14, color: scheme.onPrimaryContainer),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          switch ((draft.via, source.isEmpty)) {
                            (ShareVia.selection, true) => l.selectedText,
                            (ShareVia.selection, false) => l.selectedFrom(source),
                            (_, true) => l.sharedWithApp,
                            (_, false) => l.sharedFrom(source),
                          },
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(color: scheme.onPrimaryContainer),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          TextField(
            key: const Key('messageField'),
            controller: controller,
            focusNode: focusNode,
            onChanged: onChanged,
            minLines: link ? 2 : 5,
            maxLength: MaskedMessage.maxLength,
            // The counter shows only near the limit the server accepts.
            buildCounter: (context, {required currentLength, required isFocused, maxLength}) =>
                currentLength < (maxLength ?? 0) - 500
                    ? null
                    : Text('$currentLength / $maxLength', style: theme.textTheme.bodySmall),
            maxLines: 9,
            keyboardType: link ? TextInputType.url : TextInputType.multiline,
            textCapitalization: link ? TextCapitalization.none : TextCapitalization.sentences,
            autocorrect: !link,
            style: theme.textTheme.bodyLarge,
            decoration: InputDecoration(
              hintText: link ? l.linkHint : l.messageHint,
              hintStyle: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.fromLTRB(AppSpace.lg, AppSpace.lg, AppSpace.lg, AppSpace.sm),
            ),
          ),
          Divider(height: 1, indent: AppSpace.lg, endIndent: AppSpace.lg, color: scheme.outlineVariant),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpace.sm, vertical: AppSpace.xs),
            child: Row(
              children: [
                Expanded(
                  child: Wrap(
                    children: [
                      TextButton.icon(
                        key: const Key('pasteButton'),
                        onPressed: onPaste,
                        icon: const Icon(Icons.content_paste_rounded, size: 20),
                        label: Text(l.paste),
                      ),
                      TextButton.icon(
                        key: const Key('screenshotButton'),
                        onPressed: onScreenshot,
                        icon: const Icon(Icons.add_photo_alternate_outlined, size: 20),
                        label: Text(l.screenshot),
                      ),
                    ],
                  ),
                ),
                if (hasText)
                  IconButton(
                    key: const Key('clearDraft'),
                    tooltip: l.clearText,
                    onPressed: onClear,
                    icon: const Icon(Icons.close_rounded),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
