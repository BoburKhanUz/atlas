import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:atlas_mobile/core/time/refresh_throttle.dart';
import 'package:atlas_mobile/features/wardrobe/data/background_remover.dart';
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
    await app.tap(find.byKey(const Key('item.delete')));
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    expect(app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'DELETE'), hasLength(1));
    await tester.pageBack();
    await app.settle();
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
    await tester.scrollUntilVisible(find.byKey(const Key('item.correction')), 200, scrollable: scroll);
    expect(find.descendant(of: detail, matching: find.text('Futbolka')), findsOneWidget);
    expect(find.descendant(of: detail, matching: find.text('Oq, To‘q ko‘k')), findsOneWidget);
    expect(find.byKey(const Key('item.correction')), findsOneWidget);
    expect(find.text('Ranglar: Oq → Oq, To‘q ko‘k'), findsOneWidget);
    await app.tap(find.byKey(const Key('item.delete')));
    expect(find.text('Kiyimni o‘chirasizmi?'), findsOneWidget);
    await app.tap(find.byKey(const Key('item.confirmDelete')));
    await tester.pump(const Duration(seconds: 1)); // route transition done
    expect(app.h.backend.to('${P.wardrobe}/a').where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.byType(ItemDetailScreen), findsNothing);
    expect(find.byKey(const Key('wardrobe.item.a')), findsNothing);
  });

  testWidgets('add: gallery → preview → upload → success → open the item', (tester) async {
    final app = App(tester);
    await app.start(
      wardrobe: (r) => r.method == 'POST' ? JsonReply(201, uploadJson('new-1')) : JsonReply(200, pageJson(['a'])),
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
    expect(find.byType(AddItemScreen), findsOneWidget);
    expect(app.picker.calls, isEmpty, reason: 'no permission prompt before the user chooses a source');
    await app.tap(find.byKey(const Key('add.gallery')));
    expect(find.byKey(const Key('add.preview')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.upload')));
    expect(find.byKey(const Key('add.completed')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.open')));
    expect(find.byWidgetPredicate((w) => w is ItemDetailScreen && w.id == 'new-1'), findsOneWidget);
  });

  testWidgets('add: a running upload can be cancelled, and back leaves the screen', (tester) async {
    final app = App(tester);
    var stored = false; // the server stores the item although the client cancelled
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(stored ? ['new-1', 'a'] : ['a']));
        stored = true;
        return JsonReply(201, uploadJson('new-1'));
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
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
    await app.tap(find.byKey(const Key('wardrobe.add')));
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
    await app.tap(find.byKey(const Key('wardrobe.add')));
    await app.tap(find.byKey(const Key('add.gallery')));
    final toggle = find.byKey(const Key('add.cutout'));
    expect(toggle, findsOneWidget);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    expect(find.bySemanticsLabel('Tanlangan rasm, foni olib tashlangan'), findsOneWidget);
    await app.tap(toggle);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
    expect(find.bySemanticsLabel('Tanlangan rasm'), findsOneWidget);
  });

  testWidgets('add: without background removal there is no switch', (tester) async {
    final app = App(tester);
    await app.start(overrides: [backgroundRemoverProvider.overrideWithValue(_Remover(null))]);
    await app.tap(find.byKey(const Key('wardrobe.add')));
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
        return posts == 1 ? TransportFailure(DioExceptionType.connectionError) : JsonReply(201, uploadJson('new-1'));
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(find.byKey(const Key('add.failure')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.retry')));
    expect(find.byKey(const Key('add.completed')), findsOneWidget);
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
            : JsonReply(201, uploadJson('new-1'));
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
    await app.tap(find.byKey(const Key('add.camera')));
    await app.tap(find.byKey(const Key('add.upload')));
    expect(tester.widget<Text>(find.byKey(const Key('add.failure'))).data, WardrobeMessages.uploadBusy);
    expect(find.textContaining('AI xizmati'), findsNothing);
    await app.tap(find.byKey(const Key('add.retry')));
    expect(find.byKey(const Key('add.completed')), findsOneWidget);
    final keys = app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST').map((r) => r.header('Idempotency-Key'));
    expect(keys.toSet(), hasLength(1));
  });

  testWidgets('add: a rejected photo explains why and offers another one', (tester) async {
    final app = App(tester, picker: FakePicker(result: photo())..result = null);
    app.picker.result = null;
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.add')));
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
      await app.start(
        wardrobe: (r) =>
            r.method == 'POST' ? JsonReply(201, uploadJson('new-1')) : JsonReply(200, pageJson(['a', 'b'])),
      );
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('wardrobe.item.a')));
      expect(tester.takeException(), isNull);
      app.router.pop();
      await app.settle();
      await tester.pump(const Duration(seconds: 1)); // route transition done
      await app.tap(find.byKey(const Key('wardrobe.add')));
      expect(tester.takeException(), isNull);
      await app.tap(find.byKey(const Key('add.gallery')));
      await app.tap(find.byKey(const Key('add.upload')));
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('add.completed')), findsOneWidget);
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
