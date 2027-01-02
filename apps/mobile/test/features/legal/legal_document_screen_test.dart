import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/core/widgets/skeleton.dart' show LoadingView;
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'legal_test.dart' show LegalApp;

/// The legal document page (the owner's mockup `design/m5-legal-document.png`)
/// with the server's real texts and the app's real font.

/// The texts the server serves (apps/api/internal/legal/documents.json).
final Map<String, Object?> _real =
    jsonDecode(File('../api/internal/legal/documents.json').readAsStringSync()) as Map<String, Object?>;

/// The same texts marked as a draft, which adds the draft card.
final Map<String, Object?> _draft = {..._real, 'draft': true};

List<Map<String, Object?>> _sections(String id) {
  final docs = (_real['documents']! as List).cast<Map<String, Object?>>();
  return (docs.firstWhere((d) => d['id'] == id)['sections']! as List).cast<Map<String, Object?>>();
}

String _date(String iso) => iso.split('-').reversed.join('.');

Finder _key(String k) => find.byKey(Key(k));

/// The page's list (the register or profile page under it has its own).
Finder _list() => find.descendant(of: find.byType(LegalDocumentScreen), matching: find.byType(Scrollable)).first;

void _phone(WidgetTester tester, {double w = 390, double h = 844, double top = 47, double bottom = 34}) {
  tester.view.physicalSize = Size(w * 3, h * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
  tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
  addTearDown(tester.view.reset);
}

/// Signed out, the document opened directly with the real texts.
Future<LegalApp> _open(WidgetTester tester, String route, {Map<String, Object?>? body}) async {
  final app = LegalApp(tester);
  app.h.backend.script(P.legal, [JsonReply(200, body ?? _real)]);
  await app.start(route);
  return app;
}

Future<void> _show(WidgetTester tester, Finder f) async {
  await tester.scrollUntilVisible(f, 200, scrollable: _list());
  await tester.pump();
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the mockup\'s parts: back and title, the date pill, the draft card, numbered section cards, version', (
    tester,
  ) async {
    _phone(tester);
    await _open(tester, AtlasRoutes.privacy, body: _draft);
    expect(find.byType(AppBar), findsNothing, reason: 'the round back button and the centred title instead');
    expect(tester.widget<RoundIconButton>(_key('legal.back')).glyph, LucideGlyph.chevronLeft);
    expect(find.text('Maxfiylik siyosati'), findsOneWidget);

    final date = _key('legal.date');
    expect(
      find.descendant(
        of: date,
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.calendar),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: date,
        matching: find.text(
          'Kuchga kirish sanasi: ${_date(_real['effectiveDate']! as String)} · Versiya: ${_real['version']}',
        ),
      ),
      findsOneWidget,
    );

    final draft = _key('legal.draft');
    expect(
      find.descendant(
        of: draft,
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.fileWarning),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: draft,
        matching: find.text(
          'Loyiha: bu matnni hali yurist ko‘rib chiqmagan, u o‘zgarishi mumkin. '
          'Kvadrat qavs ichidagi joylar keyinroq to‘ldiriladi.',
        ),
      ),
      findsOneWidget,
    );
    expect(tester.getRect(date).bottom, lessThan(tester.getRect(draft).top), reason: 'the date first');

    // Every section a card: its number in a badge, its heading, its paragraphs;
    // list items with an accent bullet instead of the "• " in the text.
    final sections = _sections('privacy');
    for (var i = 0; i < sections.length; i++) {
      final card = _key('legal.section.$i');
      await _show(tester, card);
      expect(find.descendant(of: card, matching: find.text('${i + 1}')), findsOneWidget);
      expect(find.descendant(of: card, matching: find.text(sections[i]['heading']! as String)), findsOneWidget);
      final paragraphs = (sections[i]['paragraphs']! as List).cast<String>();
      for (final p in paragraphs) {
        final shown = p.startsWith('• ') ? p.substring(2) : p;
        expect(
          find.descendant(of: card, matching: find.text(shown)),
          findsOneWidget,
          reason: shown,
        );
      }
      expect(
        find.descendant(of: card, matching: _key('legal.bullet')),
        findsNWidgets(paragraphs.where((p) => p.startsWith('• ')).length),
        reason: 'section ${i + 1}',
      );
      expect(find.descendant(of: card, matching: find.textContaining('• ')), findsNothing);
    }
    expect(
      (_sections('privacy')[1]['paragraphs']! as List).where((p) => (p as String).startsWith('• ')),
      isNotEmpty,
      reason: 'the real texts have list items',
    );

    await _show(tester, _key('legal.version'));
    expect(tester.widget<Text>(_key('legal.version')).data, 'Versiya: ${_real['version']}');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the terms: the same page with their own title and sections; a final text has no draft card', (
    tester,
  ) async {
    _phone(tester);
    await _open(tester, AtlasRoutes.terms, body: {..._real, 'draft': false});
    expect(find.text('Foydalanish shartlari'), findsOneWidget);
    expect(_key('legal.draft'), findsNothing);
    final sections = _sections('terms');
    final last = _key('legal.section.${sections.length - 1}');
    await _show(tester, last);
    expect(find.descendant(of: last, matching: find.text('${sections.length}')), findsOneWidget);
    expect(_key('legal.section.${sections.length}'), findsNothing);
  });

  testWidgets('a section heading is one screen-reader header with its number; the badge is not read twice', (
    tester,
  ) async {
    _phone(tester);
    final semantics = tester.ensureSemantics();
    await _open(tester, AtlasRoutes.privacy);
    final heading = _sections('privacy').first['heading']! as String;
    await _show(tester, _key('legal.section.0'));
    expect(
      tester.getSemantics(find.byKey(const Key('legal.heading.0'))),
      isSemantics(label: '1. $heading', isHeader: true),
    );
    expect(find.bySemanticsLabel('1'), findsNothing);
    semantics.dispose();
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('a list item\'s dot is centred on its first line (text $scale)', (tester) async {
      _phone(tester);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, AtlasRoutes.privacy);
      final item = (_sections('privacy')[1]['paragraphs']! as List).cast<String>().firstWhere(
        (p) => p.startsWith('• '),
      );
      final text = find.text(item.substring(2));
      await _show(tester, text);
      final paragraph = tester.renderObject<RenderParagraph>(
        find.descendant(of: text, matching: find.byType(RichText)),
      );
      final firstLine = paragraph.getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 1)).first;
      final lineCentre = paragraph.localToGlobal(Offset(0, (firstLine.top + firstLine.bottom) / 2)).dy;
      final row = find.ancestor(of: text, matching: find.byType(Row)).first;
      final dot = find.descendant(of: row, matching: _key('legal.bullet'));
      expect(tester.getCenter(dot).dy, moreOrLessEquals(lineCentre, epsilon: 0.75));
    });
  }

  testWidgets('back: closes the page when opened from another; opened directly, goes home', (tester) async {
    _phone(tester);
    final app = LegalApp(tester, stored: livePair(1));
    app.h.backend.script(P.legal, [JsonReply(200, _real)]);
    await app.start(AtlasRoutes.profile);
    unawaited(app.router.push(AtlasRoutes.terms));
    await app.settle();
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    await app.tap(_key('legal.back'));
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(app.location, AtlasRoutes.profile);

    app.router.go(AtlasRoutes.privacy);
    await app.settle();
    await app.tap(_key('legal.back'));
    expect(app.location, AtlasRoutes.home);
  });

  /// The title and a working back button, whatever the body shows.
  void expectFrame(WidgetTester tester, String title) {
    expect(find.text(title), findsOneWidget);
    expect(tester.widget<RoundIconButton>(_key('legal.back')).onPressed, isNotNull);
  }

  testWidgets('loading keeps the title and the way back', (tester) async {
    _phone(tester);
    final app = LegalApp(tester);
    app.h.backend.script(P.legal, [JsonReply(200, _real)]);
    app.h.backend.gates[P.legal] = Gate();
    await app.start(AtlasRoutes.privacy);
    expect(find.byType(LoadingView), findsOneWidget);
    expectFrame(tester, 'Maxfiylik siyosati');
  });

  testWidgets('a failed load keeps the title and the way back, and offers a retry', (tester) async {
    _phone(tester);
    final app = LegalApp(tester);
    app.h.backend.script(P.legal, [
      JsonReply(500, errorBody('INTERNAL', error: 'Server xatosi')),
      JsonReply(200, _real),
    ]);
    await app.start(AtlasRoutes.privacy);
    expect(find.byType(ErrorStateView), findsOneWidget);
    expectFrame(tester, 'Maxfiylik siyosati');
    await app.tap(find.text('Qayta urinish'));
    expect(_key('legal.section.0'), findsOneWidget);
  });

  testWidgets('offline keeps the title and the way back', (tester) async {
    _phone(tester);
    final app = LegalApp(tester);
    app.h.network.online = false;
    app.h.backend.script(P.legal, [TransportFailure(DioExceptionType.connectionError)]);
    await app.start(AtlasRoutes.terms);
    expect(find.byType(OfflineStateView), findsOneWidget);
    expectFrame(tester, 'Foydalanish shartlari');
  });

  testWidgets('the server sends no such document: says so, keeps the title and the way back', (tester) async {
    _phone(tester);
    final docs = (_real['documents']! as List).where((d) => (d as Map)['id'] != 'terms').toList();
    await _open(tester, AtlasRoutes.terms, body: {..._real, 'documents': docs});
    expect(find.text('Hujjat topilmadi'), findsOneWidget);
    expectFrame(tester, 'Foydalanish shartlari');
  });

  void expectWhole(WidgetTester tester, String where) {
    for (final e in find.byType(RichText).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      if (!p.attached || !p.hasSize) continue;
      final text = p.text.toPlainText();
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" ($where): cut');
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"$text" ($where): no word split',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    for (final (route, id) in [(AtlasRoutes.privacy, 'privacy'), (AtlasRoutes.terms, 'terms')]) {
      testWidgets('$id at $w×$h, text $scale: nothing cut, every card inside the margins, the version clear', (
        tester,
      ) async {
        _phone(tester, w: w, h: h, top: top, bottom: bottom);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await _open(tester, route, body: _draft);
        expect(tester.takeException(), isNull);

        final back = tester.getRect(_key('legal.back'));
        expect(back.height, greaterThanOrEqualTo(48 - 0.01));
        expect(back.top, greaterThanOrEqualTo(top));

        final count = _sections(id).length;
        final cards = ['legal.date', 'legal.draft', for (var i = 0; i < count; i++) 'legal.section.$i'];
        expectWhole(tester, 'top');
        for (var i = 0; i < 200; i++) {
          for (final card in cards) {
            if (_key(card).evaluate().isEmpty) continue;
            final box = tester.getRect(_key(card));
            expect(box.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: card);
            expect(box.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: card);
          }
          expectWhole(tester, 'step $i');
          final position = tester.state<ScrollableState>(_list()).position;
          if (position.pixels >= position.maxScrollExtent) break;
          position.jumpTo((position.pixels + h / 2).clamp(0, position.maxScrollExtent));
          await tester.pump();
        }
        final version = tester.getRect(_key('legal.version'));
        expect(version.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: 'above the home indicator');
        expect(
          version.top,
          greaterThan(tester.getRect(_key('legal.section.${count - 1}')).bottom),
          reason: 'after the last section',
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
