import 'dart:async';
import 'dart:io' show SocketException;

import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/features/wardrobe/data/wardrobe_repository.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_delete_controller.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'wardrobe_fixtures.dart';

const _itemPath = '${P.wardrobe}/a';

/// A wardrobe repository whose delete fails with something that is not an
/// API failure (a bug in the app, not a refusal of the server).
class _BrokenDelete extends WardrobeRepository {
  _BrokenDelete(super.client);

  @override
  Future<void> delete(String id) async => throw StateError('a bug');
}

/// The app's providers on a fake backend, signed in as u1, with items a and
/// b in the wardrobe list and item a's page open (its delete notifier
/// listened to, as the screen does).
class _Detail {
  _Detail({List<Override> extra = const []}) {
    h.backend.handlers[P.wardrobe] = (_) => JsonReply(200, pageJson(['a', 'b']));
    h.backend.handlers[_itemPath] = (r) => deleteReply(r);
    c = ProviderContainer(overrides: [...appOverrides(h), ...extra]);
    addTearDown(c.dispose);
  }

  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  late ProviderSubscription<ItemDeleteState> screen;

  /// The reply to DELETE /wardrobe/items/a (default: deleted).
  FutureOr<FakeReply> Function(SentRequest r) deleteReply = (_) => JsonReply(200, {'ok': true});

  ItemDeleteController get ctl => c.read(itemDeleteControllerProvider('a').notifier);
  ItemDeleteState get state => c.read(itemDeleteControllerProvider('a'));
  int get deletes => h.backend.to(_itemPath).where((r) => r.method == 'DELETE').length;
  List<String> get listed => [for (final i in c.read(wardrobeListProvider).items) i.id];

  Future<void> open() async {
    await h.session.restore();
    c.listen(wardrobeListProvider, (_, _) {});
    for (var i = 0; i < 20 && listed.isEmpty; i++) {
      await pumpEventQueue();
    }
    expect(listed, ['a', 'b']);
    screen = c.listen(itemDeleteControllerProvider('a'), (_, _) {});
  }
}

