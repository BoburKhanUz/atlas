import 'dart:convert';

import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/features/wardrobe/data/pending_upload_store.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/edit_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

/// Item 'a' with low confidence on fit and gender only.
const twoLow = {'category': 0.92, 'color': 0.9, 'fit': 0.15, 'gender': 0.3};

Finder inRow(String field, String text) =>
    find.descendant(of: find.byKey(Key('review.$field')), matching: find.text(text));

/// The app whose items have two low-confidence attributes; a PATCH applies
/// the changed fields, and a later GET answers the item as saved.
App appWithLowItem(WidgetTester tester) {
  final app = App(tester);
  final saved = <String, Map<String, Object?>>{};
  app.item = (id, r) {
    if (r.method == 'PATCH') {
      final changes = jsonDecode(r.bodyText) as Map<String, Object?>;
      final item = saved[id] = {
        ...itemJson(
          id,
          confidences: twoLow,
          correctionLog: [
            for (final e in changes.entries)
              {'field': e.key, 'from': '"regular"', 'to': jsonEncode(e.value), 'at': '2026-10-05T11:00:00.000Z'},
          ],
        ),
        ...changes,
      };
      return JsonReply(200, {'item': item});
    }
    return r.method == 'GET' ? JsonReply(200, {'item': saved[id] ?? itemJson(id, confidences: twoLow)}) : null;
  };
  return app;
}

