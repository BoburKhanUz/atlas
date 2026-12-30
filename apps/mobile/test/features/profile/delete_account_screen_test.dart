import 'dart:async';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/profile/presentation/delete_account_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// Deleting the account (the owner's mockup `design/m5-delete-account.png`)
/// with the app's real font.

Finder _key(String k) => find.byKey(Key(k));

/// The page's list (the profile tab's list is under it, a text field has its own).
Finder _list() => find.descendant(of: find.byType(DeleteAccountScreen), matching: find.byType(Scrollable)).first;

/// What is deleted, in the mockup's order, with the owner's wording (2026-12-04:
/// "Barcha obrazlaringiz", "Afzalliklaringiz").
const _lost = [
  (LucideGlyph.userRound, 'Profil ma’lumotlaringiz'),
  (LucideGlyph.slidersHorizontal, 'Afzalliklaringiz'),
  (LucideGlyph.shirt, 'Garderobingiz'),
  (LucideGlyph.image, 'Garderobdagi barcha rasmlar'),
  (LucideGlyph.sparkles, 'Barcha obrazlaringiz'),
  (LucideGlyph.messageCircle, 'Stilist bilan barcha suhbatlar'),
  (LucideGlyph.palette, 'Rang profilingiz'),
  (LucideGlyph.smartphone, 'Barcha qurilmalardagi sessiyalar'),
];

const _unknownText =
    'Javob kelmadi: hisob o‘chirildimi — noma’lum. “Tekshirish” so‘rovni yana yuboradi; '
    'hisob allaqachon o‘chgan bo‘lsa, buni tasdiqlaydi.';

