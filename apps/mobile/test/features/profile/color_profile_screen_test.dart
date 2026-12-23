import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/profile/presentation/color_profile_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/selfie_analysis_screen.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// The colour profile and the selfie consent (the owner's mockup
/// `design/m5-color-profile.png`) with the app's real font.

Map<String, Object?> _profile({
  List<String> recommended = const ['olive', 'mustard', 'rust', 'teal', 'burgundy'],
  List<String> neutral = const ['beige', 'cream', 'tan', 'brown'],
  List<String> caution = const ['white', 'pink', 'light_blue'],
}) => {
  'status': 'analyzed',
  'colorProfile': {
    ...colorCore(analyzedAt: '2026-12-01T10:00:00.000Z'),
    'secondarySeason': 'spring',
    'recommendedColors': recommended,
    'neutralColors': neutral,
    'cautionColors': caution,
    'confidence': 0.84,
  },
  'disclaimer': disclaimer,
};

Finder _key(String k) => find.byKey(Key(k));

const _deleted = 'Rang profili o‘chirildi. Selfi orqali qayta aniqlashingiz mumkin.';
const _serverError = 'Serverda xatolik yuz berdi. Birozdan so‘ng qayta urinib ko‘ring.';

Future<ProfileApp> _open(
  WidgetTester tester, {
  Map<String, Object?>? profile,
  String at = AtlasRoutes.profileColor,
}) async {
  final app = ProfileApp(tester);
  app.h.backend.handlers[P.colorProfile] = (r) =>
      r.method == 'DELETE' ? JsonReply(200, {'ok': true}) : JsonReply(200, profile ?? _profile());
  await app.start(at: at);
  return app;
}

Finder _list() => find.byType(Scrollable).last;

