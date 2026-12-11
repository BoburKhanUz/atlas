import 'package:atlas_mobile/core/network/user_messages.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_screen.dart';
import 'package:dio/dio.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'app_harness.dart';

/// The wardrobe's photos that are not items yet (docs/plan/B12.md): the
/// notice for a photo with no garment, deleting a photo, and a "Qayta
/// urinish" that fails.
void main() {
  setUpAll(loadAppFonts);

  JsonReply listed(List<Map<String, Object?>> uploads) => JsonReply(200, {'uploads': uploads, 'hasMore': false});
  final failed = acceptedUploadJson('new-1', state: 'failed', reason: 'ai_unavailable');
  final rejected = acceptedUploadJson('new-1', state: 'rejected', reason: 'no_garment');
  final tile = find.byKey(const Key('wardrobe.upload.new-1'));
  final notice = find.byKey(const Key('wardrobe.rejected'));

  /// The app on the wardrobe, whose first reads of the uploads get [uploads].
  Future<App> open(WidgetTester tester, List<FakeReply> uploads) async {
    final app = App(tester);
    app.h.backend.script(P.uploads, uploads);
    await app.start();
    return app;
  }

  SnackBar? snack(WidgetTester tester) {
    final f = find.byType(SnackBar);
    return f.evaluate().isEmpty ? null : tester.widget<SnackBar>(f);
  }

  String? snackText(WidgetTester tester) => switch (snack(tester)?.content) {
    final Text t => t.data,
    _ => null,
  };

  for (final (w, h, bottom, scale) in [(390.0, 844.0, 34.0, 1.6), (320.0, 568.0, 0.0, 1.0), (320.0, 568.0, 0.0, 1.6)]) {
    testWidgets('$w×$h at text $scale: the no-garment notice is whole, its two actions 48 pt and reachable', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await open(tester, [
        listed([rejected]),
      ]);
      expect(notice, findsOneWidget);
      expect(tester.takeException(), isNull);
      expect(
        find.descendant(of: notice, matching: find.textContaining('Rasm garderobga qo‘shilmadi.')),
        findsOneWidget,
      );
      for (final e in find.descendant(of: notice, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        final text = p.text.toPlainText();
        expect(p.didExceedMaxLines, isFalse, reason: '"$text": cut');
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"$text": no word split',
        );
      }
      for (final key in ['wardrobe.rejected.dismiss', 'wardrobe.rejected.add']) {
        final target = find.byKey(Key(key));
        await tester.ensureVisible(target);
        await tester.pump();
        final r = tester.getRect(target);
        expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: '$key: a 48 pt target');
        expect(r.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: '$key: on the screen');
        expect(r.right, lessThanOrEqualTo(w + 0.5), reason: '$key: not cut on the right');
      }
      expect(tile, findsNothing, reason: 'the photo is not shown');
      await app.tap(find.byKey(const Key('wardrobe.rejected.add')));
      await tester.pump(const Duration(seconds: 1)); // route transition done
      await app.settle();
      expect(find.byType(AddItemScreen), findsOneWidget, reason: '"Qaytadan suratga olish" opens the add screen');
    });
  }

  testWidgets('"Yopish" closes the notice; the photo was deleted on the server once, the notice does not return', (
    tester,
  ) async {
    final app = await open(tester, [
      listed([rejected]),
    ]);
    expect(notice, findsOneWidget);
    expect(app.h.backend.to('${P.wardrobe}/new-1').single.method, 'DELETE');
    await app.tap(find.byKey(const Key('wardrobe.rejected.dismiss')));
    expect(notice, findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('deleting a photo', () {
    testWidgets('asks first; "O‘chirish" deletes it and says so', (tester) async {
      final app = await open(tester, [
        listed([failed]),
      ]);
      expect(tile, findsOneWidget);
      await app.tap(find.byKey(const Key('wardrobe.upload.delete.new-1')));
      expect(find.text('Rasmni o‘chirasizmi?'), findsOneWidget);
      expect(app.h.backend.to('${P.wardrobe}/new-1'), isEmpty, reason: 'nothing sent before the answer');
      await app.tap(find.byKey(const Key('wardrobe.upload.confirmDelete')));
      expect(tile, findsNothing);
      expect(snackText(tester), 'Rasm o‘chirildi');
      expect(app.h.backend.to('${P.wardrobe}/new-1').single.method, 'DELETE');
    });

    testWidgets('"Bekor qilish": nothing is sent, the photo stays', (tester) async {
      final app = await open(tester, [
        listed([failed]),
      ]);
      await app.tap(find.byKey(const Key('wardrobe.upload.delete.new-1')));
      await app.tap(find.text('Bekor qilish'));
      expect(find.text('Rasmni o‘chirasizmi?'), findsNothing);
      expect(tile, findsOneWidget);
      expect(app.h.backend.to('${P.wardrobe}/new-1'), isEmpty);
      expect(snack(tester), isNull);
    });

    testWidgets('no connection: says so, the photo stays', (tester) async {
      final app = await open(tester, [
        listed([failed]),
      ]);
      app.item = (id, r) => r.method == 'DELETE' ? TransportFailure(DioExceptionType.connectionError) : null;
      await app.tap(find.byKey(const Key('wardrobe.upload.delete.new-1')));
      await app.tap(find.byKey(const Key('wardrobe.upload.confirmDelete')));
      expect(tile, findsOneWidget);
      expect(snackText(tester), UserMessages.apiUnreachable);
    });
  });

  testWidgets('"Qayta urinish" at the day\'s analysis limit: the limit text, the photo stays as it was', (
    tester,
  ) async {
    final app = await open(tester, [
      listed([failed]),
    ]);
    app.h.backend.script(P.retryUpload('new-1'), [
      JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'), headers: {'Retry-After': '3600'}),
    ]);
    await app.tap(find.byKey(const Key('wardrobe.upload.retry.new-1')));
    expect(snackText(tester), 'Bugungi limit tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.');
    expect(
      find.descendant(
        of: find.byKey(const Key('wardrobe.upload.status.new-1')),
        matching: find.text('Tahlil qilinmadi'),
      ),
      findsOneWidget,
    );
    expect(app.h.backend.calls(P.retryUpload('new-1')), 1);
  });
}