void _phone(WidgetTester tester, {double w = 390, double h = 844, double top = 47, double bottom = 34}) {
  tester.view.physicalSize = Size(w * 3, h * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
  tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
  addTearDown(tester.view.reset);
}

/// Opened from Profile, as the app does.
Future<ProfileApp> _open(WidgetTester tester) async {
  final app = ProfileApp(tester);
  await app.start();
  unawaited(app.router.push(AtlasRoutes.profileDelete));
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

LooklyPillButton _confirm(WidgetTester tester) => tester.widget<LooklyPillButton>(_key('delete.confirm'));

Future<void> _type(ProfileApp app, String text) async {
  await app.tester.scrollUntilVisible(_key('delete.typed'), 200, scrollable: _list());
  await app.tester.enterText(_key('delete.typed'), text);
  await app.settle();
}

/// A lost answer: the "unknown" state.
Future<ProfileApp> _openUnknown(WidgetTester tester) async {
  final app = ProfileApp(tester);
  app.h.backend.script(P.account, [TransportFailure(DioExceptionType.receiveTimeout)]);
  await app.start();
  unawaited(app.router.push(AtlasRoutes.profileDelete));
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  await _type(app, 'O‘CHIRISH');
  await app.tap(_key('delete.confirm'));
  return app;
}

bool _glyph(Widget w, LucideGlyph g) => w is LucideIcon && w.glyph == g;

/// Steps frame by frame until the page is gone (the sign-out after a delete),
/// running [check] on every frame the page is still there; returns how many.
Future<int> _framesUntilGone(ProfileApp app, void Function() check) async {
  var frames = 0;
  for (var i = 0; i < 200; i++) {
    await app.tester.pump(const Duration(milliseconds: 16));
    await app.tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1)));
    if (find.byType(DeleteAccountScreen).evaluate().isEmpty) break;
    check();
    frames++;
  }
  expect(find.byType(DeleteAccountScreen), findsNothing, reason: 'signed out in the end');
  return frames;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the mockup\'s parts: back and title, the warning, what is lost, the word to type, the red pill off', (
    tester,
  ) async {
    _phone(tester);
    await _open(tester);
    expect(find.byType(AppBar), findsNothing, reason: 'the round back button and the centred title instead');
    expect(tester.widget<RoundIconButton>(_key('delete.back')).glyph, LucideGlyph.chevronLeft);
    expect(find.text('Hisobni o‘chirish'), findsOneWidget);

    final warning = _key('delete.warning');
    expect(
      find.descendant(of: warning, matching: find.byWidgetPredicate((w) => _glyph(w, LucideGlyph.triangleAlert))),
      findsOneWidget,
    );
    final decoration =
        tester.widget<DecoratedBox>(find.descendant(of: warning, matching: find.byType(DecoratedBox)).first).decoration
            as BoxDecoration;
    expect((decoration.color, decoration.shape), (AtlasColors.errorSoft, BoxShape.circle));
    expect(find.text('Bu amalni qaytarib bo‘lmaydi'), findsOneWidget);
    expect(
      tester.getRect(warning).bottom,
      lessThanOrEqualTo(tester.getRect(find.text('Bu amalni qaytarib bo‘lmaydi')).top),
    );

    final card = _key('delete.explanation');
    expect(find.ancestor(of: find.text('Hisobingiz darhol va butunlay o‘chiriladi:'), matching: card), findsOneWidget);
    expect(tester.widget(card), isA<LooklyCard>());
    var previous = tester.getRect(find.text('Hisobingiz darhol va butunlay o‘chiriladi:')).bottom;
    for (final (i, (glyph, label)) in _lost.indexed) {
      final row = _key('delete.lost.$i');
      expect(
        find.descendant(of: row, matching: find.text(label)),
        findsOneWidget,
        reason: label,
      );
      expect(
        find.descendant(of: row, matching: find.byWidgetPredicate((w) => _glyph(w, glyph))),
        findsOneWidget,
        reason: label,
      );
      final top = tester.getRect(row).top;
      expect(top, greaterThanOrEqualTo(previous - 0.5), reason: '$label in the mockup\'s order');
      previous = tester.getRect(row).bottom;
    }
    expect(_key('delete.lost.${_lost.length}'), findsNothing);

    await tester.scrollUntilVisible(_key('delete.typed'), 200, scrollable: _list());
    expect(find.text('Tasdiqlash uchun “O‘CHIRISH” deb yozing:', findRichText: true), findsOneWidget);
    final prompt = tester.widget<RichText>(
      find.byWidgetPredicate((w) => w is RichText && w.text.toPlainText().startsWith('Tasdiqlash uchun')),
    );
    final bold = <String>[];
    prompt.text.visitChildren((span) {
      if (span is TextSpan && span.text != null && span.style?.fontWeight == FontWeight.w800) bold.add(span.text!);
      return true;
    });
    expect(bold, ['“O‘CHIRISH”'], reason: 'only the word is bold');
    final pill = _confirm(tester);
    expect(
      (pill.label, pill.glyph, pill.danger, pill.expand),
      ('Hisobni butunlay o‘chirish', LucideGlyph.trash, true, true),
    );
    expect(pill.onPressed, isNull, reason: 'off until the word is typed');
    expect(_key('delete.unknown'), findsNothing);
  });

  testWidgets('the word typed (any apostrophe, any case): red edge on the field, the pill on; not the word: off', (
    tester,
  ) async {
    _phone(tester);
    final app = await _open(tester);
    InputBorder? border() => tester.widget<TextField>(_key('delete.typed')).decoration?.enabledBorder;
    Color? fill() => tester.widget<TextField>(_key('delete.typed')).decoration?.fillColor;

    await _type(app, 'ochir');
    expect(_confirm(tester).onPressed, isNull);
    expect(border()?.borderSide.color, isNot(AtlasColors.error));
    expect(fill(), AtlasColors.lilac);

    await _type(app, "o'chirish"); // what a phone keyboard gives
    expect(_confirm(tester).onPressed, isNotNull);
    expect(border()?.borderSide.color, AtlasColors.error);
    expect(fill(), AtlasColors.surface);
    expect(
      tester.widget<TextField>(_key('delete.typed')).decoration?.focusedBorder?.borderSide.color,
      AtlasColors.error,
    );
  });

  testWidgets('while it is sent: the pill spins, back, the system back and the field wait', (tester) async {
    _phone(tester);
    final app = await _open(tester);
    final gate = Gate();
    app.h.backend.gates[P.account] = gate;
    await _type(app, 'O‘CHIRISH');
    await app.tap(_key('delete.confirm'));
    expect(_confirm(tester).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('delete.back')).onPressed, isNull);
    expect(tester.widget<TextField>(_key('delete.typed')).enabled, isFalse);
    expect(
      tester.widget<TextField>(_key('delete.typed')).style?.color,
      AtlasColors.textSecondary,
      reason: 'the locked field looks locked',
    );
    await tester.binding.handlePopRoute();
    await app.settle();
    expect(find.byType(DeleteAccountScreen), findsOneWidget, reason: 'not left while the answer is out');
    expect(app.h.backend.calls(P.account), 1);
    gate.open();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Hisobingiz o‘chirildi.'), findsOneWidget);
  });

  testWidgets('a refusal says why under the field; the word stays and the pill can try again', (tester) async {
    _phone(tester);
    final app = ProfileApp(tester);
    app.h.backend.script(P.account, [JsonReply(403, errorBody('FORBIDDEN', error: 'Ruxsat yo‘q'))]);
    await app.start();
    unawaited(app.router.push(AtlasRoutes.profileDelete));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await _type(app, 'O‘CHIRISH');
    await app.tap(_key('delete.confirm'));
    expect(
      tester.widget<Text>(_key('delete.failed')).data,
      'Bu amalga ruxsat yo‘q.',
      reason: 'the app\'s text for FORBIDDEN',
    );
    expect(tester.widget<Text>(_key('delete.failed')).style?.color, AtlasColors.error);
    expect(
      tester.getRect(_key('delete.failed')).top,
      greaterThanOrEqualTo(tester.getRect(_key('delete.typed')).bottom - 0.5),
    );
    expect(tester.widget<TextField>(_key('delete.typed')).controller!.text, 'O‘CHIRISH');
    expect(_confirm(tester).onPressed, isNotNull);
    await app.tap(_key('delete.confirm'));
    expect(app.h.backend.calls(P.account), 2, reason: 'tried again');
  });

  testWidgets('a lost answer: the amber card with a question icon and "Tekshirish" right under it; nothing to type', (
    tester,
  ) async {
    _phone(tester);
    final app = await _openUnknown(tester);
    final card = _key('delete.unknown');
    expect(find.descendant(of: card, matching: find.text(_unknownText)), findsOneWidget);
    expect(
      find.descendant(of: card, matching: find.byWidgetPredicate((w) => _glyph(w, LucideGlyph.circleHelp))),
      findsOneWidget,
    );
    final check = tester.widget<LooklyPillButton>(_key('delete.check'));
    expect(
      (check.label, check.glyph, check.filled, check.danger, check.expand),
      ('Tekshirish', LucideGlyph.refresh, true, false, true),
    );
    expect(
      tester.getRect(_key('delete.check')).top,
      greaterThan(tester.getRect(card).bottom),
      reason: 'under the card',
    );
    expect(
      tester.getRect(_key('delete.check')).top - tester.getRect(card).bottom,
      lessThan(80),
      reason: 'right under it',
    );
    expect(find.text('Bu amalni qaytarib bo‘lmaydi'), findsOneWidget);
    expect(_key('delete.explanation'), findsNothing, reason: 'the mockup leaves the list out here');
    expect(_key('delete.typed'), findsNothing);
    expect(_key('delete.confirm'), findsNothing);
    expect(app.h.backend.calls(P.account), 1);
  });

  testWidgets('"Tekshirish" while it re-sends: the card stays, the pill spins, nothing to type appears', (
    tester,
  ) async {
    _phone(tester);
    final app = await _openUnknown(tester);
    final gate = Gate();
    app.h.backend.gates[P.account] = gate;
    app.h.backend.script(P.account, [JsonReply(404, errorBody('NOT_FOUND'))]);
    await app.tap(_key('delete.check'));
    expect(_key('delete.unknown'), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(_key('delete.check')).loading, isTrue);
    expect(_key('delete.typed'), findsNothing);
    expect(tester.widget<RoundIconButton>(_key('delete.back')).onPressed, isNull);
    expect(app.h.backend.calls(P.account), 2, reason: 'the same DELETE again');
    gate.open();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Hisobingiz o‘chirildi.'), findsOneWidget);
  });

  testWidgets('"Tekshirish" confirming the delete: the card stays and nothing comes back until the sign-out', (
    tester,
  ) async {
    _phone(tester);
    final app = await _openUnknown(tester);
    app.h.backend.script(P.account, [JsonReply(404, errorBody('NOT_FOUND'))]);
    await tester.ensureVisible(_key('delete.check'));
    await tester.tap(_key('delete.check'));
    await _framesUntilGone(app, () {
      expect(_key('delete.unknown'), findsOneWidget);
      expect(_key('delete.typed'), findsNothing);
      expect(_key('delete.confirm'), findsNothing);
      expect(tester.widget<RoundIconButton>(_key('delete.back')).onPressed, isNull);
    });
    await app.settle();
    expect(find.text('Hisobingiz o‘chirildi.'), findsOneWidget);
  });

  testWidgets('a confirmed delete: the pill keeps spinning and back waits until the sign-out', (tester) async {
    _phone(tester);
    final app = await _open(tester);
    await _type(app, 'O‘CHIRISH');
    await tester.ensureVisible(_key('delete.confirm'));
    await tester.tap(_key('delete.confirm'));
    await _framesUntilGone(app, () {
      expect(_confirm(tester).loading, isTrue);
      expect(tester.widget<TextField>(_key('delete.typed')).enabled, isFalse);
      expect(tester.widget<RoundIconButton>(_key('delete.back')).onPressed, isNull);
    });
    expect(app.h.backend.calls(P.account), 1);
  });

  testWidgets('"Tekshirish" refused: the page goes back to the form with the reason, nothing deleted', (tester) async {
    _phone(tester);
    final app = await _openUnknown(tester);
    app.h.backend.script(P.account, [JsonReply(403, errorBody('FORBIDDEN', error: 'Ruxsat yo‘q'))]);
    await app.tap(_key('delete.check'));
    expect(_key('delete.unknown'), findsNothing);
    await tester.scrollUntilVisible(_key('delete.failed'), 200, scrollable: _list());
    expect(tester.widget<Text>(_key('delete.failed')).data, 'Bu amalga ruxsat yo‘q.');
    expect(_key('delete.explanation'), findsOneWidget);
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  });

  testWidgets('back closes the page; opened with nothing under it, it goes to Profile', (tester) async {
    _phone(tester);
    final app = await _open(tester);
    await app.tap(_key('delete.back'));
    expect(find.byType(DeleteAccountScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget, reason: 'the page it was opened from');

    app.router.go(AtlasRoutes.profileDelete);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.tap(_key('delete.back'));
    expect(app.router.routerDelegate.currentConfiguration.uri.toString(), AtlasRoutes.profile);
  });

  testWidgets(
    'screen readers: the title is a header, the card reads every lost thing in order, the field says what to type, the pill says it is off',
    (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      await _open(tester);
      expect(tester.getSemantics(find.text('Bu amalni qaytarib bo‘lmaydi')), isSemantics(isHeader: true));
      await tester.scrollUntilVisible(_key('delete.typed'), 200, scrollable: _list());
      expect(
        tester.getSemantics(_key('delete.typed')),
        isSemantics(isTextField: true, label: 'Tasdiqlash uchun “O‘CHIRISH” deb yozing'),
        reason: 'the field says what to type',
      );
      expect(
        find.bySemanticsLabel(RegExp('^Tasdiqlash uchun')),
        findsOneWidget,
        reason: 'the line above is not read a second time',
      );
      await tester.scrollUntilVisible(_key('delete.explanation'), -200, scrollable: _list());
      // The card is read as one item: its title, then each lost thing on its own line.
      expect(
        tester.getSemantics(_key('delete.explanation')),
        isSemantics(label: ['Hisobingiz darhol va butunlay o‘chiriladi:', for (final (_, l) in _lost) l].join('\n')),
      );
      await tester.scrollUntilVisible(_key('delete.typed'), 200, scrollable: _list());
      expect(
        tester.getSemantics(_key('delete.confirm')),
        isSemantics(label: 'Hisobni butunlay o‘chirish', isButton: true, hasEnabledState: true, isEnabled: false),
      );
      semantics.dispose();
    },
  );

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

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (360.0, 740.0, 24.0, 16.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    // With large text the pill is part of the page, right after the field
    // that enables it (a pinned pill took the room the field needed, so
    // the field was out of view under a disabled button).
    final large = scale > 1.3;
    testWidgets('$w×$h at text $scale: nothing cut, inside the margins, the pill 48 pt and '
        '${large ? 'right after the field, in the page' : 'pinned under the page'}', (tester) async {
      _phone(tester, w: w, h: h, top: top, bottom: bottom);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester);
      expect(tester.takeException(), isNull);
      final back = tester.getRect(_key('delete.back'));
      expect(back.height, greaterThanOrEqualTo(48 - 0.01));
      expect(back.top, greaterThanOrEqualTo(top));

      expectWhole(tester, 'top');
      for (var i = 0; i < 40; i++) {
        for (final k in ['delete.explanation', 'delete.typed']) {
          if (_key(k).evaluate().isEmpty) continue;
          final box = tester.getRect(_key(k));
          expect(box.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: k);
          expect(box.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: k);
        }
        expectWhole(tester, 'step $i');
        final position = tester.state<ScrollableState>(_list()).position;
        if (position.pixels >= position.maxScrollExtent) break;
        position.jumpTo((position.pixels + h / 2).clamp(0, position.maxScrollExtent));
        await tester.pump();
      }
      // At the end of the page: the pill whole, inside the margins, above
      // the home indicator, with the field above it and on screen.
      expect(find.descendant(of: _list(), matching: _key('delete.confirm')), large ? findsOneWidget : findsNothing);
      final pill = tester.getRect(_key('delete.confirm'));
      expect(pill.height, greaterThanOrEqualTo(48 - 0.01));
      expect(pill.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5));
      expect(pill.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));
      expect(pill.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: 'above the home indicator');
      final field = tester.getRect(_key('delete.typed'));
      expect(field.top, greaterThanOrEqualTo(tester.getRect(_list()).top - 0.5), reason: 'the field in view');
      expect(field.bottom, lessThanOrEqualTo(pill.top), reason: 'the field scrolls clear of the pill');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$w×$h at text $scale, a lost answer: nothing cut, "Tekshirish" reachable', (tester) async {
      _phone(tester, w: w, h: h, top: top, bottom: bottom);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _openUnknown(tester);
      expect(tester.takeException(), isNull);
      expectWhole(tester, 'unknown');
      await tester.scrollUntilVisible(_key('delete.check'), 200, scrollable: _list());
      final check = tester.getRect(_key('delete.check'));
      expect(check.height, greaterThanOrEqualTo(48 - 0.01));
      expect(check.bottom, lessThanOrEqualTo(h - bottom + 0.5));
      expectWhole(tester, 'unknown, scrolled');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('320×568 at text 1.6 with the keyboard up and a refusal: nothing overflows, the pill scrolls into view', (
    tester,
  ) async {
    _phone(tester, w: 320, h: 568, top: 20, bottom: 0);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = ProfileApp(tester);
    app.h.backend.script(P.account, [JsonReply(403, errorBody('FORBIDDEN', error: 'Ruxsat yo‘q'))]);
    await app.start();
    unawaited(app.router.push(AtlasRoutes.profileDelete));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await _type(app, 'O‘CHIRISH');
    await app.tap(_key('delete.confirm'));
    tester.view.viewInsets = const FakeViewPadding(bottom: 253 * 3);
    await tester.pump();
    await app.settle();
    expect(tester.takeException(), isNull);
    // The pill is in the page at this size: it scrolls into view above the
    // keyboard, the refusal with it.
    await tester.drag(_list(), const Offset(0, -2000));
    await app.settle();
    final pill = tester.getRect(_key('delete.confirm'));
    expect(pill.bottom, lessThanOrEqualTo(568 - 253 + 0.5), reason: 'above the keyboard');
    expect(tester.getRect(_key('delete.failed')).bottom, lessThanOrEqualTo(pill.top));
  });
}