void main() {
  /// Adds a photo from the empty wardrobe and waits for its analysis: the
  /// new item's tile.
  Future<void> addAnalysed(App app, WidgetTester tester) async {
    await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
    await app.tap(find.byKey(const Key('add.gallery')));
    await app.tap(find.byKey(const Key('add.upload')));
    await tester.pump(const Duration(seconds: 1)); // back in the wardrobe
    await app.analysed();
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
  }

  /// Scrolls the item page until [f] is built and on screen.
  Future<void> scrollTo(WidgetTester tester, Finder f) => tester.scrollUntilVisible(
    f,
    150,
    scrollable: find.descendant(of: find.byType(ItemDetailScreen), matching: find.byType(Scrollable)).first,
  );

  /// Opens the new item's page (its route transition done).
  Future<void> openNew(App app, WidgetTester tester) async {
    await app.tap(find.byKey(const Key('wardrobe.item.new-1')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ItemDetailScreen), findsOneWidget);
  }

  testWidgets('after the analysis: the new item\'s page asks to check; "To‘g‘ri" settles it without any request', (
    tester,
  ) async {
    final app = App(tester);
    await app.start(
      wardrobe: (r) => r.method == 'POST' ? accepted('new-1', confidences: twoLow) : JsonReply(200, pageJson(const [])),
    );
    await addAnalysed(app, tester);
    expect(find.byKey(const Key('wardrobe.review.new-1')), findsOneWidget, reason: 'the tile says "Tekshiring"');
    await openNew(app, tester);
    await scrollTo(tester, find.byKey(const Key('review.banner')));
    await scrollTo(tester, find.byKey(const Key('review.fit')));
    // The row to check has an amber dot read as its confidence.
    expect(
      find.descendant(
        of: find.byKey(const Key('review.fit')),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.label == 'Past ishonch'),
      ),
      findsOneWidget,
    );
    // A high confidence is not tagged: only what needs attention is.
    expect(inRow('category', 'Yuqori ishonch'), findsNothing);
    // API requests only: the page's photo loads as it scrolls into view.
    int apiCalls() => app.h.backend.sent.where((r) => !r.uri.path.startsWith('/api/v1/media/')).length;
    final sent = apiCalls();
    await app.reveal(inRow('fit', 'To‘g‘ri'), screen: ItemDetailScreen);
    await app.reveal(inRow('gender', 'To‘g‘ri'), screen: ItemDetailScreen);
    expect(find.byKey(const Key('review.banner')), findsNothing, reason: 'nothing left to check');
    expect(apiCalls(), sent, reason: 'acknowledgement is client-session-only');
  });

  testWidgets('after the analysis: "Tuzatish" on the new item opens the editor; Save → one PATCH', (tester) async {
    final app = appWithLowItem(tester);
    await app.start(
      wardrobe: (r) => r.method == 'POST' ? accepted('new-1', confidences: twoLow) : JsonReply(200, pageJson(const [])),
    );
    await addAnalysed(app, tester);
    await openNew(app, tester);
    await app.reveal(inRow('fit', 'Tuzatish'), screen: ItemDetailScreen);
    expect(find.byType(EditItemScreen), findsOneWidget);
    await app.reveal(find.byKey(const Key('edit.fit.slim')), screen: EditItemScreen);
    await app.reveal(find.byKey(const Key('edit.gender.female')), screen: EditItemScreen);
    await app.tap(find.byKey(const Key('edit.save')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(EditItemScreen), findsNothing);
    final patches = app.h.backend.to('${P.wardrobe}/new-1').where((r) => r.method == 'PATCH').toList();
    expect(patches, hasLength(1));
    expect(jsonDecode(patches.single.bodyText), {'fit': 'slim', 'gender': 'female'});
    await scrollTo(tester, inRow('fit', 'Siz tuzatgansiz'));
    expect(find.byKey(const Key('review.banner')), findsNothing, reason: 'both corrected');
  });

  testWidgets('detail: acknowledgement lasts for this visit only and is never sent', (tester) async {
    final app = appWithLowItem(tester);
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    final detail = find.byType(ItemDetailScreen);
    final scroll = find.descendant(of: detail, matching: find.byType(Scrollable));
    await app.reveal(inRow('fit', 'To‘g‘ri'), screen: ItemDetailScreen);
    expect(inRow('fit', 'To‘g‘ri'), findsNothing);
    // Confirmed: no warning takes the dot's place.
    expect(inRow('fit', 'Past ishonch'), findsNothing);
    app.router.pop();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.scrollUntilVisible(inRow('fit', 'To‘g‘ri'), 150, scrollable: scroll.first);
    expect(inRow('fit', 'To‘g‘ri'), findsOneWidget, reason: 'shown again on the next visit');
    // The photo of the second visit is still loading: let it finish.
    await app.settle();
    expect(app.h.backend.sent.where((r) => r.method == 'PATCH'), isEmpty);
  });

  testWidgets('editor: limits disable extra colours; failure keeps edits and offers Retry', (tester) async {
    final app = App(tester);
    var patches = 0;
    app.item = (id, r) {
      if (r.method != 'PATCH') return null;
      patches++;
      return patches == 1
          ? JsonReply(503, errorBody('INTERNAL_ERROR'))
          : JsonReply(200, {
              'item': {
                ...itemJson(id),
                'colors': ['white', 'navy', 'black'],
              },
            });
    };
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.b')));
    await app.tap(find.byKey(const Key('item.edit')));
    expect(find.byType(EditItemScreen), findsOneWidget);
    for (final c in ['black', 'red', 'green']) {
      await app.reveal(find.byKey(Key('edit.colors.$c')), screen: EditItemScreen);
    }
    final blue = tester.widget<LooklyChoicePill>(find.byKey(const Key('edit.colors.blue')));
    expect(blue.onTap, isNull, reason: 'at most 5 colours');
    await app.reveal(find.byKey(const Key('edit.colors.red')), screen: EditItemScreen);
    await app.reveal(find.byKey(const Key('edit.colors.green')), screen: EditItemScreen);
    await app.tap(find.byKey(const Key('edit.save')));
    expect(find.byKey(const Key('edit.failure')), findsOneWidget);
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(tester.widget<LooklyChoicePill>(find.byKey(const Key('edit.colors.black'))).selected, isTrue);
    await app.tap(find.byKey(const Key('edit.save')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(EditItemScreen), findsNothing);
    expect(patches, 2);
  });

  testWidgets('list: a low-confidence item shows a "check" badge', (tester) async {
    final app = App(tester);
    await app.start(
      wardrobe: (r) => JsonReply(200, {
        'items': [itemJson('a', confidences: twoLow), itemJson('b')],
        'nextCursor': null,
      }),
    );
    expect(find.byKey(const Key('wardrobe.review.a')), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.review.b')), findsNothing);
  });

  testWidgets('interrupted upload from an earlier run: notice, dismiss, and add again', (tester) async {
    final app = App(tester);
    app.h.kv.values[PendingUploadStore.keyFor('u1')] = PendingUpload(
      userId: 'u1',
      idempotencyKey: 'k-12345678',
      sha256: 'h',
      filename: 'IMG_0042.jpg',
      createdAt: DateTime.now().toUtc().subtract(const Duration(minutes: 3)),
    ).encode();
    await app.start(overrides: [processStartedAtProvider.overrideWithValue(DateTime.now().toUtc())]);
    expect(find.byKey(const Key('wardrobe.interrupted')), findsOneWidget);
    expect(
      tester.getRect(find.byKey(const Key('wardrobe.interrupted.dismiss'))).top,
      lessThan(tester.getRect(find.byKey(const Key('wardrobe.interrupted.add'))).top),
      reason: 'the order as before: "Yopish", then "Rasmni qayta qo‘shish"',
    );
    await app.tap(find.byKey(const Key('wardrobe.interrupted.add')));
    expect(find.byType(AddItemScreen), findsOneWidget);
    app.router.pop();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.tap(find.byKey(const Key('wardrobe.interrupted.dismiss')));
    expect(find.byKey(const Key('wardrobe.interrupted')), findsNothing);
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('layouts hold ($name): the new item\'s review and editor', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = appWithLowItem(tester);
      await app.start(
        wardrobe: (r) =>
            r.method == 'POST' ? accepted('new-1', confidences: lowConfidences) : JsonReply(200, pageJson(const [])),
      );
      await addAnalysed(app, tester);
      expect(tester.takeException(), isNull);
      await openNew(app, tester);
      await app.reveal(find.byKey(const Key('review.banner')), screen: ItemDetailScreen);
      expect(find.byKey(const Key('review.banner')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('item.edit')));
      expect(tester.takeException(), isNull);
      await app.reveal(find.byKey(const Key('edit.formality.formal')), screen: EditItemScreen);
      await app.tap(find.byKey(const Key('edit.save')));
      expect(tester.takeException(), isNull);
    });
  }
}
