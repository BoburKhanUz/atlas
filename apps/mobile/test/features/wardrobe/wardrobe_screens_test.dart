import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:atlas_mobile/core/media/background_remover.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/time/refresh_throttle.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_controller.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_messages.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_screen.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

void main() {
  testWidgets('list: items in a grid, category chips; a chip filters through the contract parameter', (tester) async {
    final app = App(tester);
    await app.start();
    expect(find.byKey(const Key('wardrobe.item.a')), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.item.b')), findsOneWidget);
    // The category row scrolls sideways: bring "Poyabzal" into view first.
    final row = find
        .ancestor(of: find.byKey(const Key('wardrobe.category.all')), matching: find.byType(Scrollable))
        .first;
    await tester.drag(row, const Offset(-600, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('wardrobe.category.shoes')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump();
    expect(app.h.backend.to(P.wardrobe).last.uri.queryParameters['category'], 'shoes');
  });

  group('the M5 Wardrobe screen', () {
    testWidgets('the header counts the whole wardrobe, with "+" while more pages are not loaded', (tester) async {
      final app = App(tester);
      await app.start(
        wardrobe: (r) => r.uri.queryParameters['cursor'] == null
            ? JsonReply(200, pageJson(['a', 'b'], next: 'c2'))
            : JsonReply(500, errorBody('INTERNAL_ERROR')),
      );
      expect(tester.widget<Text>(find.byKey(const Key('wardrobe.count'))).data, '2+ ta');
      await app.reveal(find.byKey(const Key('wardrobe.loadMoreRetry')), screen: WardrobeScreen);
    });

    testWidgets('a failed first load shows the error with a retry', (tester) async {
      final app = App(tester);
      var calls = 0;
      await app.start(
        wardrobe: (r) => ++calls == 1 ? JsonReply(500, errorBody('INTERNAL_ERROR')) : JsonReply(200, pageJson(['a'])),
      );
      expect(find.byType(ErrorStateView), findsOneWidget);
      await app.tap(find.text('Qayta urinish'));
      expect(find.byKey(const Key('wardrobe.item.a')), findsOneWidget);
    });

    testWidgets('a category with no clothes says so, and its pill is the selected one for screen readers', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = App(tester);
      await app.start(
        wardrobe: (r) =>
            JsonReply(200, pageJson(r.uri.queryParameters['category'] == 'outerwear' ? const [] : ['a', 'b'])),
      );
      expect(
        tester.getSemantics(find.byKey(const Key('wardrobe.category.all'))),
        isSemantics(label: 'Hammasi', isButton: true, isSelected: true, hasTapAction: true),
      );
      await app.tap(find.byKey(const Key('wardrobe.category.outerwear')));
      expect(find.text('Bu toifada kiyim yo‘q'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const Key('wardrobe.category.outerwear'))),
        isSemantics(label: 'Ustki kiyim', isSelected: true, hasTapAction: true),
      );
      // "Hammasi" may have scrolled out of the row's view by now.
      expect(
        tester.getSemantics(find.byKey(const Key('wardrobe.category.all'), skipOffstage: false)),
        isSemantics(label: 'Hammasi', isSelected: false),
      );
      semantics.dispose();
    });

    testWidgets('each garment is one button for screen readers that opens it, and says when it needs a look', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      final app = App(tester);
      await app.start(
        wardrobe: (r) => JsonReply(200, {
          'items': [
            itemJson('a', confidences: {'category': 0.3}),
            itemJson('b'),
          ],
          'nextCursor': null,
        }),
      );
      final a = tester.getSemantics(find.byKey(const Key('wardrobe.item.a')));
      expect(a, isSemantics(isButton: true, hasTapAction: true));
      expect(a.label, endsWith(', tekshiring'));
      expect(tester.getSemantics(find.byKey(const Key('wardrobe.item.b'))).label, isNot(contains('tekshiring')));
      expect(
        tester.getSemantics(find.byKey(const Key('shell.addItem'))),
        isSemantics(label: 'Kiyim qo‘shish', isButton: true, hasTapAction: true),
      );
      semantics.dispose();
    });

    testWidgets('two garments to a row on a phone, three on a tablet', (tester) async {
      for (final (width, perRow) in [(390.0, 2), (800.0, 3)]) {
        tester.view.physicalSize = Size(width, 900);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final app = App(tester);
        await app.start(wardrobe: (r) => JsonReply(200, pageJson(['a', 'b'])));
        final a = tester.getRect(find.byKey(const Key('wardrobe.item.a')));
        final b = tester.getRect(find.byKey(const Key('wardrobe.item.b')));
        expect(b.top, a.top, reason: 'one row at $width');
        // Each tile takes its share of the row between the 20 pt margins and 12 pt gaps.
        expect(a.width, closeTo((width - 40 - 12 * (perRow - 1)) / perRow, 1), reason: '$perRow per row at $width');
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  testWidgets('empty wardrobe: explanation and an add action', (tester) async {
    final app = App(tester);
    await app.start(wardrobe: (r) => JsonReply(200, pageJson(const [])));
    expect(find.text('Garderob bo‘sh'), findsOneWidget);
    // The empty card is tall: bring its button to the middle (clear of the
    // floating tab bar) before tapping it.
    await app.reveal(find.text('Kiyim qo‘shish'), screen: WardrobeScreen);
    expect(find.byType(AddItemScreen), findsOneWidget);
  });

  testWidgets('offline: offline state with retry', (tester) async {
    final app = App(tester);
    app.h.network.online = false;
    await app.start(wardrobe: (r) => TransportFailure(DioExceptionType.connectionError));
    expect(find.text('Internet aloqasi yo‘q', skipOffstage: false), findsWidgets);
  });

  testWidgets('item detail: a deleted item says so at once, with one request (no background retries)', (tester) async {
    final app = App(tester);
    var gets = 0;
    app.item = (id, r) {
      if (id != 'a' || r.method != 'GET') return null;
      gets++;
      return JsonReply(404, errorBody('NOT_FOUND'));
    };
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Kiyim topilmadi'), findsOneWidget);
    await tester.pump(const Duration(seconds: 40));
    await app.settle();
    expect(gets, 1, reason: 'a deleted item is not asked for again behind the user\'s back');
  });

  testWidgets('item detail: a background reload (expired photo) keeps the page; a failed one does not replace it', (
    tester,
  ) async {
    final app = App(tester);
    var gets = 0;
    app.item = (id, r) {
      if (id != 'a' || r.method != 'GET') return null;
      return ++gets == 1 ? JsonReply(200, {'item': itemJson('a')}) : JsonReply(500, errorBody('INTERNAL_ERROR'));
    };
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byKey(const Key('item.name')), findsOneWidget);
    final held = app.h.backend.gates['${P.wardrobe}/a'] = Gate();
    // What the page does when the photo's signed URL expires.
    app.container.invalidate(wardrobeItemProvider('a'));
    await app.settle();
    expect(app.h.backend.calls('${P.wardrobe}/a'), 2, reason: 'the reload was sent');
    expect(find.byKey(const Key('item.name')), findsOneWidget, reason: 'no skeleton while it reloads');
    held.open();
    await app.settle();
    expect(find.byKey(const Key('item.name')), findsOneWidget, reason: 'a failed reload keeps what is shown');
    expect(find.byType(ErrorStateView), findsNothing);
  });

  testWidgets('item detail: a failed load shows the error and retries only when asked', (tester) async {
    final app = App(tester);
    var gets = 0;
    app.item = (id, r) {
      if (id != 'a' || r.method != 'GET') return null;
      return ++gets == 1 ? JsonReply(500, errorBody('INTERNAL_ERROR')) : JsonReply(200, {'item': itemJson('a')});
    };
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ErrorStateView), findsOneWidget);
    await tester.pump(const Duration(seconds: 40));
    await app.settle();
    expect(gets, 1);
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.calls('${P.wardrobe}/a'), 2, reason: 'the reload was sent');
    expect(find.byType(ErrorStateView), findsNothing);
  });

  testWidgets('item detail: an expired photo reloads the item at most once per interval (no loop)', (tester) async {
    final app = App(tester);
    final waits = <(Duration, Completer<void>)>[];
    var gets = 0;
    // Every answer is freshly signed but already expired (a clock far off).
    app.item = (id, r) {
      if (id != 'a' || r.method != 'GET') return null;
      gets++;
      final json = itemJson('a', expiresAt: DateTime.now().toUtc().subtract(const Duration(minutes: 5)));
      return JsonReply(200, {'item': jsonDecode(jsonEncode(json).replaceAll('-zz', '-zz$gets'))});
    };
    await app.start(
      overrides: [
        delayProvider.overrideWithValue((d) {
          final done = Completer<void>();
          waits.add((d, done));
          return done.future;
        }),
      ],
    );
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    for (var i = 0; i < 5; i++) {
      await app.settle();
    }
    expect(gets, 2, reason: 'the detail load + one reload, not one per report');
    expect(waits, hasLength(1), reason: 'the next report waits for the interval');
  });

  testWidgets('a failed next page: the footer retry loads that page', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3); // a phone: the add button sits below the footer
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = App(tester);
    var nextFails = true;
    await app.start(
      wardrobe: (r) => r.uri.queryParameters['cursor'] == null
          ? JsonReply(200, pageJson(['a'], next: 'cur-2'))
          : nextFails
          ? JsonReply(500, errorBody('INTERNAL'))
          : JsonReply(200, pageJson(['b'])),
    );
    final retry = find.byKey(const Key('wardrobe.loadMoreRetry'));
    expect(retry, findsOneWidget);
    nextFails = false;
    await app.tap(retry);
    expect(find.byKey(const Key('wardrobe.item.b')), findsOneWidget);
    expect(retry, findsNothing);
  });

  testWidgets('a failed refresh keeps the items, says so, and its retry reloads them', (tester) async {
    final app = App(tester);
    var fail = false;
    await app.start(wardrobe: (r) => fail ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, pageJson(['a'])));
    fail = true;
    unawaited(app.container.read(wardrobeListProvider.notifier).refresh());
    await app.settle();
    expect(find.byKey(const Key('wardrobe.item.a')), findsOneWidget);
    expect(find.byKey(const Key('refreshFailed')), findsOneWidget);
    expect(find.byKey(const Key('wardrobe.loadMoreRetry')), findsNothing, reason: 'not a next-page failure');
    fail = false;
    await app.tap(find.byKey(const Key('refreshFailed.retry')));
    expect(find.byKey(const Key('refreshFailed')), findsNothing);
  });

  testWidgets('item detail: leaving while the delete is in flight still removes the item from the list', (
    tester,
  ) async {
    final app = App(tester);
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    final gate = app.h.backend.gates['${P.wardrobe}/a'] = Gate();
    await app.tap(find.byKey(const Key('item.more')));
    await app.tap(find.byKey(const Key('item.delete')));
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    expect(app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'DELETE'), hasLength(1));
    await app.tap(find.byKey(const Key('item.back')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    expect(find.byType(ItemDetailScreen), findsNothing);
    gate.open();
    await app.settle();
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('wardrobe.item.a')), findsNothing);
    expect(find.byKey(const Key('wardrobe.item.b')), findsOneWidget);
  });

  testWidgets('item detail: attributes, corrections, delete with confirmation', (tester) async {
    final app = App(tester);
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.item.a')));
    expect(find.byWidgetPredicate((w) => w is ItemDetailScreen && w.id == 'a'), findsOneWidget);
    final detail = find.byType(ItemDetailScreen);
    final scroll = find.descendant(of: detail, matching: find.byType(Scrollable));
    await app.reveal(find.byKey(const Key('item.all')), screen: ItemDetailScreen);
    await tester.scrollUntilVisible(find.byKey(const Key('item.correction')), 200, scrollable: scroll);
    expect(find.descendant(of: detail, matching: find.text('Futbolka')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('Oq, To‘q ko‘k')), findsOneWidget);
    expect(find.byKey(const Key('item.correction')), findsOneWidget);
    expect(find.text('Ranglar: Oq → Oq, To‘q ko‘k'), findsOneWidget);
    await app.tap(find.byKey(const Key('item.more')));
    await app.tap(find.byKey(const Key('item.delete')));
    expect(find.text('Kiyimni o‘chirasizmi?'), findsOneWidget);
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    expect(app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(find.byKey(const Key('wardrobe.item.a')), findsNothing);
  });

  testWidgets('add: gallery → preview → upload → back in the wardrobe → analysed → open the item', (tester) async {
    final app = App(tester);
    await app.start(wardrobe: (r) => r.method == 'POST' ? accepted('new-1') : JsonReply(200, pageJson(['a'])));
    await app.tap(find.byKey(const Key('shell.addItem')));
    expect(find.byType(AddItemScreen), findsOneWidget);
    expect(app.picker.calls, isEmpty, reason: 'no permission prompt before the user chooses a source');
    await app.tap(find.byKey(const Key('add.gallery')));
    expect(find.byKey(const Key('add.preview')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.upload')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    await app.settle();
    expect(app.location, AtlasRoutes.wardrobe, reason: 'no waiting for the analysis');
    expect(find.byKey(const Key('wardrobe.upload.new-1')), findsOneWidget);
    await app.analysed();
    expect(find.byKey(const Key('wardrobe.upload.new-1')), findsNothing);
    await app.tap(find.byKey(const Key('wardrobe.item.new-1')));
    expect(find.byWidgetPredicate((w) => w is ItemDetailScreen && w.id == 'new-1'), findsOneWidget);
  });

  testWidgets('add: a running upload can be cancelled, and back leaves the screen', (tester) async {
    final app = App(tester);
    var stored = false; // the server stores the item although the client cancelled
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(stored ? ['new-1', 'a'] : ['a']));
        stored = true;
        return accepted('new-1');
      },
    );
    await app.tap(find.byKey(const Key('shell.addItem')));
    await app.tap(find.byKey(const Key('add.gallery')));
    app.h.backend.gates[P.wardrobe] = Gate();
    await app.tap(find.byKey(const Key('add.upload')));
    expect(find.byKey(const Key('add.cancel')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.cancel')));
    expect(find.byKey(const Key('add.retry')), findsOneWidget);
    expect(find.text(WardrobeMessages.uploadCancelled), findsOneWidget);
    // Upload again, then press back while it runs: it is cancelled and the screen closes.
    await app.tap(find.byKey(const Key('add.retry')));
    expect(find.byKey(const Key('add.cancel')), findsOneWidget);
    await tester.binding.handlePopRoute();
    app.h.backend.gates.remove(P.wardrobe)?.open();
    await tester.pumpAndSettle();
    expect(app.location, '/wardrobe');
    expect(find.byType(AddItemScreen), findsNothing);
    expect(app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), hasLength(2), reason: 'nothing resent');
    // The wardrobe reloaded: the item the server stored is shown.
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
  });

  testWidgets('add: back while the photo is being prepared leaves the screen', (tester) async {
    final app = App(tester);
    final held = Completer<Uint8List?>();
    await app.start(overrides: [backgroundRemoverProvider.overrideWithValue(_HeldRemover(held))]);
    await app.tap(find.byKey(const Key('shell.addItem')));
    await app.tap(find.byKey(const Key('add.gallery')));
    expect(app.container.read(addItemControllerProvider).phase, AddPhase.preparing);
    await tester.binding.handlePopRoute();
    await app.settle();
    await tester.pump(const Duration(seconds: 1)); // route transition done
    expect(find.byType(AddItemScreen), findsNothing);
    expect(app.location, '/wardrobe');
    held.complete(null); // the late result is dropped
    await app.settle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('add: background removed on the phone; the switch brings back the original', (tester) async {
    final app = App(tester);
    await app.start(
      overrides: [backgroundRemoverProvider.overrideWithValue(_Remover(fixtureBytes('plain_landscape.jpg')))],
    );
    await app.tap(find.byKey(const Key('shell.addItem')));
    await app.tap(find.byKey(const Key('add.gallery')));
    final toggle = find.byKey(const Key('add.cutout'));
    expect(toggle, findsOneWidget);
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(find.bySemanticsLabel('Tanlangan rasm, foni olib tashlangan'), findsOneWidget);
    await app.tap(toggle);
    expect(tester.widget<Switch>(toggle).value, isFalse);
    expect(find.bySemanticsLabel('Tanlangan rasm'), findsOneWidget);
  });

  testWidgets('add: without background removal there is no switch', (tester) async {
    final app = App(tester);
    await app.start(overrides: [backgroundRemoverProvider.overrideWithValue(_Remover(null))]);
    await app.tap(find.byKey(const Key('shell.addItem')));
    await app.tap(find.byKey(const Key('add.gallery')));
    expect(find.byKey(const Key('add.preview')), findsOneWidget);
    expect(find.byKey(const Key('add.cutout')), findsNothing);
  });

  testWidgets('add: network failure shows Retry; Retry succeeds with the same key', (tester) async {
    final app = App(tester);
    var posts = 0;
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(const []));
        posts++;
        return posts == 1 ? TransportFailure(DioExceptionType.connectionError) : accepted('new-1');
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(find.byKey(const Key('add.failure')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.retry')));
    await tester.pump(const Duration(seconds: 1)); // back in the wardrobe
    await app.analysed();
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
    final keys = app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST').map((r) => r.header('Idempotency-Key'));
    expect(keys.toSet(), hasLength(1));
  });

  testWidgets('add: with ten photos already being analysed, says so; Retry later sends the same upload', (
    tester,
  ) async {
    final app = App(tester);
    var posts = 0;
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(const []));
        posts++;
        return posts == 1
            ? JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '30'})
            : accepted('new-1');
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(
      tester.widget<Text>(find.byKey(const Key('add.failure'))).data,
      'Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.',
    );
    await app.tap(find.byKey(const Key('add.retry')));
    await tester.pump(const Duration(seconds: 1)); // back in the wardrobe
    await app.analysed();
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
    final keys = app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST').map((r) => r.header('Idempotency-Key'));
    expect(keys.toSet(), hasLength(1));
  });

  testWidgets('add: a busy server is said to be busy (not "the AI is down"); Retry sends the same upload', (
    tester,
  ) async {
    final app = App(tester);
    var posts = 0;
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(const []));
        posts++;
        return posts == 1
            ? JsonReply(503, errorBody('AI_UNAVAILABLE'), headers: {'Retry-After': '15'})
            : accepted('new-1');
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(tester.widget<Text>(find.byKey(const Key('add.failure'))).data, WardrobeMessages.uploadBusy);
    expect(find.textContaining('AI xizmati'), findsNothing);
    await app.tap(find.byKey(const Key('add.retry')));
    await tester.pump(const Duration(seconds: 1)); // back in the wardrobe
    await app.analysed();
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
    final keys = app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST').map((r) => r.header('Idempotency-Key'));
    expect(keys.toSet(), hasLength(1));
  });

  testWidgets('add: a full free wardrobe (403 WARDROBE_LIMIT_REACHED) says so; not retried, no other photo offered', (
    tester,
  ) async {
    final app = App(tester);
    await app.start(
      wardrobe: (r) => r.method == 'POST'
          ? JsonReply(
              403,
              errorBody(
                'WARDROBE_LIMIT_REACHED',
                error: 'Backend matni',
                details: [
                  {'path': 'limit', 'message': '250'},
                ],
              ),
            )
          : JsonReply(200, pageJson(const [])),
    );
    await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(
      tester.widget<Text>(find.byKey(const Key('add.rejected'))).data,
      'Bepul garderobga 250 tagacha kiyim qo‘shish mumkin, Premium’da bu cheklov yo‘q. '
      'Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.',
    );
    expect(find.byKey(const Key('add.failure')), findsNothing, reason: 'not a generic failure');
    expect(find.byKey(const Key('add.retry')), findsNothing);
    expect(find.byKey(const Key('add.pickAgain')), findsNothing, reason: 'another photo would be refused too');
    await tester.pump(const Duration(minutes: 1));
    await app.settle();
    expect(app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), hasLength(1), reason: 'sent once');
  });

  testWidgets('add: a rejected photo explains why and offers another one', (tester) async {
    final app = App(tester, picker: FakePicker(result: photo())..result = null);
    app.picker.result = null;
    await app.start();
    await app.tap(find.byKey(const Key('shell.addItem')));
    app.picker.denied = true;
    await app.tap(find.byKey(const Key('add.camera')));
    expect(find.textContaining('Kameraga ruxsat berilmagan'), findsOneWidget);
    await app.tap(find.byKey(const Key('add.pickAgain')));
    expect(find.byKey(const Key('add.camera')), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('layouts hold ($name): list, detail, add flow', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = App(tester);
      await app.start(wardrobe: (r) => r.method == 'POST' ? accepted('new-1') : JsonReply(200, pageJson(['a', 'b'])));
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('wardrobe.item.a')));
      expect(tester.takeException(), isNull);
      app.router.pop();
      await app.settle();
      await tester.pump(const Duration(seconds: 1)); // route transition done
      await app.tap(find.byKey(const Key('shell.addItem')));
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('add.gallery')));
      await app.tap(find.byKey(const Key('add.upload')));
      expect(tester.takeException(), isNull);
      await tester.pump(const Duration(seconds: 1)); // back in the wardrobe
      await app.settle();
      expect(find.byKey(const Key('wardrobe.upload.new-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await app.analysed();
      expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

class _HeldRemover implements BackgroundRemover {
  _HeldRemover(this.result);
  final Completer<Uint8List?> result;

  @override
  Future<Uint8List?> cutout(Uint8List photo) => result.future;
}

class _Remover implements BackgroundRemover {
  _Remover(this.result);
  final Uint8List? result;

  @override
  Future<Uint8List?> cutout(Uint8List photo) async => result;
}
