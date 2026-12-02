import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:phishguard/core/services/share_receiver.dart';

/// The message being prepared on the home screen. A text shared from another
/// app lands here and waits for the user to tap Check: nothing is analysed
/// before that.
@immutable
class Draft {
  const Draft({this.text = '', this.sourceApp, this.via, this.revision = 0});

  final String text;

  /// Android package of the app the text came from.
  final String? sourceApp;

  /// How the text came from another app; null when typed or pasted here.
  final ShareVia? via;

  /// Changes each time the text is replaced from outside the text field
  /// (share, paste, screenshot, undo), so the field knows to update itself.
  final int revision;

  bool get shared => via != null;
  bool get isEmpty => text.trim().isEmpty;
}

/// What happened to the field when a share arrived.
sealed class ShareOutcome {
  const ShareOutcome();
}

/// The field was empty: it now holds the shared text.
class ShareFilled extends ShareOutcome {
  const ShareFilled();
}

/// The field already held exactly this text: nothing changed (the same share
/// delivered twice, or shared again).
class ShareDuplicate extends ShareOutcome {
  const ShareDuplicate();
}

/// The field held another text, now replaced. [previous] lets the user undo.
class ShareReplaced extends ShareOutcome {
  const ShareReplaced(this.previous);
  final Draft previous;
}

final draftProvider = NotifierProvider<DraftController, Draft>(DraftController.new);

class DraftController extends Notifier<Draft> {
  @override
  Draft build() => const Draft();

  /// Replaces the text from outside the field (paste, screenshot).
  void replace(String text, {String? sourceApp, ShareVia? via}) {
    state = Draft(text: text, sourceApp: sourceApp, via: via, revision: state.revision + 1);
  }

  /// Puts a shared text in the field and says what that did.
  ShareOutcome receiveShare(SharedText shared) {
    final previous = state;
    if (previous.text.trim() == shared.text.trim()) {
      // Same text: keep what the user may have started, only note where it came from.
      state = Draft(
        text: previous.text,
        sourceApp: shared.sourceApp ?? previous.sourceApp,
        via: shared.via,
        revision: previous.revision,
      );
      return const ShareDuplicate();
    }
    replace(shared.text, sourceApp: shared.sourceApp, via: shared.via);
    return previous.isEmpty ? const ShareFilled() : ShareReplaced(previous);
  }

  /// Brings back a draft that a share replaced (Undo).
  void restore(Draft previous) {
    state = Draft(
      text: previous.text,
      sourceApp: previous.sourceApp,
      via: previous.via,
      revision: state.revision + 1,
    );
  }

  /// The user typed in the field.
  void edit(String text) {
    if (text == state.text) return;
    final keepSource = text.trim().isNotEmpty;
    state = Draft(
      text: text,
      sourceApp: keepSource ? state.sourceApp : null,
      via: keepSource ? state.via : null,
      revision: state.revision,
    );
  }

  void clear() => replace('');
}
