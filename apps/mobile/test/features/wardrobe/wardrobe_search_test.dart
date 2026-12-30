import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/features/wardrobe/domain/item_search.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_item.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

/// The magnifier of the Wardrobe tab: the clothes whose name, category or
/// season holds every word typed.
void main() {
  WardrobeItem item({
    String category = 'shirt',
    String? subcategory = 'tshirt',
    List<String> colors = const ['white'],
    List<String> season = const ['summer'],
  }) => WardrobeItem(
    id: 'a',
    category: category,
    subcategory: subcategory,
    colors: colors,
    season: season,
    pattern: null,
    material: null,
    style: null,
    sleeveLength: null,
    fit: null,
    formality: null,
    gender: null,
    primaryImage: null,
    confidences: const {},
    wasCorrected: false,
    correctionLog: const [],
    images: const [],
    createdAt: DateTime.utc(2026),
    updatedAt: DateTime.utc(2026),
  );

  group('the rule', () {
    for (final (query, found) in [
      ('futbolka', true),
      ('FUTB', true),
      ('oq futbolka', true),
      ('futbolka oq', true),
      ('  oq  ', true),
      ('yoz', true),
      ('qora futbolka', false),
      ('shim', false),
    ]) {
      test('a white summer T-shirt and "$query": $found', () => expect(matchesItemSearch(item(), query), found));
    }

    test('every apostrophe finds a name written with ‘', () {
      final navy = item(colors: ['navy']);
      for (final mark in ["'", '’', 'ʻ', '‘', '`']) {
        expect(matchesItemSearch(navy, 'to${mark}q'), isTrue, reason: mark);
      }
    });
  });

  Finder tile(String id) => find.byKey(Key('wardrobe.item.$id'));
  final field = find.byKey(const Key('wardrobe.search.field'));

  Future<App> open(WidgetTester tester, FakeReply Function(SentRequest) wardrobe) async {
    final app = App(tester);
    await app.start(wardrobe: wardrobe);
    await app.tap(find.byKey(const Key('wardrobe.search')));
    expect(field, findsOneWidget);
    return app;
  }

  Map<String, Object?> page(List<(String, String)> items, {String? next}) => {
    'items': [for (final (id, category) in items) itemJson(id, category: category)],
    'nextCursor': next,
  };

  testWidgets('typing keeps the clothes that match; nothing found says so; closing shows all again', (tester) async {
    final app = await open(tester, (_) => JsonReply(200, page([('a', 'shirt'), ('b', 'pants')])));
    expect(tile('a'), findsOneWidget);
    expect(tile('b'), findsOneWidget, reason: 'nothing typed yet');

    await tester.enterText(field, 'shim');
    await app.settle();
    expect(tile('a'), findsNothing);
    expect(tile('b'), findsOneWidget);

    await tester.enterText(field, 'poyabzal');
    await app.settle();
    expect(find.byKey(const Key('wardrobe.search.none')), findsOneWidget);
    expect(find.text('Hech narsa topilmadi'), findsOneWidget);

    await app.tap(find.byKey(const Key('wardrobe.search.close')));
    expect(field, findsNothing);
    expect(tile('a'), findsOneWidget);
    expect(tile('b'), findsOneWidget);
  });

  testWidgets('a garment on a later page is found: the search reads every page', (tester) async {
    final asked = <String?>[];
    final app = await open(tester, (r) {
      final cursor = r.uri.queryParameters['cursor'];
      asked.add(cursor);
      return JsonReply(200, switch (cursor) {
        null => page([for (var i = 0; i < 12; i++) ('s$i', 'shirt')], next: 'p2'),
        'p2' => page([for (var i = 12; i < 24; i++) ('s$i', 'shirt')], next: 'p3'),
        _ => page([('b', 'pants')]),
      });
    });
    await tester.enterText(field, 'shim');
    for (var i = 0; i < 3; i++) {
      await app.settle();
    }
    expect(tile('b'), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.search.none')), findsNothing);
    expect(asked, [null, 'p2', 'p3'], reason: 'each page once');
  });

  testWidgets('a page that cannot be read: a way to try again, no endless requests, and never "nothing found"', (
    tester,
  ) async {
    var broken = true;
    var sent = 0;
    final app = await open(tester, (r) {
      if (r.uri.queryParameters['cursor'] == null) return JsonReply(200, page([('a', 'shirt')], next: 'p2'));
      sent++;
      return broken ? JsonReply(500, errorBody('INTERNAL_ERROR')) : JsonReply(200, page([('b', 'pants')]));
    });
    await tester.enterText(field, 'shim');
    await app.settle();
    await app.settle();
    expect(sent, 1);
    expect(find.byKey(const Key('wardrobe.search.none')), findsNothing);
    broken = false;
    await app.tap(find.text('Qayta urinish'));
    expect(tile('b'), findsOneWidget);
  });

  testWidgets('the wardrobe itself could not be read: only that is said, never "nothing found"', (tester) async {
    final app = App(tester);
    var broken = false;
    await app.start(
      wardrobe: (_) => broken ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, page([('a', 'shirt')])),
    );
    await app.tap(find.byKey(const Key('wardrobe.category.shirt')));
    broken = true;
    await app.tap(find.byKey(const Key('wardrobe.search')));
    await tester.enterText(field, 'poyabzal');
    await app.settle();
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.search.none')), findsNothing);
  });

  testWidgets('back closes the search, and the category open before it is back', (tester) async {
    final app = App(tester);
    await app.start(wardrobe: (_) => JsonReply(200, page([('a', 'shirt'), ('b', 'pants')])));
    String category() => app.container.read(wardrobeListProvider).category;
    await app.tap(find.byKey(const Key('wardrobe.category.shirt')));
    await app.tap(find.byKey(const Key('wardrobe.search')));
    expect(category(), 'all');
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(field, findsNothing);
    expect(tile('a'), findsOneWidget);
    expect(category(), 'shirt');
  });

  testWidgets('at 320×568 and 2× text the field and its button are whole', (tester) async {
    tester.view.physicalSize = const Size(320, 568) * 3;
    tester.view.devicePixelRatio = 3;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await open(tester, (_) => JsonReply(200, page([('a', 'shirt')])));
    final close = tester.getRect(find.byKey(const Key('wardrobe.search.close')));
    expect(close.shortestSide, greaterThanOrEqualTo(kAtlasMinTouchTarget));
    expect(close.right, lessThanOrEqualTo(320));
    expect(tester.getRect(field).right, lessThanOrEqualTo(close.left));
    expect(tester.takeException(), isNull);
  });
}
