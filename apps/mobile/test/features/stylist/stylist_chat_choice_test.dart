import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/features/stylist/presentation/conversation_list_controller.dart';
import 'package:atlas_mobile/features/stylist/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'stylist_fixtures.dart';

/// Which conversation the Stylist tab shows.
void main() {
  late SessionHarness h;
  late ProviderContainer c;
  late List<String> ids;
  var broken = false;

  setUp(() {
    ids = ['c1', 'c2'];
    broken = false;
    h = SessionHarness(stored: pair(1));
    h.backend.handlers[P.conversations] = (_) =>
        broken ? JsonReply(500, errorBody('INTERNAL_ERROR')) : JsonReply(200, conversationsJson(ids));
    c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
  });

  Future<void> read() async {
    for (var i = 0; i < 50; i++) {
      await pumpEventQueue();
    }
  }

  Future<void> open() async {
    await h.session.restore();
    c.listen(stylistChatProvider, (_, _) {});
    await read();
  }

  String? shown() => c.read(stylistChatProvider);

  test('nothing until the list is read, then the latest conversation', () async {
    await h.session.restore();
    c.listen(stylistChatProvider, (_, _) {});
    expect(shown(), isNull);
    await read();
    expect(shown(), 'c1');
  });

  test('no conversation yet: a new chat', () async {
    ids = [];
    await open();
    expect(isNewChatKey(shown()!), isTrue);
  });

  test('the shown one stays when another becomes the latest', () async {
    await open();
    ids = ['c2', 'c1'];
    await c.read(conversationListProvider.notifier).refresh();
    expect(c.read(conversationListProvider).conversations.first.id, 'c2');
    expect(shown(), 'c1');
  });

  test('another is opened; each new chat is a chat of its own', () async {
    await open();
    final choice = c.read(stylistChatProvider.notifier)..open('c2');
    expect(shown(), 'c2');
    choice.startNew();
    final first = shown()!;
    choice.startNew();
    expect(isNewChatKey(first), isTrue);
    expect(isNewChatKey(shown()!), isTrue);
    expect(shown(), isNot(first));
  });

  test('a list that failed to load shows none; a new chat can be started, and stays when the list comes', () async {
    broken = true;
    await open();
    expect(c.read(conversationListProvider).status, ConversationListStatus.failed);
    expect(shown(), isNull);
    c.read(stylistChatProvider.notifier).startNew();
    final chat = shown();
    expect(isNewChatKey(chat!), isTrue);
    broken = false;
    await c.read(conversationListProvider.notifier).refresh();
    expect(shown(), chat);
  });

  test('the conversation of a user who signed out is not shown to the next one', () async {
    h.backend.handlers['/api/v1/auth/logout'] = (_) => JsonReply(200, {'ok': true});
    await open();
    c.read(stylistChatProvider.notifier).open('c2');
    await c.read(sessionControllerProvider).logout();
    await read();
    expect(shown(), isNot('c2'));
  });
}
