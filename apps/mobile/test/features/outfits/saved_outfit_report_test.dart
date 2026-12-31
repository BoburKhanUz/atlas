import 'dart:convert';

import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_detail_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai_report/ai_report_fixtures.dart';
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'outfit_detail_screen_test.dart' show DetailApp, outfitJson;

/// "Shikoyat qilish" in a saved outfit's "Nega mos?" (docs/plan/R4.md): only
/// when the server marked the explanation as the stylist's; the mark once
/// reported, from the server's `reported` on every read.

Finder _key(String k) => find.byKey(Key(k));

const _path = '/api/v1/outfits/o1';

/// Opens the "…" menu, where the report is.
Future<void> _menu(DetailApp app) => app.tap(_key('outfitDetail.more'));

Future<void> _closeMenu(DetailApp app) async {
  await app.tester.tapAt(const Offset(10, 60));
  await app.settle();
}

void main() {
  testWidgets('the stylist\'s explanation offers it; sent, the mark stays through a rename and a reload', (
    tester,
  ) async {
    final app = DetailApp(tester);
    var reported = false;
    app.detail = () => outfitJson(byStylist: true, reported: reported);
    app.h.backend.handlers[P.aiReports] = (_) {
      reported = true;
      return reportStored(kind: 'saved_outfit');
    };
    await app.open();
    await _menu(app);
    expect(_key('outfitDetail.why.report'), findsOneWidget);
    await app.tap(_key('outfitDetail.why.report'));
    await app.tap(_key('aiReport.reason.dangerous'));
    await tester.enterText(_key('aiReport.note'), 'Qishda bunday kiyib bo‘lmaydi.');
    await tester.pump();
    await app.tap(_key('aiReport.send'));
    expect(jsonDecode(app.h.backend.to(P.aiReports).single.bodyText), {
      'kind': 'saved_outfit',
      'id': 'o1',
      'reason': 'dangerous',
      'note': 'Qishda bunday kiyib bo‘lmaydi.',
    });
    expect(find.text(aiReportSentNotice), findsOneWidget);
    await _menu(app);
    expect(_key('outfitDetail.why.report'), findsNothing);
    expect(_key('outfitDetail.why.reported'), findsOneWidget);
    // A rename answers the row only: the mark stays.
    await _closeMenu(app);
    await app.choose('rename');
    await tester.enterText(_key('outfitDetail.nameField'), 'Dushanba');
    await app.tap(_key('outfitDetail.nameSave'));
    expect(app.patches, [
      {'name': 'Dushanba'},
    ]);
    await _menu(app);
    expect(_key('outfitDetail.why.reported'), findsOneWidget);
  });

  testWidgets('an explanation the server did not mark (the engine\'s, or saved before R4): no button', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    await app.reveal(_key('outfitDetail.why'));
    await _menu(app);
    expect(_key('outfitDetail.why.report'), findsNothing);
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('marked but without an explanation: nothing to report', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(byStylist: true, explanation: null);
    await app.open();
    await _menu(app);
    expect(find.text('Shikoyat qilish'), findsNothing);
  });

  testWidgets('reported before: the page opens with the mark', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(byStylist: true, reported: true);
    await app.open();
    await _menu(app);
    expect(_key('outfitDetail.why.reported'), findsOneWidget);
    expect(_key('outfitDetail.why.report'), findsNothing);
  });

  testWidgets('a read answered before the report was stored still shows the mark', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(byStylist: true);
    app.h.backend.script(P.aiReports, [reportAlreadyThere(kind: 'saved_outfit')]);
    await app.open();
    await _menu(app);
    await app.tap(_key('outfitDetail.why.report'));
    await app.tap(_key('aiReport.reason.other'));
    await app.tap(_key('aiReport.send'));
    await _menu(app);
    expect(_key('outfitDetail.why.reported'), findsOneWidget);
    await _closeMenu(app);
    // Back from a garment's page the outfit is read again; this read still
    // says "reported: false" (it raced the report): the mark stays.
    // First the notice over the garments goes.
    await tester.pump(const Duration(seconds: 10));
    await app.settle();
    final before = app.gets;
    await app.tap(_key('outfitDetail.item.bottom1'));
    await app.tap(_key('item.back'));
    expect(app.gets, before + 1);
    await _menu(app);
    expect(_key('outfitDetail.why.reported'), findsOneWidget);
  });

  testWidgets('the outfit is gone (NOT_FOUND, deleted on another phone): the page reads it and closes', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(byStylist: true);
    app.h.backend.script(P.aiReports, [reportGone()]);
    await app.open();
    await _menu(app);
    final gets = app.gets;
    await app.tap(_key('outfitDetail.why.report'));
    await app.tap(_key('aiReport.reason.wrong'));
    app.h.backend.handlers[_path] = (_) => JsonReply(404, errorBody('NOT_FOUND'));
    await app.tap(_key('aiReport.send'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(app.h.backend.to(_path).length, greaterThan(gets));
    expect(find.byType(OutfitDetailScreen), findsNothing);
  });

  group('a small phone (320×568)', () {
    setUpAll(loadAppFonts);

    for (final scale in [1.0, 1.6]) {
      testWidgets('text ×$scale: the menu with "Shikoyat qilish" whole, 48 pt, on the screen', (tester) async {
        tester.view.physicalSize = const Size(320 * 3, 568 * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = const FakeViewPadding(top: 60);
        tester.view.viewPadding = const FakeViewPadding(top: 60);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = DetailApp(tester)..detail = () => outfitJson(byStylist: true);
        await app.open();
        final report = _key('outfitDetail.why.report');
        await _menu(app);
        await tester.ensureVisible(report);
        await tester.pump();
        expect(tester.takeException(), isNull);
        final box = tester.getRect(report);
        expect(box.height, greaterThanOrEqualTo(48));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(320));
        expect(box.bottom, lessThanOrEqualTo(568));
        for (final e in find.descendant(of: report, matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(p.didExceedMaxLines, isFalse);
          expect(
            p.size.width,
            greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
            reason: 'no word split',
          );
        }
      });
    }
  });
}
