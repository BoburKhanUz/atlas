import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/wardrobe/data/background_remover.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import 'app_harness.dart';
import 'wardrobe_fixtures.dart';

/// The add flow (the owner's mockup `design/m5-add-item.png`) with the app's
/// real font, on a common phone and a small one, at text 1.0 and the app's
/// cap of 1.6: every step whole, its buttons 48 pt, its last button reachable.
void main() {
  setUpAll(loadAppFonts);

  /// No text inside [of] is split inside a word or cut by a line limit.
  void expectWholeIn(WidgetTester tester, Finder of, String step) {
    for (final e in find.descendant(of: of, matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      final text = p.text.toPlainText();
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" in $step: cut');
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"$text" in $step: no word split',
      );
    }
  }

  /// No text in the add screen is split inside a word or cut by a line limit.
  void expectWhole(WidgetTester tester, String step) => expectWholeIn(tester, find.byType(AddItemScreen), step);

  /// [key] can be scrolled to, is at least 48 pt tall and lies above the
  /// home indicator.
  Future<void> expectReachable(WidgetTester tester, String key, double screenBottom, String step) async {
    final target = find.byKey(Key(key));
    expect(target, findsOneWidget, reason: '$key in $step');
    await tester.ensureVisible(target);
    await tester.pump();
    final r = tester.getRect(target);
    expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: '$key in $step: a 48 pt target');
    expect(r.bottom, lessThanOrEqualTo(screenBottom + 0.5), reason: '$key in $step: above the home indicator');
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    group('$w×$h at text $scale', () {
      void setView(WidgetTester tester) {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      }

      Future<App> open(
        WidgetTester tester, {
        FakeReply? Function(SentRequest)? upload,
        List<Override> overrides = const [],
      }) async {
        setView(tester);
        final app = App(tester);
        await app.start(
          wardrobe: (r) =>
              r.method == 'POST' ? (upload?.call(r) ?? accepted('new-1')) : JsonReply(200, pageJson(const ['a'])),
          overrides: overrides,
        );
        await app.tap(find.byKey(const Key('wardrobe.add')));
        await tester.pump(const Duration(seconds: 1)); // route transition done
        await app.settle();
        return app;
      }

      testWidgets('choosing: the header, the illustration, both sources and the notes whole', (tester) async {
        await open(tester);
        expect(tester.takeException(), isNull);
        final back = tester.getRect(find.byKey(const Key('add.back')));
        expect(back.size, const Size(48, 48));
        expect(back.top, greaterThanOrEqualTo(top));
        // The title in the middle of the screen, not shortened.
        final title = tester.getRect(find.text('Kiyim qo‘shish'));
        expect(title.center.dx, moreOrLessEquals(w / 2, epsilon: 1));
        expectWhole(tester, 'choosing');
        // The two sources on screen without scrolling (the illustration gives
        // way on a short screen); with large text on a small phone, the camera.
        final sources = w == 320 && scale > 1 ? ['add.camera'] : ['add.camera', 'add.gallery'];
        for (final key in sources) {
          expect(tester.getRect(find.byKey(Key(key))).bottom, lessThanOrEqualTo(h - bottom), reason: '$key unscrolled');
        }
        await expectReachable(tester, 'add.camera', h - bottom, 'choosing');
        await expectReachable(tester, 'add.gallery', h - bottom, 'choosing');
        await tester.ensureVisible(find.byKey(const Key('add.aiDisclosure')));
        await tester.pump();
        expect(tester.getRect(find.byKey(const Key('add.aiDisclosure'))).bottom, lessThanOrEqualTo(h - bottom + 0.5));
      });

      testWidgets('the chosen photo with the background switch, then uploading with "Bekor qilish"', (tester) async {
        final app = await open(
          tester,
          overrides: [backgroundRemoverProvider.overrideWithValue(_Remover(fixtureBytes('plain_landscape.jpg')))],
        );
        await app.tap(find.byKey(const Key('add.gallery')));
        expect(find.byKey(const Key('add.cutout')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'preview');
        await expectReachable(tester, 'add.cutout', h - bottom, 'preview');
        await expectReachable(tester, 'add.upload', h - bottom, 'preview');
        await expectReachable(tester, 'add.another', h - bottom, 'preview');

        app.h.backend.gates[P.wardrobe] = Gate();
        await app.tap(find.byKey(const Key('add.upload')));
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'uploading');
        await expectReachable(tester, 'add.cancel', h - bottom, 'uploading');
        app.h.backend.gates.remove(P.wardrobe)?.open();
        await app.settle();
        await app.analysed();
      });

      testWidgets('sent: back in the wardrobe at once, the photo first, "Tahlil qilinmoqda…"', (tester) async {
        final app = await open(tester);
        app.h.backend.script(P.uploads, [
          JsonReply(200, {
            'uploads': [acceptedUploadJson('new-1')],
            'hasMore': false,
          }),
          JsonReply(200, {'uploads': <Object>[], 'hasMore': false}),
        ]);
        await app.tap(find.byKey(const Key('add.gallery')));
        await app.tap(find.byKey(const Key('add.upload')));
        await tester.pump(const Duration(seconds: 1)); // route transition done
        await app.settle();
        expect(app.location, AtlasRoutes.wardrobe);
        expect(find.byType(AddItemScreen), findsNothing);
        expect(tester.takeException(), isNull);
        final tile = find.byKey(const Key('wardrobe.upload.new-1'));
        expect(tile, findsOneWidget);
        expect(
          find.descendant(
            of: find.byKey(const Key('wardrobe.upload.status.new-1')),
            matching: find.text('Tahlil qilinmoqda…'),
          ),
          findsOneWidget,
        );
        final first = tester.getRect(tile);
        final item = tester.getRect(find.byKey(const Key('wardrobe.item.a')));
        expect((first.top, first.left < item.left), (item.top, true), reason: 'the upload first, in the first row');
        expectWholeIn(tester, tile, 'analysing');
        await expectReachable(tester, 'wardrobe.upload.delete.new-1', h - bottom, 'analysing');
        await app.analysed(); // still analysing: read again after the next wait
        expect(tile, findsOneWidget);
        await tester.pump(const Duration(seconds: 4));
        await app.settle();
        expect(tile, findsNothing, reason: 'analysed: the item now');
        expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
        expect(app.h.backend.calls(P.uploads), 3, reason: 'on opening, then after 2 s and 4 s');
      });

      testWidgets('a failed analysis: the tile\'s text, "Qayta urinish" analyses it again', (tester) async {
        final app = await open(tester);
        const text = 'Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.';
        app.h.backend.script(P.uploads, [
          JsonReply(200, {
            'uploads': [acceptedUploadJson('new-1', state: 'failed', reason: 'ai_unavailable', message: text)],
            'hasMore': false,
          }),
          JsonReply(200, {'uploads': <Object>[], 'hasMore': false}),
        ]);
        app.h.backend.script(P.retryUpload('new-1'), [
          JsonReply(202, {'upload': acceptedUploadJson('new-1')}),
        ]);
        await app.tap(find.byKey(const Key('add.camera')));
        await app.tap(find.byKey(const Key('add.upload')));
        await tester.pump(const Duration(seconds: 1)); // route transition done
        await app.analysed();
        final tile = find.byKey(const Key('wardrobe.upload.new-1'));
        expect(
          find.descendant(
            of: find.byKey(const Key('wardrobe.upload.status.new-1')),
            matching: find.text('Tahlil qilinmadi'),
          ),
          findsOneWidget,
        );
        expect(find.descendant(of: tile, matching: find.text(text)), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWholeIn(tester, tile, 'analysis failed');
        await expectReachable(tester, 'wardrobe.upload.retry.new-1', h - bottom, 'analysis failed');
        await expectReachable(tester, 'wardrobe.upload.delete.new-1', h - bottom, 'analysis failed');
        await app.tap(find.byKey(const Key('wardrobe.upload.retry.new-1')));
        expect(
          find.descendant(
            of: find.byKey(const Key('wardrobe.upload.status.new-1')),
            matching: find.text('Tahlil qilinmoqda…'),
          ),
          findsOneWidget,
        );
        expect(app.h.backend.calls(P.retryUpload('new-1')), 1);
        await app.analysed();
        expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
        expect(app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), hasLength(1), reason: 'not sent again');
      });

      testWidgets('a failed upload: the reason, "Qayta urinish" and another photo', (tester) async {
        final app = await open(tester, upload: (_) => TransportFailure(DioExceptionType.connectionError));
        await app.tap(find.byKey(const Key('add.camera')));
        await app.tap(find.byKey(const Key('add.upload')));
        expect(find.byKey(const Key('add.failure')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'failed');
        await expectReachable(tester, 'add.retry', h - bottom, 'failed');
        await expectReachable(tester, 'add.another', h - bottom, 'failed');
      });

      testWidgets('a refused photo: the reason and another photo', (tester) async {
        final app = await open(tester);
        app.picker.denied = true;
        await app.tap(find.byKey(const Key('add.camera')));
        expect(find.byKey(const Key('add.rejected')), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectWhole(tester, 'refused');
        await expectReachable(tester, 'add.pickAgain', h - bottom, 'refused');
      });
    });
  }

  testWidgets('the back button goes through the route: a running upload is cancelled, then the screen closes', (
    tester,
  ) async {
    final app = App(tester);
    var stored = false; // the server stores the item although the client cancelled
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(stored ? const ['new-1', 'a'] : const ['a']));
        stored = true;
        return accepted('new-1');
      },
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
    await app.tap(find.byKey(const Key('add.gallery')));
    app.h.backend.gates[P.wardrobe] = Gate();
    await app.tap(find.byKey(const Key('add.upload')));
    expect(find.byKey(const Key('add.cancel')), findsOneWidget);
    await app.tap(find.byKey(const Key('add.back')));
    app.h.backend.gates.remove(P.wardrobe)?.open();
    await tester.pumpAndSettle();
    expect(find.byType(AddItemScreen), findsNothing);
    expect(app.location, '/wardrobe');
    expect(app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), hasLength(1), reason: 'nothing resent');
    // The wardrobe reloaded (the server may have stored the item): it is shown.
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
  });

  testWidgets('opened on its own (a link, nothing below it), back cancels the upload and shows the wardrobe reloaded', (
    tester,
  ) async {
    final app = App(tester);
    var stored = false;
    await app.start(
      wardrobe: (r) {
        if (r.method != 'POST') return JsonReply(200, pageJson(stored ? const ['new-1', 'a'] : const ['a']));
        stored = true;
        return accepted('new-1');
      },
    );
    app.router.go(AtlasRoutes.wardrobeAdd);
    await app.settle();
    expect(app.router.canPop(), isFalse, reason: 'nothing below the screen');
    await app.tap(find.byKey(const Key('add.gallery')));
    app.h.backend.gates[P.wardrobe] = Gate();
    await app.tap(find.byKey(const Key('add.upload')));
    await app.tap(find.byKey(const Key('add.back')));
    final posts = app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST');
    expect(posts.single.options.cancelToken?.isCancelled, isTrue, reason: 'the upload is stopped, not left running');
    app.h.backend.gates.remove(P.wardrobe)?.open();
    await tester.pumpAndSettle();
    expect(app.location, '/wardrobe');
    expect(app.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), hasLength(1), reason: 'nothing resent');
    expect(find.byKey(const Key('wardrobe.item.new-1')), findsOneWidget);
  });

  testWidgets('the background switch: the whole card toggles it, read as one switch with its name', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = App(tester);
    await app.start(
      overrides: [backgroundRemoverProvider.overrideWithValue(_Remover(fixtureBytes('plain_landscape.jpg')))],
    );
    await app.tap(find.byKey(const Key('wardrobe.add')));
    await app.tap(find.byKey(const Key('add.gallery')));
    final toggle = find.byKey(const Key('add.cutout'));
    expect(tester.widget<Switch>(toggle).value, isTrue);
    expect(
      tester.getSemantics(toggle),
      isSemantics(
        label: 'Fonni olib tashlash\nTelefonning o‘zida bajariladi: rasm faqat yuklaganingizda yuboriladi.',
        hasToggledState: true,
        isToggled: true,
        hasTapAction: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
      ),
    );
    await app.tap(find.text('Fonni olib tashlash'));
    expect(tester.widget<Switch>(toggle).value, isFalse);
    await app.tap(find.text('Telefonning o‘zida bajariladi: rasm faqat yuklaganingizda yuboriladi.'));
    expect(tester.widget<Switch>(toggle).value, isTrue);
    semantics.dispose();
  });

  testWidgets('screen readers: each source one button by its name; the title a heading', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = App(tester);
    await app.start();
    await app.tap(find.byKey(const Key('wardrobe.add')));
    expect(find.bySemanticsLabel('Kamera'), findsOneWidget);
    expect(find.bySemanticsLabel('Galereyadan tanlash'), findsOneWidget);
    expect(
      tester.getSemantics(find.bySemanticsLabel('Galereyadan tanlash')),
      isSemantics(label: 'Galereyadan tanlash', isButton: true, hasTapAction: true),
    );
    expect(tester.getSemantics(find.text('Kiyim qo‘shish')), isSemantics(label: 'Kiyim qo‘shish', isHeader: true));
    semantics.dispose();
  });
}

class _Remover implements BackgroundRemover {
  _Remover(this.result);
  final Uint8List? result;

  @override
  Future<Uint8List?> cutout(Uint8List photo) async => result;
}
