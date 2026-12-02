import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:phishguard/core/models/models.dart';
import 'package:phishguard/core/services/share_receiver.dart';
import 'package:phishguard/features/home/presentation/draft_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ShareReceiver.parse (what the native side sends)', () {
    test('a shared text, cleaned, with its source and how it came', () {
      final share = ShareReceiver.parse({
        'text': '  Votre colis est bloqué\r\nPayez ici  ',
        'sourceApp': 'com.whatsapp',
        'via': 'share',
        'truncated': false,
      });
      expect(share, isA<SharedText>());
      share as SharedText;
      expect(share.text, 'Votre colis est bloqué\nPayez ici');
      expect(share.sourceApp, 'com.whatsapp');
      expect(share.via, ShareVia.share);
      expect(share.truncated, isFalse);
    });

    test('text from the selection menu', () {
      final share = ShareReceiver.parse({'text': 'https://poste-tn.top', 'via': 'selection'}) as SharedText;
      expect(share.via, ShareVia.selection);
      expect(share.sourceApp, isNull);
    });

    test('the map of v1.0 (text and sourceApp only) still works', () {
      final share = ShareReceiver.parse({'text': 'Hello', 'sourceApp': 'com.whatsapp'}) as SharedText;
      expect(share.via, ShareVia.share);
      expect(share.truncated, isFalse);
    });

    test('an empty or non-text share is reported, not dropped', () {
      expect((ShareReceiver.parse({'text': '   '}) as UnsupportedShare).reason, UnsupportedReason.noText);
      expect((ShareReceiver.parse({'unsupported': 'notText'}) as UnsupportedShare).reason,
          UnsupportedReason.notText);
      expect((ShareReceiver.parse({'unsupported': 'noText'}) as UnsupportedShare).reason,
          UnsupportedReason.noText);
    });

    test('anything malformed is ignored', () {
      expect(ShareReceiver.parse(null), isNull);
      expect(ShareReceiver.parse('text'), isNull);
      expect(ShareReceiver.parse({'text': 42}), isNull);
    });

    test('a text longer than the server accepts is cut, never a character in two', () {
      final long = '${'a' * (MaskedMessage.maxLength - 1)}😀${'b' * 50}';
      final share = ShareReceiver.parse({'text': long}) as SharedText;
      expect(share.truncated, isTrue);
      expect(share.text.length, lessThanOrEqualTo(MaskedMessage.maxLength));
      expect(share.text.endsWith('a'), isTrue);
    });
  });

  group('ShareReceiver channel', () {
    const channel = MethodChannel('phishguard/share');
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('initial() returns the share that opened the app', () async {
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'getInitialSharedText');
        return {'text': 'Votre carte est bloquée', 'sourceApp': 'com.android.mms', 'via': 'share'};
      });
      final share = await ShareReceiver().initial() as SharedText;
      expect(share.text, 'Votre carte est bloquée');
    });

    test('a share while the app runs arrives on the stream', () async {
      final receiver = ShareReceiver();
      addTearDown(receiver.dispose);
      final next = receiver.stream.first;
      await messenger.handlePlatformMessage(
        'phishguard/share',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onSharedText', {'text': 'Gagnez un iPhone', 'via': 'share'}),
        ),
        (_) {},
      );
      expect(((await next) as SharedText).text, 'Gagnez un iPhone');
    });
  });

  group('DraftController.receiveShare', () {
    late ProviderContainer container;
    DraftController draft() => container.read(draftProvider.notifier);

    setUp(() => container = ProviderContainer());
    tearDown(() => container.dispose());

    test('fills an empty field', () {
      final outcome = draft().receiveShare(const SharedText(text: 'Colis bloqué', sourceApp: 'com.whatsapp'));
      expect(outcome, isA<ShareFilled>());
      final state = container.read(draftProvider);
      expect(state.text, 'Colis bloqué');
      expect(state.shared, isTrue);
      expect(state.sourceApp, 'com.whatsapp');
    });

    test('the same text twice changes nothing the user sees', () {
      draft().receiveShare(const SharedText(text: 'Colis bloqué'));
      final revision = container.read(draftProvider).revision;
      final outcome = draft().receiveShare(const SharedText(text: 'Colis bloqué'));
      expect(outcome, isA<ShareDuplicate>());
      expect(container.read(draftProvider).revision, revision); // The field is not rewritten.
    });

    test('another text replaces the draft, and Undo brings it back', () {
      draft().edit('Mon brouillon');
      final outcome = draft().receiveShare(const SharedText(text: 'Colis bloqué'));
      expect(outcome, isA<ShareReplaced>());
      expect(container.read(draftProvider).text, 'Colis bloqué');

      draft().restore((outcome as ShareReplaced).previous);
      final state = container.read(draftProvider);
      expect(state.text, 'Mon brouillon');
      expect(state.shared, isFalse);
    });

    test('clearing the field forgets where the text came from', () {
      draft().receiveShare(const SharedText(text: 'Colis', sourceApp: 'com.whatsapp'));
      draft().edit('');
      expect(container.read(draftProvider).sourceApp, isNull);
      expect(container.read(draftProvider).shared, isFalse);
    });
  });
}