void main() {
  test('nothing happens before the user asks', () async {
    final d = _Detail();
    await d.open();
    expect(d.state.status, ItemDeleteStatus.idle);
    expect(d.state.busy, isFalse);
    expect(d.state.failure, isNull);
    expect(d.deletes, 0);
  });

  test('deleted: one DELETE, the list drops the item, the outcome is "deleted"', () async {
    final d = _Detail();
    await d.open();
    final running = d.ctl.delete();
    expect(d.state.status, ItemDeleteStatus.deleting);
    expect(d.state.busy, isTrue);
    final outcome = await running;
    expect(outcome?.status, ItemDeleteStatus.deleted);
    expect(d.state.status, ItemDeleteStatus.deleted);
    expect(d.state.busy, isTrue, reason: 'edit and delete stay off once the item is gone');
    expect(d.deletes, 1);
    expect(d.listed, ['b']);
  });

  test('404 NOT_FOUND: already gone on the server, which is what the user wanted', () async {
    final d = _Detail();
    d.deleteReply = (_) => JsonReply(404, errorBody('NOT_FOUND'));
    await d.open();
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.deleted);
    expect(outcome?.failure, isNull);
    expect(d.state.status, ItemDeleteStatus.deleted);
    expect(d.listed, ['b']);
  });

  test('a refusal of the server: failed with its failure; the item stays; a new tap tries again', () async {
    final d = _Detail();
    var calls = 0;
    d.deleteReply = (_) => calls++ == 0 ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'ok': true});
    await d.open();
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.failed);
    expect(d.state.status, ItemDeleteStatus.failed);
    expect(d.state.busy, isFalse);
    expect(d.state.failure, isA<ApiHttpFailure>().having((f) => f.statusCode, 'statusCode', 500));
    expect(identical(outcome?.failure, d.state.failure), isTrue);
    expect(d.listed, ['a', 'b']);

    final again = await d.ctl.delete();
    expect(again?.status, ItemDeleteStatus.deleted);
    expect(d.deletes, 2);
    expect(d.listed, ['b']);
  });

  test('a 404 with another code is not "gone": failed', () async {
    final d = _Detail();
    d.deleteReply = (_) => JsonReply(404, errorBody('ROUTE_NOT_FOUND'));
    await d.open();
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.failed);
    expect(d.listed, ['a', 'b']);
  });

  test('no network: failed with the offline failure', () async {
    final d = _Detail();
    d.deleteReply = (_) => TransportFailure(DioExceptionType.connectionError, const SocketException('no route'));
    await d.open();
    d.h.network.online = false;
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.failed);
    expect(d.state.failure, isA<NoNetworkFailure>());
    expect(d.listed, ['a', 'b']);
  });

  test('a failure that is not from the server still ends in "failed", never stuck on deleting', () async {
    final d = _Detail(
      extra: [wardrobeRepositoryProvider.overrideWith((ref) => _BrokenDelete(ref.watch(atlasApiClientProvider)))],
    );
    await d.open();
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.failed);
    expect(d.state.failure, isA<UnexpectedErrorFailure>());
    expect(d.listed, ['a', 'b']);
  });

  test('the session ended during the delete: failed with the signed-out failure', () async {
    final d = _Detail();
    d.deleteReply = (_) => JsonReply(401, errorBody('UNAUTHORIZED'));
    d.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
    await d.open();
    final outcome = await d.ctl.delete();
    expect(outcome?.status, ItemDeleteStatus.failed);
    expect(outcome?.failure, isA<SessionEndedFailure>());
  });

  test('a second tap while deleting, or after the item is gone, sends nothing more', () async {
    final d = _Detail();
    final gate = d.h.backend.gates[_itemPath] = Gate();
    await d.open();
    final first = d.ctl.delete();
    await pumpEventQueue();
    expect(await d.ctl.delete(), isNull);
    expect(d.state.status, ItemDeleteStatus.deleting);
    gate.open();
    expect((await first)?.status, ItemDeleteStatus.deleted);
    expect(await d.ctl.delete(), isNull);
    expect(d.deletes, 1);
    expect(d.state.status, ItemDeleteStatus.deleted);
  });

  test('the page closes while the delete runs: the list still drops the item, then the notifier goes', () async {
    final d = _Detail();
    final gate = d.h.backend.gates[_itemPath] = Gate();
    await d.open();
    final running = d.ctl.delete();
    await pumpEventQueue();
    d.screen.close();
    await pumpEventQueue();
    expect(d.c.exists(itemDeleteControllerProvider('a')), isTrue, reason: 'kept while the request runs');
    gate.open();
    expect((await running)?.status, ItemDeleteStatus.deleted);
    expect(d.listed, ['b']);
    await pumpEventQueue();
    expect(d.c.exists(itemDeleteControllerProvider('a')), isFalse);
  });

  test('the app is torn down mid-request: the late answer touches no disposed state', () async {
    final d = _Detail();
    final gate = d.h.backend.gates[_itemPath] = Gate();
    await d.open();
    final running = d.ctl.delete();
    await pumpEventQueue();
    d.c.dispose();
    gate.open();
    expect(await running, isNull); // throws if the disposed notifier's state or ref is touched
  });

  test('the notifier is rebuilt mid-request (invalidated, not disposed): the answer still lands', () async {
    final d = _Detail();
    final gate = d.h.backend.gates[_itemPath] = Gate();
    await d.open();
    final running = d.ctl.delete();
    await pumpEventQueue();
    d.c.invalidate(itemDeleteControllerProvider('a'));
    await pumpEventQueue();
    expect(d.state.status, ItemDeleteStatus.idle);
    gate.open();
    expect((await running)?.status, ItemDeleteStatus.deleted);
    expect(d.state.status, ItemDeleteStatus.deleted);
    expect(d.listed, ['b']);
  });
}
