// The image of a generated outfit item, read again when its bare signed URL
// is rejected: GeneratedItemImageController (one per wardrobe item).
import 'dart:async';

import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/logging/app_log.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/time/refresh_throttle.dart';
import 'package:atlas_mobile/core/widgets/signed_image.dart';
import 'package:atlas_mobile/features/outfits/data/outfits_repository.dart';
import 'package:atlas_mobile/features/outfits/presentation/generated_item_image_controller.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_images.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../wardrobe/wardrobe_fixtures.dart' show itemJson;

const _generatedUrl = '/api/v1/media/users/u1/top1_thumb.webp?exp=4102444800&sig=generated';
const _top1 = '/api/v1/wardrobe/items/top1';

/// The repository failing with something that is not an API failure (a bug
/// in a mapper, say).
class _BrokenRepository extends OutfitsRepository {
  _BrokenRepository(super.client);
  int calls = 0;

  @override
  Future<Never> itemImage(String itemId) async {
    calls++;
    throw StateError('mapper bug');
  }
}

void main() {
  final lines = <String>[];
  late void Function(String) sink;
  late LogPolicy policy;
  setUp(() {
    lines.clear();
    sink = AppLog.sink;
    policy = AppLog.policy;
    AppLog.sink = lines.add;
    AppLog.policy = LogPolicy.verbose;
  });
  tearDown(() {
    AppLog.sink = sink;
    AppLog.policy = policy;
  });

  /// A container on [h] with a controllable monotonic clock and delay.
  ({ProviderContainer c, List<(Duration, Completer<void>)> waits, void Function(Duration) advance}) start(
    SessionHarness h, {
    List<Override> overrides = const [],
  }) {
    var now = Duration.zero;
    final waits = <(Duration, Completer<void>)>[];
    final c = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        monotonicClockProvider.overrideWithValue(() => now),
        delayProvider.overrideWithValue((d) {
          final done = Completer<void>();
          waits.add((d, done));
          return done.future;
        }),
        ...overrides,
      ],
    );
    addTearDown(c.dispose);
    return (c: c, waits: waits, advance: (d) => now += d);
  }

  group('what is shown', () {
    test('before any rejection: the generated URL, cached as the item\'s thumbnail (never by URL)', () {
      const s = AsGenerated();
      final image = s.shown(itemId: 'top1', generatedUrl: _generatedUrl)!;
      expect(image.imageId, 'item:top1');
      expect(image.variant, ImageVariant.thumbnail);
      expect(image.url, _generatedUrl);
      expect(image.expiresAt, isNull, reason: 'a generated URL has no expiry: it is tried');
      expect(s.shown(itemId: 'top1', generatedUrl: null), isNull, reason: 'no URL: the placeholder');
    });

    test('read again: the stored image, whatever the generated URL; the item gone: nothing', () {
      final fresh = SignedImageRef(
        imageId: 'img-top1',
        url: '/fresh',
        expiresAt: DateTime.utc(2100),
        variant: ImageVariant.thumbnail,
      );
      expect(Reloaded(fresh).shown(itemId: 'top1', generatedUrl: _generatedUrl), same(fresh));
      expect(
        const Reloaded(null).shown(itemId: 'top1', generatedUrl: _generatedUrl),
        isNull,
        reason: 'the item has no image any more',
      );
      expect(const ItemGone().shown(itemId: 'top1', generatedUrl: _generatedUrl), isNull);
    });
  });

  test('a rejected URL: the item is read once and its fresh thumbnail is shown', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [
      JsonReply(200, {'item': itemJson('top1')}),
    ]);
    final (:c, :waits, advance: _) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    expect(c.read(provider), isA<AsGenerated>());
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1);
    final image = c.read(provider).shown(itemId: 'top1', generatedUrl: _generatedUrl)!;
    expect(image.imageId, 'img-top1');
    expect(image.variant, ImageVariant.thumbnail);
    expect(Uri.parse(image.url).queryParameters['sig'], 'sig-top1-t-zz', reason: 'the thumbnail\'s fresh URL');
    expect(waits, isEmpty);
  });

  test('the item was deleted (404): nothing is shown, and it is logged without the URL', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [JsonReply(404, errorBody('NOT_FOUND'))]);
    final (:c, waits: _, advance: _) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(c.read(provider), isA<ItemGone>());
    expect(lines.where((l) => l.contains('outfit item image not refreshed')), hasLength(1));
    expect(lines.join('\n'), isNot(contains('sig=')));
  });

  test('a 404 with another code (not NOT_FOUND): the item is not taken as gone', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [JsonReply(404, errorBody('INTERNAL'))]);
    final (:c, waits: _, advance: _) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(c.read(provider), isA<AsGenerated>());
    expect(lines.where((l) => l.contains('outfit item image not refreshed')), hasLength(1));
  });

  test('another server error: the generated URL stays (not "gone"), and it is logged', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [JsonReply(500, errorBody('INTERNAL'))]);
    final (:c, waits: _, advance: _) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(c.read(provider), isA<AsGenerated>());
    expect(lines.where((l) => l.contains('outfit item image not refreshed')), hasLength(1));
  });

  test('an unexpected exception (not an API failure) is caught and logged; the state is kept', () async {
    final h = SessionHarness(stored: pair(1));
    late _BrokenRepository broken;
    final (:c, waits: _, advance: _) = start(
      h,
      overrides: [
        outfitsRepositoryProvider.overrideWith((ref) => broken = _BrokenRepository(ref.watch(atlasApiClientProvider))),
      ],
    );
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(broken.calls, 1);
    expect(c.read(provider), isA<AsGenerated>());
    expect(lines.where((l) => l.contains('outfit item image not refreshed')), hasLength(1));
  });

  test('reports at once share one request; a report inside 30 s waits for the rest, then reads once more', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [
      JsonReply(200, {'item': itemJson('top1')}),
    ]);
    final (:c, :waits, :advance) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    c.listen(provider, (_, _) {});
    final controller = c.read(provider.notifier);
    controller
      ..reload()
      ..reload()
      ..reload();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1, reason: 'one request for reports made while it runs');
    advance(const Duration(seconds: 5));
    controller
      ..reload()
      ..reload();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1, reason: 'inside the interval: no request yet');
    expect(waits.map((w) => w.$1), [const Duration(seconds: 25)], reason: 'one wait for the rest of the interval');
    advance(const Duration(seconds: 25));
    waits.single.$2.complete();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 2, reason: 'the report is done when the interval is over');
  });

  test('two places showing the same item share its controller: one request, both see the fresh image', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [
      JsonReply(200, {'item': itemJson('top1')}),
    ]);
    final (:c, waits: _, advance: _) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    final seen = <GeneratedItemImageState>[];
    c.listen(provider, (_, s) => seen.add(s));
    c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1);
    expect(seen.single, isA<Reloaded>());
    expect(c.read(generatedItemImageProvider('bottom1')), isA<AsGenerated>(), reason: 'another item is its own');
  });

  test('closed while the item is being read: the late answer is dropped, nothing throws, no later read', () async {
    final h = SessionHarness(stored: pair(1));
    final gate = Gate();
    h.backend
      ..script(_top1, [
        JsonReply(200, {'item': itemJson('top1')}),
      ])
      ..gates[_top1] = gate;
    final (:c, :waits, :advance) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    final sub = c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1);
    sub.close(); // the image left the screen
    await pumpEventQueue();
    expect(c.exists(provider), isFalse, reason: 'disposed with its last listener');
    gate.open();
    await pumpEventQueue();
    // A new listener starts afresh (the generated URL), with its own throttle.
    c.listen(provider, (_, _) {});
    expect(c.read(provider), isA<AsGenerated>());
    expect(waits, isEmpty);
  });

  test('closed while a report waits for the interval: the wait ends without a request', () async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [
      JsonReply(200, {'item': itemJson('top1')}),
    ]);
    final (:c, :waits, :advance) = start(h);
    await h.session.restore();
    final provider = generatedItemImageProvider('top1');
    final sub = c.listen(provider, (_, _) {});
    c.read(provider.notifier).reload();
    await pumpEventQueue();
    advance(const Duration(seconds: 1));
    c.read(provider.notifier).reload(); // waits 29 s
    expect(waits, hasLength(1));
    sub.close();
    await pumpEventQueue();
    advance(const Duration(seconds: 29));
    waits.single.$2.complete();
    await pumpEventQueue();
    expect(h.backend.calls(_top1), 1);
  });

  testWidgets('a widget reused for another item shows that item\'s generated image, not the first one\'s reload', (
    tester,
  ) async {
    final h = SessionHarness(stored: pair(1));
    h.backend.script(_top1, [
      JsonReply(200, {'item': itemJson('top1')}),
    ]);
    final (:c, waits: _, advance: _) = start(h);
    await tester.runAsync(h.session.restore);
    Widget image(String itemId, String url) => UncontrolledProviderScope(
      container: c,
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: GeneratedItemImage(key: const Key('slot'), itemId: itemId, imageUrl: url),
      ),
    );
    SignedImageRef shown() => tester.widget<SignedImage>(find.byType(SignedImage)).image;

    await tester.pumpWidget(image('top1', _generatedUrl));
    await tester.runAsync(() async {
      c.read(generatedItemImageProvider('top1').notifier).reload();
      await pumpEventQueue();
    });
    await tester.pump();
    expect(shown().imageId, 'img-top1', reason: 'top1 read again');

    const bottomUrl = '/api/v1/media/users/u1/bottom1_thumb.webp?exp=4102444800&sig=generated-b';
    await tester.pumpWidget(image('bottom1', bottomUrl)); // the same widget, another item
    expect(shown().imageId, 'item:bottom1');
    expect(shown().url, bottomUrl);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 1)); // the image loads' own timeouts end
  });
}
