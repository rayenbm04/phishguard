import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'package:phishguard/core/models/models.dart';

/// How a text reached PhishGuard from another app.
enum ShareVia {
  /// The Android share menu ("Share" -> PhishGuard).
  share,

  /// The menu on selected text ("Check with PhishGuard").
  selection,
}

/// Why something handed to PhishGuard cannot be checked.
enum UnsupportedReason {
  /// Shared without any text.
  noText,

  /// Shared content that is not text (an image, a file).
  notText,
}

/// What another app handed to PhishGuard (see MainActivity.kt / IncomingText.kt).
sealed class IncomingShare {
  const IncomingShare({this.sourceApp});

  /// Android package of the app it came from, when Android tells it.
  final String? sourceApp;
}

/// A text to put in the message field. It is checked only when the user taps Check.
class SharedText extends IncomingShare {
  const SharedText({
    required this.text,
    super.sourceApp,
    this.via = ShareVia.share,
    this.truncated = false,
  });

  final String text;
  final ShareVia via;

  /// True when the text was longer than [MaskedMessage.maxLength] and was cut.
  final bool truncated;
}

/// Something was shared, but there is no text to check.
class UnsupportedShare extends IncomingShare {
  const UnsupportedShare(this.reason, {super.sourceApp});
  final UnsupportedReason reason;
}

/// Receives what the Android share and selection menus send to PhishGuard.
class ShareReceiver {
  ShareReceiver({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('phishguard/share') {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onSharedText') {
        final incoming = parse(call.arguments);
        if (incoming != null) _controller.add(incoming);
      }
    });
  }

  final MethodChannel _channel;
  final _controller = StreamController<IncomingShare>.broadcast();

  /// Shares received while the app is already open.
  Stream<IncomingShare> get stream => _controller.stream;

  /// The share that opened the app, if any. Android hands it over only once.
  Future<IncomingShare?> initial() async {
    try {
      return parse(await _channel.invokeMethod<Object?>('getInitialSharedText'));
    } on MissingPluginException {
      return null; // Tests, iOS, desktop: no share menu.
    } on PlatformException {
      return null;
    }
  }

  /// Reads the channel's map. The native side already cleans the text; this
  /// checks it again, so nothing malformed or too long reaches the app.
  @visibleForTesting
  static IncomingShare? parse(Object? args) {
    if (args is! Map) return null;
    final source = args['sourceApp'];
    final sourceApp = source is String && source.isNotEmpty ? source : null;

    final unsupported = args['unsupported'];
    if (unsupported is String) {
      return UnsupportedShare(
        unsupported == 'notText' ? UnsupportedReason.notText : UnsupportedReason.noText,
        sourceApp: sourceApp,
      );
    }

    final raw = args['text'];
    if (raw is! String) return null;
    var text = raw.replaceAll('\r\n', '\n').trim();
    if (text.isEmpty) return UnsupportedShare(UnsupportedReason.noText, sourceApp: sourceApp);

    var truncated = args['truncated'] == true;
    if (text.length > MaskedMessage.maxLength) {
      var end = MaskedMessage.maxLength;
      // Never cut a character in two (emoji and some scripts use two UTF-16 units).
      if (_isHighSurrogate(text.codeUnitAt(end - 1))) end -= 1;
      text = text.substring(0, end).trimRight();
      truncated = true;
    }
    return SharedText(
      text: text,
      sourceApp: sourceApp,
      via: args['via'] == 'selection' ? ShareVia.selection : ShareVia.share,
      truncated: truncated,
    );
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;

  void dispose() => _controller.close();
}