/// Scrolls to the pill [k] (lists build lazily), then reads what it shows.
Future<(String, LucideGlyph?, bool)> _pill(WidgetTester tester, String k) async {
  await tester.scrollUntilVisible(_key(k), 200, scrollable: _list());
  await tester.pump();
  final p = tester.widget<LooklyPillButton>(_key(k));
  return (p.label, p.glyph, p.filled);
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the mockup\'s parts: season, five attributes, the date, three palettes, the note, re-analyse', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _open(tester);
    expect(find.byType(ColorProfileScreen), findsOneWidget);
    expect(find.text('Rang profili'), findsOneWidget);
    expect(find.text('Sizning mavsumingiz'), findsOneWidget);
    expect(tester.widget<Text>(_key('color.season')).data, 'Kuz');
    expect(find.text('Yaqin variant: Bahor'), findsOneWidget);
    for (final (k, label) in [
      ('tone', 'Ton: Iliq'),
      ('contrast', 'Kontrast: O‘rta'),
      ('skin', 'Teri: Qoramtir'),
      ('hair', 'Soch: Jigarrang'),
      ('eyes', 'Ko‘z: Jigarrang'),
    ]) {
      expect(find.descendant(of: _key('color.attr.$k'), matching: find.bySemanticsLabel(label)), findsOneWidget);
    }
    expect(find.text('Aniqlangan: 01.12.2026 · Ishonch: 84%'), findsOneWidget);
    for (final (card, names) in [
      ('color.recommended', ['Sizga mos ranglar', 'Zaytun', 'Xantal', 'Zang rang', 'Feruza', 'Bordo']),
      ('color.neutral', ['Neytral ranglar', 'Bej', 'Krem', 'Och jigarrang', 'Jigarrang']),
      ('color.caution', ['Ehtiyot bo‘ling', 'Oq', 'Pushti', 'Havorang']),
    ]) {
      await tester.scrollUntilVisible(_key(card), 200, scrollable: _list());
      for (final n in names) {
        expect(
          find.descendant(of: _key(card), matching: find.text(n)),
          findsOneWidget,
          reason: '$n in $card',
        );
      }
    }
    await tester.scrollUntilVisible(_key('color.reanalyze'), 200, scrollable: _list());
    expect(find.text(disclaimer), findsOneWidget);
    final pill = tester.widget<LooklyPillButton>(_key('color.reanalyze'));
    expect((pill.label, pill.glyph, pill.filled), ('Qayta aniqlash', LucideGlyph.camera, false));
    final trash = tester.widget<RoundIconButton>(_key('color.delete'));
    expect((trash.glyph, trash.color), (LucideGlyph.trash, AtlasColors.error));
  });

  testWidgets('a palette puts as many colours in a row as fit: five suggested, three cautions spread', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _open(tester);
    await tester.scrollUntilVisible(_key('color.caution'), 200, scrollable: _list());
    await tester.pump();
    final tops = {
      for (final n in ['Zaytun', 'Xantal', 'Feruza', 'Bordo']) tester.getTopLeft(find.text(n)).dy,
    };
    expect(tops, hasLength(1), reason: 'the five suggested colours on one row');
    final card = tester.getRect(_key('color.caution'));
    final centres = [
      for (final n in ['Oq', 'Pushti', 'Havorang']) tester.getCenter(find.text(n)).dx,
    ];
    expect(centres[1], moreOrLessEquals(card.center.dx, epsilon: 1), reason: 'the middle one centred');
    expect(centres[1] - centres[0], moreOrLessEquals(centres[2] - centres[1], epsilon: 1), reason: 'evenly spread');
  });

  testWidgets('an empty palette leaves no card; no season: no colour dots and no alternative', (tester) async {
    await _open(
      tester,
      profile: {
        'status': 'analyzed',
        'colorProfile': {
          ...colorCore(),
          'season': null,
          'recommendedColors': <String>[],
          'cautionColors': <String>[],
          'secondarySeason': 'spring',
        },
        'disclaimer': disclaimer,
      },
    );
    expect(tester.widget<Text>(_key('color.season')).data, 'Aniqlanmadi');
    expect(_key('color.noSeason'), findsOneWidget);
    expect(_key('color.secondary'), findsNothing);
    await tester.scrollUntilVisible(_key('color.reanalyze'), 200, scrollable: _list());
    expect(_key('color.recommended'), findsNothing);
    expect(_key('color.caution'), findsNothing);
    expect(_key('color.neutral'), findsOneWidget);
  });

  testWidgets('not analysed: the illustration, the app\'s own words, no delete; the pill opens the selfie page', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    await app.start(at: AtlasRoutes.profileColor);
    expect(_key('color.notAnalysed'), findsOneWidget);
    expect(_key('color.illustration'), findsOneWidget);
    expect(find.text('Rang profili aniqlanmagan'), findsOneWidget);
    expect(find.text('Bitta selfi bilan sizga mos ranglarni aniqlaymiz.'), findsOneWidget);
    expect(find.textContaining('Selfie yuklang'), findsNothing, reason: 'the server\'s line is not shown');
    expect(_key('color.delete'), findsNothing);
    expect(tester.widget<LooklyPillButton>(_key('color.analyze')).glyph, LucideGlyph.camera);
    await app.open(_key('color.analyze'));
    expect(find.byType(SelfieAnalysisScreen), findsOneWidget);
  });

  testWidgets('delete: the trash spins while it is sent, then "not analysed" and a note', (tester) async {
    final app = await _open(tester);
    await app.tap(_key('color.delete'));
    final gate = Gate();
    app.h.backend.gates[P.colorProfile] = gate;
    await app.tap(_key('color.confirmDelete'));
    expect(tester.widget<RoundIconButton>(_key('color.delete')).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('color.delete')).onPressed, isNull);
    expect(tester.widget<RoundIconButton>(_key('color.back')).onPressed, isNull, reason: 'stay for the outcome');
    await tester.binding.handlePopRoute(); // the system back button
    await app.settle();
    expect(find.byType(ColorProfileScreen), findsOneWidget, reason: 'the page is not left while the delete is sent');
    await tester.scrollUntilVisible(_key('color.reanalyze'), 200, scrollable: _list());
    expect(tester.widget<LooklyPillButton>(_key('color.reanalyze')).onPressed, isNull);
    gate.open();
    await app.settle();
    expect(app.h.backend.to(P.colorProfile).where((r) => r.method == 'DELETE'), hasLength(1));
    expect(_key('color.notAnalysed'), findsOneWidget);
    expect(find.text(_deleted), findsOneWidget, reason: 'says it is gone and how to get one again');
    expect(tester.widget<RoundIconButton>(_key('color.back')).onPressed, isNotNull);
  });

  testWidgets('a failed delete keeps the profile and says why; the trash works again', (tester) async {
    final app = await _open(tester);
    app.h.backend.handlers[P.colorProfile] = (r) =>
        r.method == 'DELETE' ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, _profile());
    await app.tap(_key('color.delete'));
    await app.tap(_key('color.confirmDelete'));
    expect(_key('color.analysed'), findsOneWidget);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text(_serverError)), findsOneWidget);
    expect(find.text(_deleted), findsNothing);
    final trash = tester.widget<RoundIconButton>(_key('color.delete'));
    expect((trash.loading, trash.onPressed != null), (false, true));
  });

  testWidgets('a failed refresh keeps the profile and says so', (tester) async {
    final app = await _open(tester);
    app.h.backend.handlers[P.colorProfile] = (_) => JsonReply(500, errorBody('INTERNAL'));
    await tester.drag(_list(), const Offset(0, 400));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.to(P.colorProfile).where((r) => r.method == 'GET'), hasLength(2));
    expect(_key('color.analysed'), findsOneWidget);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.text(_serverError)), findsOneWidget);
  });

  testWidgets('selfie consent: the five promises, the tip, two pills; nothing leaves while it is analysed', (
    tester,
  ) async {
    final app = await _open(tester, at: AtlasRoutes.profileColorAnalyze);
    expect(find.text('Selfi tahlili'), findsOneWidget);
    expect(find.text('Rang profilini selfi orqali aniqlash'), findsOneWidget);
    expect(find.descendant(of: _key('selfie.consent'), matching: find.byWidgetPredicate(_shield)), findsNWidgets(5));
    expect(find.textContaining('kunduzgi yorug‘likda, yuzingiz to‘liq ko‘rinadigan selfi oling'), findsOneWidget);
    await tester.scrollUntilVisible(_key('selfie.gallery'), 200, scrollable: _list());
    final camera = tester.widget<LooklyPillButton>(_key('selfie.camera'));
    final gallery = tester.widget<LooklyPillButton>(_key('selfie.gallery'));
    expect((camera.glyph, camera.filled), (LucideGlyph.camera, true));
    expect((gallery.glyph, gallery.filled), (LucideGlyph.image, false));

    app.h.backend.gates[P.analyze] = Gate();
    await app.tap(_key('selfie.gallery'));
    expect(_key('selfie.progress'), findsOneWidget);
    expect(tester.widget<RoundIconButton>(_key('selfie.back')).onPressed, isNull);
    await tester.binding.handlePopRoute(); // the system back button
    await app.settle();
    expect(find.byType(SelfieAnalysisScreen), findsOneWidget, reason: 'the analysis is not left half way');
    app.h.backend.gates[P.analyze]!.open();
    await app.settle();
    expect(_key('selfie.done'), findsOneWidget);
    expect(tester.widget<RoundIconButton>(_key('selfie.back')).onPressed, isNotNull);
  });

  testWidgets('selfie outcomes: a refused photo, a failed analysis, the result — what happened, then the ways on', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [
      JsonReply(422, errorBody('SKIN_NOT_VISIBLE')),
      JsonReply(503, errorBody('ANALYSIS_UNAVAILABLE')),
      JsonReply(200, analysisJson()),
    ]);
    await app.start(at: AtlasRoutes.profileColor);
    await app.open(_key('color.analyze'));

    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.rejected'), findsOneWidget);
    expect(find.textContaining('yuz terisi yetarlicha ko‘rinmadi'), findsOneWidget);
    expect(await _pill(tester, 'selfie.again'), ('Boshqa rasm', LucideGlyph.camera, true));
    await app.tap(_key('selfie.again'));
    expect(_key('selfie.consent'), findsOneWidget, reason: 'a new photo starts from the consent');

    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.failed'), findsOneWidget);
    expect(await _pill(tester, 'selfie.retry'), ('Qayta urinish', LucideGlyph.refresh, true));
    expect(await _pill(tester, 'selfie.other'), ('Boshqa rasm', LucideGlyph.camera, false));
    await app.tap(_key('selfie.retry'));
    expect(app.h.backend.calls(P.analyze), 3, reason: 'the same photo, sent again only on the tap');

    expect(_key('selfie.done'), findsOneWidget);
    expect(await _pill(tester, 'selfie.finish'), ('Tayyor', LucideGlyph.check, true));
    await app.reveal(_key('selfie.finish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(SelfieAnalysisScreen), findsNothing);
    expect(find.byType(ColorProfileScreen), findsOneWidget);
  });

  testWidgets('Premium-only (B11): a 403 PREMIUM_REQUIRED says so in place of the profile, with nothing to retry', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.colorProfile, [JsonReply(403, errorBody('PREMIUM_REQUIRED', error: 'Backend matni'))]);
    await app.start();
    expect(
      find.descendant(of: _key('profile.color'), matching: find.text('Premium imkoniyati')),
      findsOneWidget,
      reason: 'the profile\'s card says it is Premium, not that loading failed',
    );
    await app.reveal(_key('profile.color'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ColorProfileScreen), findsOneWidget);
    expect(find.byType(PremiumStateView), findsOneWidget);
    expect(find.text('Premium imkoniyati'), findsOneWidget);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(find.byType(ErrorStateView), findsNothing);
    expect(find.text('Qayta urinish'), findsNothing);
    expect(find.byType(LooklyPillButton), findsNothing, reason: 'no paywall and no way to the payment');
    expect(
      find.descendant(
        of: find.byType(PremiumStateView),
        matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
      ),
      findsOneWidget,
      reason: 'a screen reader announces it',
    );
    final before = app.h.backend.calls(P.colorProfile);
    await tester.pump(const Duration(minutes: 1));
    await app.settle();
    expect(app.h.backend.calls(P.colorProfile), before, reason: 'never retried on its own');
  });

  testWidgets('locked (B11): a profile analysed before can still be deleted; the lock stays', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.handlers[P.colorProfile] = (r) =>
        r.method == 'DELETE' ? JsonReply(200, {'ok': true}) : JsonReply(403, errorBody('PREMIUM_REQUIRED'));
    await app.start(at: AtlasRoutes.profileColor);
    expect(find.byType(PremiumStateView), findsOneWidget);
    await app.tap(_key('color.delete'));
    await app.tap(_key('color.confirmDelete'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(app.h.backend.to(P.colorProfile).where((r) => r.method == 'DELETE'), hasLength(1));
    expect(find.text('Rang profili o‘chirildi.'), findsOneWidget);
    expect(find.byType(PremiumStateView), findsOneWidget, reason: 'still Premium-only: no "Selfi orqali aniqlash"');
    expect(_key('color.analyze'), findsNothing);
  });

  testWidgets('locked (B11): pulling the page down reads it again; with Premium the profile shows', (tester) async {
    final app = ProfileApp(tester);
    var premium = false;
    app.h.backend.handlers[P.colorProfile] = (r) =>
        premium ? JsonReply(200, _profile()) : JsonReply(403, errorBody('PREMIUM_REQUIRED'));
    await app.start(at: AtlasRoutes.profileColor);
    expect(find.byType(PremiumStateView), findsOneWidget);
    premium = true; // bought meanwhile
    await tester.fling(find.byType(PremiumStateView), const Offset(0, 400), 1000);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(PremiumStateView), findsNothing);
    expect(tester.widget<Text>(_key('color.season')).data, 'Kuz');
    expect(find.text('Premium imkoniyati'), findsNothing);
  });

  testWidgets('selfie, Premium-only (B11): a 403 PREMIUM_REQUIRED says so; no retry, no other photo; "Yopish" leaves', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
    await app.start(at: AtlasRoutes.profileColor);
    await app.open(_key('color.analyze'));
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.failed'), findsOneWidget);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(_key('selfie.retry'), findsNothing);
    expect(_key('selfie.other'), findsNothing);
    expect(await _pill(tester, 'selfie.close'), ('Yopish', LucideGlyph.x, true));
    expect(app.container.read(selfieAnalysisControllerProvider).hasImage, isFalse, reason: 'the photo is dropped');
    await tester.pump(const Duration(minutes: 1));
    await app.settle();
    expect(app.h.backend.calls(P.analyze), 1, reason: 'never sent again on its own');
    await app.reveal(_key('selfie.close'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(SelfieAnalysisScreen), findsNothing);
    expect(find.byType(ColorProfileScreen), findsOneWidget);
    // The colour profile says it is Premium-only instead of offering the analysis again.
    expect(find.byType(PremiumStateView), findsOneWidget);
    expect(_key('color.analyze'), findsNothing);
    expect(app.container.read(colorProfileProvider).current, isNull);
  });

  testWidgets('selfie, a failed analysis: "Boshqa rasm" goes back to the consent without sending', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [JsonReply(503, errorBody('ANALYSIS_UNAVAILABLE'))]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    await app.reveal(_key('selfie.gallery'));
    await app.tap(_key('selfie.other'));
    expect(_key('selfie.consent'), findsOneWidget);
    expect(app.h.backend.calls(P.analyze), 1);
  });

  testWidgets('selfie, a lost answer and no profile on the server: says so; "Yopish" leaves', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await app.start(at: AtlasRoutes.profileColor);
    await app.open(_key('color.analyze'));
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.unknown'), findsOneWidget);
    expect(_key('selfie.unknown.none'), findsOneWidget);
    expect(await _pill(tester, 'selfie.analyseAgain'), ('Qayta tahlil qilish', LucideGlyph.refresh, true));
    expect(await _pill(tester, 'selfie.close'), ('Yopish', LucideGlyph.x, false));
    await app.reveal(_key('selfie.close'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(SelfieAnalysisScreen), findsNothing);
    expect(app.h.backend.calls(P.analyze), 1, reason: 'nothing re-sent on its own');
  });

  testWidgets('selfie opened directly (nothing to go back to): "Tayyor" and "Yopish" land on the colour profile', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [
      JsonReply(200, analysisJson()),
      TransportFailure(DioExceptionType.receiveTimeout),
    ]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    expect(app.router.canPop(), isFalse);
    await app.reveal(_key('selfie.gallery'));
    await app.reveal(_key('selfie.finish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ColorProfileScreen), findsOneWidget);

    app.router.go(AtlasRoutes.profileColorAnalyze);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.unknown'), findsOneWidget);
    await app.reveal(_key('selfie.close'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(tester.takeException(), isNull);
    expect(find.byType(ColorProfileScreen), findsOneWidget);
  });

  testWidgets('screen readers hear the lost-answer notice when it appears', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    await app.reveal(_key('selfie.gallery'));
    expect(
      find.ancestor(
        of: find.textContaining('Javob kelmadi'),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
      ),
      findsOneWidget,
    );
  });

  testWidgets('screen readers: the buttons, each attribute as one line', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(_key('color.back')),
      matchesSemantics(label: 'Orqaga', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(_key('color.delete')),
      matchesSemantics(
        label: 'Rang profilini o‘chirish',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    expect(tester.getSemantics(_key('color.attr.tone')), matchesSemantics(label: 'Ton: Iliq'));
    expect(tester.getSemantics(_key('color.attr.eyes')), matchesSemantics(label: 'Ko‘z: Jigarrang'));
    semantics.dispose();
  });

  /// No text on the page is split inside a word or cut by a line limit.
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

  /// Scrolls [list] to its end in steps, checking the text at each.
  Future<void> walk(WidgetTester tester, String where) async {
    expectWhole(tester, '$where, top');
    for (var i = 0; i < 30; i++) {
      final position = tester.state<ScrollableState>(_list()).position;
      if (position.pixels >= position.maxScrollExtent) break;
      await tester.drag(_list(), const Offset(0, -250));
      await tester.pump();
      expectWhole(tester, '$where, step $i');
    }
  }

  void expectTarget(WidgetTester tester, String k, double w) {
    final r = tester.getRect(_key(k));
    expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: k);
    expect(r.left, greaterThanOrEqualTo(0), reason: k);
    expect(r.right, lessThanOrEqualTo(w), reason: k);
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: nothing cut, every target 48 pt and inside', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = await _open(tester);
      expect(tester.takeException(), isNull);

      // The top bar: two 48 pt buttons, the title centred on the screen.
      for (final k in ['color.back', 'color.delete']) {
        expectTarget(tester, k, w);
        expect(tester.getRect(_key(k)).top, greaterThanOrEqualTo(top), reason: k);
      }
      expect(tester.getRect(find.text('Rang profili')).center.dx, moreOrLessEquals(w / 2, epsilon: 1));

      // The profile, scrolled through: every word whole; the swatches inside their cards.
      await walk(tester, 'profile');
      for (final card in ['color.recommended', 'color.neutral', 'color.caution']) {
        await tester.scrollUntilVisible(_key(card), 200, scrollable: _list());
        await tester.pump();
        final box = tester.getRect(_key(card));
        expect(box.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: card);
        expect(box.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: card);
        for (final t in find.descendant(of: _key(card), matching: find.byType(Text)).evaluate()) {
          final r = tester.getRect(find.byWidget(t.widget));
          expect(r.left, greaterThanOrEqualTo(box.left), reason: '${(t.widget as Text).data} in $card');
          expect(r.right, lessThanOrEqualTo(box.right), reason: '${(t.widget as Text).data} in $card');
        }
      }
      await tester.scrollUntilVisible(_key('color.reanalyze'), 200, scrollable: _list());
      await tester.pump();
      expectTarget(tester, 'color.reanalyze', w);
      expect(tester.getRect(_key('color.reanalyze')).bottom, lessThanOrEqualTo(h - bottom + 0.5));

      // The delete question, whole.
      await app.tap(_key('color.delete'));
      expectWhole(tester, 'delete question');
      expectTarget(tester, 'color.confirmDelete', w);
      await tester.tapAt(const Offset(4, 300));
      await app.settle();

      // The selfie consent, scrolled through.
      app.router.go(AtlasRoutes.profileColorAnalyze);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expectTarget(tester, 'selfie.back', w);
      await walk(tester, 'consent');
      for (final k in ['selfie.camera', 'selfie.gallery']) {
        await tester.scrollUntilVisible(_key(k), 200, scrollable: _list());
        await tester.pump();
        expectTarget(tester, k, w);
        expect(tester.getRect(_key(k)).left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: k);
      }
      expect(tester.takeException(), isNull);
    });

    testWidgets('$w×$h at text $scale: a weak result without a season, and every selfie outcome, nothing cut', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = ProfileApp(tester);
      app.h.backend.script(P.colorProfile, [
        JsonReply(200, {
          'status': 'analyzed',
          'colorProfile': {...colorCore(), 'season': null, 'undertone': 'unknown', 'confidence': 0.2},
          'disclaimer': disclaimer,
        }),
        JsonReply(200, notAnalysedJson()),
      ]);
      app.h.backend.script(P.analyze, [
        JsonReply(
          422,
          errorBody(
            'PHOTO_QUALITY_TOO_LOW',
            details: [
              {'path': 'reason', 'message': 'background'},
            ],
          ),
        ),
        JsonReply(503, errorBody('ANALYSIS_UNAVAILABLE')),
        TransportFailure(DioExceptionType.receiveTimeout),
        JsonReply(200, analysisJson(confidence: 0.1)),
      ]);
      await app.start(at: AtlasRoutes.profileColor);
      expect(tester.takeException(), isNull);
      expect(_key('color.lowConfidence'), findsOneWidget);
      expect(_key('color.noSeason'), findsOneWidget);
      await walk(tester, 'weak result');

      Future<void> outcome(String state, List<String> pills) async {
        expect(_key(state), findsOneWidget);
        expect(tester.takeException(), isNull, reason: state);
        await walk(tester, state);
        for (final k in pills) {
          await tester.scrollUntilVisible(_key(k), 200, scrollable: _list());
          await tester.pump();
          expectTarget(tester, k, w);
          expect(tester.getRect(_key(k)).left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: k);
          expect(tester.getRect(_key(k)).bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: k);
        }
      }

      app.router.go(AtlasRoutes.profileColorAnalyze);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await app.reveal(_key('selfie.gallery'));
      await outcome('selfie.rejected', ['selfie.again']);
      await app.tap(_key('selfie.again'));
      await app.reveal(_key('selfie.gallery'));
      await outcome('selfie.failed', ['selfie.retry', 'selfie.other']);
      await app.tap(_key('selfie.retry'));
      await outcome('selfie.unknown', ['selfie.analyseAgain', 'selfie.close']);
      await app.tap(_key('selfie.analyseAgain'));
      await outcome('selfie.done', ['selfie.finish']);
      expect(_key('color.lowConfidence'), findsOneWidget);
    });

    testWidgets('$w×$h at text $scale: before any analysis the pill is pinned and the words whole', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = ProfileApp(tester);
      await app.start(at: AtlasRoutes.profileColor);
      expect(tester.takeException(), isNull);
      final pill = tester.getRect(_key('color.analyze'));
      expect(pill.height, greaterThanOrEqualTo(48 - 0.01));
      expect(pill.bottom, lessThanOrEqualTo(h - bottom + 0.5));
      expect(pill.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5));
      expect(pill.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));
      await walk(tester, 'not analysed');
      final line = tester.getRect(find.text('Bitta selfi bilan sizga mos ranglarni aniqlaymiz.'));
      expect(line.bottom, lessThanOrEqualTo(pill.top), reason: 'scrolled into view above the pill');
    });
  }
}

bool _shield(Widget w) => w is LucideIcon && w.glyph == LucideGlyph.shieldCheck;
