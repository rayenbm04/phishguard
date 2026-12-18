import 'dart:async';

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
import 'package:phishguard/core/widgets/cards.dart';
import 'package:phishguard/core/widgets/common.dart';
import 'package:phishguard/core/widgets/motion.dart';
import 'package:phishguard/features/analysis/domain/analysis_state.dart';
import 'package:phishguard/features/analyze/presentation/analyze_intent.dart';
import 'package:phishguard/features/history/data/history_repository.dart';
import 'package:phishguard/features/home/presentation/draft_controller.dart';

/// Analyze: the three ways to give PhishGuard something to check (type or
/// paste a message or a link, import a screenshot, share from another app)
/// and the Check button, kept at the bottom above the keyboard. A text shared
/// from another app lands here and waits for the user.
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
    _doubleTapGuard?.cancel();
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

  /// True for a moment after Check: a double tap must not start the same check twice.
  ///
  /// Not tied to the end of the push: the analysis screen is replaced by the result,
  /// so that push never completes and the next message could never be checked.
  bool _checking = false;
  Timer? _doubleTapGuard;

  void _check() {
    final draft = ref.read(draftProvider);
    if (_checking || draft.isEmpty) return;
    _checking = true;
    _doubleTapGuard?.cancel();
    _doubleTapGuard = Timer(const Duration(milliseconds: 800), () => _checking = false);
    _focus.unfocus();
    unawaited(
      context.push(
        AppRoutes.analysis,
        extra: CheckRequest(
          text: draft.text,
          sourceApp: draft.sourceApp,
          kind: switch (draft.via) {
            ShareVia.selection => ContentKind.selected,
            ShareVia() => ContentKind.shared,
            null => ref.read(analyzeIntentProvider).mode == ComposerMode.link ? ContentKind.link : ContentKind.text,
          },
        ),
      ),
    );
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

    final writing = mode != ComposerMode.screenshot;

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
            Text(
              l.homeSubtitle,
              style: theme.textTheme.bodyLarge?.copyWith(color: scheme.onSurfaceVariant),
            ).entrance(context, index: 1),
            const SizedBox(height: AppSpace.xl),
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<ComposerMode>(
                key: const Key('composerMode'),
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: ComposerMode.message,
                    icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18),
                    // One line: a long label (French, a large text size) shrinks instead of wrapping.
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l.modeMessage, key: const Key('mode-message')),
                    ),
                  ),
                  ButtonSegment(
                    value: ComposerMode.link,
                    icon: const Icon(Icons.link_rounded, size: 18),
                    // One line: a long label (French, a large text size) shrinks instead of wrapping.
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l.modeLink, key: const Key('mode-link')),
                    ),
                  ),
                  ButtonSegment(
                    value: ComposerMode.screenshot,
                    icon: const Icon(Icons.image_outlined, size: 18),
                    // One line: a long label (French, a large text size) shrinks instead of wrapping.
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(l.modeScreenshot, key: const Key('mode-screenshot')),
                    ),
                  ),
                ],
                selected: {mode},
                onSelectionChanged: (s) {
                  if (s.first == ComposerMode.screenshot) _focus.unfocus();
                  ref.read(analyzeIntentProvider.notifier).setMode(s.first);
                },
              ),
            ).entrance(context, index: 2),
            const SizedBox(height: AppSpace.lg),
            AnimatedSwitcher(
              duration: AppDurations.medium,
              switchInCurve: AppDurations.enter,
              switchOutCurve: AppDurations.exit,
              transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child: child),
              child: writing
                  ? _Composer(
                      key: const ValueKey('composer'),
                      controller: _text,
                      focusNode: _focus,
                      draft: draft,
                      mode: mode,
                      onChanged: ref.read(draftProvider.notifier).edit,
                      onPaste: _paste,
                      onClear: () {
                        ref.read(draftProvider.notifier).clear();
                        _focus.requestFocus();
                      },
                    )
                  : _ScreenshotPanel(
                      key: const ValueKey('screenshotPanel'),
                      onPick: () => context.push(AppRoutes.screenshot),
                    ),
            ).entrance(context, index: 3),
            const SizedBox(height: AppSpace.xl),
            const _ShareCard().entrance(context, index: 4),
          ],
        ),
      ),
      // The Check button stays in reach, above the keyboard.
      bottomNavigationBar: writing ? _CheckBar(enabled: hasText, hidden: hidden, onCheck: _check) : null,
    );
  }
}

/// The bottom of the Analyze tab: what is hidden before sending, and Check.
class _CheckBar extends StatelessWidget {
  const _CheckBar({required this.enabled, required this.hidden, required this.onCheck});

  final bool enabled;
  final int hidden;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final l = context.l10n;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpace.page, AppSpace.md, AppSpace.page, AppSpace.md),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            InfoLine(
              icon: Icons.lock_outline_rounded,
              text: hidden > 0 ? l.privacyNoteCount(hidden) : l.privacyNoteNone,
            ),
            const SizedBox(height: AppSpace.md),
            Pressable(
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const Key('checkButton'),
                  onPressed: enabled ? onCheck : null,
                  icon: const Icon(Icons.shield_outlined),
                  label: Text(l.checkButton),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Import a screenshot: the text is read on the phone, the image never leaves it.
class _ScreenshotPanel extends StatelessWidget {
  const _ScreenshotPanel({super.key, required this.onPick});

  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    return PgCard(
      padding: const EdgeInsets.all(AppSpace.xl),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Icon(Icons.add_photo_alternate_outlined, size: 30, color: scheme.primary),
          ),
          const SizedBox(height: AppSpace.lg),
          Text(l.screenshotIntroTitle, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
          const SizedBox(height: AppSpace.xs),
          Text(
            l.screenshotIntroBody,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: AppSpace.xl),
          Pressable(
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                key: const Key('screenshotButton'),
                onPressed: onPick,
                icon: const Icon(Icons.photo_library_outlined),
                label: Text(l.chooseScreenshot),
              ),
            ),
          ),
          const SizedBox(height: AppSpace.md),
          InfoLine(icon: Icons.translate_rounded, text: l.screenshotLatinOnly),
        ],
      ),
    );
  }
}

/// The third way, from the other app itself: the fastest one.
class _ShareCard extends StatelessWidget {
  const _ShareCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final l = context.l10n;
    return Container(
      padding: const EdgeInsets.all(AppSpace.lg),
      decoration: BoxDecoration(color: neutralFill(context), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.ios_share_rounded, size: 22, color: scheme.primary),
          const SizedBox(width: AppSpace.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.fromAnotherApp, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(l.shareTip, style: theme.textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The message field with its tools. A shared text shows where it came from.
class _Composer extends StatelessWidget {
  const _Composer({
    super.key,
    required this.controller,
    required this.focusNode,
    required this.draft,
    required this.mode,
    required this.onChanged,
    required this.onPaste,
    required this.onClear,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final Draft draft;
  final ComposerMode mode;
  final ValueChanged<String> onChanged;
  final VoidCallback onPaste;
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
        // Astryx field: the 1 px control border; on focus an emerald edge and a
        // mint ring, so the field clearly "listens" while typing.
        border: Border.all(
          color: focusNode.hasFocus ? scheme.primary : scheme.outline,
          width: focusNode.hasFocus ? 2 : 1,
        ),
        boxShadow: [if (focusNode.hasFocus) BoxShadow(color: scheme.primaryContainer, spreadRadius: 3)],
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
                      Icon(
                        draft.via == ShareVia.selection ? Icons.text_fields_rounded : Icons.share_rounded,
                        size: 14,
                        color: scheme.onPrimaryContainer,
                      ),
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
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpace.md, 0, AppSpace.sm, AppSpace.sm),
            child: Row(
              children: [
                // Astryx secondary, small: a neutral fill, 36 tall (48 touch target).
                OutlinedButton.icon(
                  key: const Key('pasteButton'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: AppSpace.md),
                    textStyle: theme.textTheme.labelMedium,
                  ),
                  onPressed: onPaste,
                  icon: const Icon(Icons.content_paste_rounded, size: 20),
                  label: Text(l.paste),
                ),
                const Spacer(),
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
