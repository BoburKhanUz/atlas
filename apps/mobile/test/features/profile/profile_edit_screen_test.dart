import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/profile/birth_date_field.dart' show tooYoungMessage;
import 'package:atlas_mobile/core/profile/options.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_card.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_edit_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/birth_date_wheels.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// The profile editor (the owner's mockup `design/m5-profile-edit.png`) with
/// the app's real font.

Finder _key(String k) => find.byKey(Key(k));

/// The editor's list (the profile tab's list is under it, a text field has its own).
Finder _list() => find.descendant(of: find.byType(ProfileEditScreen), matching: find.byType(Scrollable)).first;

/// 8 December 2026, 10:00 in Tashkent.
final _clock = birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 8, 5));

Future<ProfileApp> _open(WidgetTester tester, {Map<String, Object?>? profile}) async {
  final app = ProfileApp(tester);
  app.h.backend.handlers[P.profile] = (r) =>
      r.method == 'PATCH' ? JsonReply(200, patchResponseJson()) : JsonReply(200, profile ?? _profile());
  await app.start(overrides: [_clock]);
  unawaited(app.router.push(AtlasRoutes.profileEdit));
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

Map<String, Object?> _profile({List<String>? favoriteColors, List<String>? dislikedColors, String? birthDate}) =>
    profileJson(
      name: 'Dilnoza',
      birthDate: birthDate,
      preferredStyles: const ['casual', 'minimal', 'classic'],
      dislikedStyles: const ['sporty'],
      favoriteColors: favoriteColors ?? const ['beige', 'olive', 'cream'],
      dislikedColors: dislikedColors ?? const ['orange'],
    );

LooklyChoicePill _pill(WidgetTester tester, String k) => tester.widget<LooklyChoicePill>(_key(k));

/// From the top of the list, scrolls until [k] is built.
Future<void> _show(WidgetTester tester, String k) async {
  tester.state<ScrollableState>(_list()).position.jumpTo(0);
  await tester.pump();
  await tester.scrollUntilVisible(_key(k), 200, scrollable: _list());
  await tester.pump();
}

/// Picks 9 December 2008 on the wheels (from the picker's 1 January 2006):
/// 18 tomorrow by [_clock].
Future<void> _pickUnder18(ProfileApp app, WidgetTester tester) async {
  await _show(tester, 'profileEdit.birthDate');
  await app.tap(_key('profileEdit.birthDate'));
  await turn(tester, 'year', 2); // 2008
  await turn(tester, 'month', 11); // dekabr
  await turn(tester, 'day', 8); // 9
  await app.tap(_key('birthDate.done'));
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the mockup\'s parts: the name card, four choice cards, the note, "Saqlash" pinned', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await _open(tester);
    expect(find.byType(ProfileEditScreen), findsOneWidget);
    expect(find.text('Profilni tahrirlash'), findsOneWidget);
    expect(tester.widget<RoundIconButton>(_key('profileEdit.back')).glyph, LucideGlyph.chevronLeft);
    expect(find.byType(AppBar), findsNothing, reason: 'the round back button and the centred title instead');

    expect(find.descendant(of: _key('profileEdit.nameCard'), matching: find.text('Ism')), findsOneWidget);
    expect(tester.widget<TextField>(_key('profileEdit.name')).controller!.text, 'Dilnoza');

    for (final (card, glyph, title, subtitle) in [
      ('profileEdit.likedStyles', LucideGlyph.thumbsUp, 'Yoqadigan uslublar', null),
      ('profileEdit.dislikedStyles', LucideGlyph.thumbsDown, 'Yoqmaydigan uslublar', null),
      ('profileEdit.likedColors', LucideGlyph.heart, 'Sevimli ranglar', 'Ko‘pi bilan 20 ta'),
      ('profileEdit.dislikedColors', LucideGlyph.thumbsDown, 'Yoqmaydigan ranglar', 'Ko‘pi bilan 20 ta'),
    ]) {
      await _show(tester, card);
      final c = tester.widget<ChoiceCard>(_key(card));
      expect((c.glyph, c.title, c.subtitle), (glyph, title, subtitle), reason: card);
    }

    // Every style and every colour (all 23, not the mockup's ten) on both cards.
    for (final prefix in ['profileEdit.likedStyle', 'profileEdit.dislikedStyle']) {
      for (final o in StyleOption.values) {
        await _show(tester, '$prefix.${o.name}');
        expect(_key('$prefix.${o.name}'), findsOneWidget);
      }
      expect(_key('$prefix.${StyleOption.values.length}'), findsNothing);
    }
    for (final prefix in ['profileEdit.likedColor', 'profileEdit.dislikedColor']) {
      for (final o in ColorOption.values) {
        await _show(tester, '$prefix.${o.name}');
        expect(_pill(tester, '$prefix.${o.name}').swatch, o.swatch, reason: '$prefix.${o.name}');
      }
    }
    expect(ColorOption.values, hasLength(23));

    await _show(tester, 'profileEdit.likedStyle.casual');
    for (final (k, selected) in [
      ('profileEdit.likedStyle.casual', true),
      ('profileEdit.likedStyle.minimal', true),
      ('profileEdit.likedStyle.classic', true),
      ('profileEdit.likedStyle.formal', false),
    ]) {
      expect(_pill(tester, k).selected, selected, reason: k);
    }
    await _show(tester, 'profileEdit.dislikedStyle.sporty');
    expect(_pill(tester, 'profileEdit.dislikedStyle.sporty').selected, isTrue);
    await _show(tester, 'profileEdit.likedColor.olive');
    final olive = _pill(tester, 'profileEdit.likedColor.olive');
    expect((olive.selected, olive.swatch, olive.label), (true, ColorOption.olive.swatch, 'Zaytun'));
    await _show(tester, 'profileEdit.dislikedColor.orange');
    expect(_pill(tester, 'profileEdit.dislikedColor.orange').selected, isTrue);

    await _show(tester, 'profileEdit.bodyNote');
    expect(
      find.descendant(
        of: _key('profileEdit.bodyNote'),
        matching: find.text('Jins, bichim va o‘lchamlarni hozircha bu yerda o‘zgartirib bo‘lmaydi.'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: _key('profileEdit.bodyNote'),
        matching: find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == LucideGlyph.info),
      ),
      findsOneWidget,
    );
    final save = tester.widget<LooklyPillButton>(_key('profileEdit.save'));
    expect((save.label, save.glyph, save.filled, save.expand), ('Saqlash', LucideGlyph.check, true, true));
  });

  testWidgets('a tap chooses or drops a pill; the change is what is saved', (tester) async {
    final app = await _open(tester);
    await _show(tester, 'profileEdit.likedStyle.formal');
    await app.tap(_key('profileEdit.likedStyle.formal'));
    await app.tap(_key('profileEdit.likedStyle.casual'));
    expect(_pill(tester, 'profileEdit.likedStyle.formal').selected, isTrue);
    expect(_pill(tester, 'profileEdit.likedStyle.casual').selected, isFalse);
    await app.tap(_key('profileEdit.save'));
    final patch = app.h.backend.to(P.profile).where((r) => r.method == 'PATCH').single;
    final body = jsonDecode(patch.bodyText) as Map;
    expect((body['preferences'] as Map)['preferredStyles'], unorderedEquals(['minimal', 'classic', 'formal']));
  });

  for (final (field, prefix) in [
    ('favoriteColors', 'profileEdit.likedColor'),
    ('dislikedColors', 'profileEdit.dislikedColor'),
  ]) {
    testWidgets('$field: 20 chosen, the others cannot be added, a chosen one can still be dropped', (tester) async {
      final twenty = [for (final o in ColorOption.values.take(20)) o.wire];
      await _open(
        tester,
        profile: field == 'favoriteColors'
            ? _profile(favoriteColors: twenty, dislikedColors: const [])
            : _profile(favoriteColors: const [], dislikedColors: twenty),
      );
      final rest = ColorOption.values.skip(20).first;
      await _show(tester, '$prefix.${rest.name}');
      expect(_pill(tester, '$prefix.${rest.name}').onTap, isNull);
      final first = ColorOption.values.first;
      await _show(tester, '$prefix.${first.name}');
      expect(_pill(tester, '$prefix.${first.name}').selected, isTrue);
      expect(_pill(tester, '$prefix.${first.name}').onTap, isNotNull);
    });
  }

  testWidgets('while it is saved: back, the system back and every choice wait; the pill spins', (tester) async {
    final app = await _open(tester);
    final gate = Gate();
    app.h.backend.gates[P.profile] = gate;
    await tester.enterText(_key('profileEdit.name'), 'Dilnoza K'); // a change, so there is something to send
    await app.settle();
    await app.tap(_key('profileEdit.save'));
    expect(tester.widget<LooklyPillButton>(_key('profileEdit.save')).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('profileEdit.back')).onPressed, isNull);
    expect(tester.widget<TextField>(_key('profileEdit.name')).enabled, isFalse);
    await _show(tester, 'profileEdit.likedStyle.formal');
    expect(_pill(tester, 'profileEdit.likedStyle.formal').onTap, isNull);
    await _show(tester, 'profileEdit.dislikedColor.navy');
    expect(_pill(tester, 'profileEdit.dislikedColor.navy').onTap, isNull);
    await tester.binding.handlePopRoute(); // the system back button
    await app.settle();
    expect(find.byType(ProfileEditScreen), findsOneWidget, reason: 'the change is not left half sent');
    gate.open();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(find.text('Profil saqlandi'), findsOneWidget);
  });

  testWidgets('a failed save says why above the pill, keeps the edits and offers "Qayta urinish"', (tester) async {
    final app = await _open(tester);
    app.h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? TransportFailure(DioExceptionType.connectionError) : JsonReply(200, _profile());
    await tester.enterText(_key('profileEdit.name'), 'Dilnoza Karimova');
    await app.settle();
    await app.tap(_key('profileEdit.save'));
    expect(find.textContaining('O‘zgarishlaringiz saqlanib qoldi.'), findsOneWidget);
    final save = tester.widget<LooklyPillButton>(_key('profileEdit.save'));
    expect((save.label, save.glyph), ('Qayta urinish', LucideGlyph.refresh));
    expect(
      tester.getRect(_key('profileEdit.failure')).bottom,
      lessThanOrEqualTo(tester.getRect(_key('profileEdit.save')).top),
    );
    expect(tester.widget<TextField>(_key('profileEdit.name')).controller!.text, 'Dilnoza Karimova');
    expect(
      find.ancestor(
        of: _key('profileEdit.failure'),
        matching: find.byWidgetPredicate((w) => w is Semantics && (w.properties.liveRegion ?? false)),
      ),
      findsOneWidget,
      reason: 'a screen reader hears it',
    );

    // "Qayta urinish" sends the same change again; this time it is saved.
    app.h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? JsonReply(200, patchResponseJson()) : JsonReply(200, _profile());
    await app.tap(_key('profileEdit.save'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    final patches = app.h.backend.to(P.profile).where((r) => r.method == 'PATCH').toList();
    expect(patches, hasLength(2));
    expect(patches.last.bodyText, patches.first.bodyText);
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(find.text('Profil saqlandi'), findsOneWidget);
  });

  testWidgets('a failed save with the keyboard up on a small phone at text 1.6: nothing overflows, the pill shows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 20 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = await _open(tester);
    app.h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? TransportFailure(DioExceptionType.connectionError) : JsonReply(200, _profile());
    await tester.enterText(_key('profileEdit.name'), 'Dilnoza Karimova');
    await app.settle();
    await app.tap(_key('profileEdit.save'));
    expect(_key('profileEdit.failure'), findsOneWidget);

    tester.view.viewInsets = const FakeViewPadding(bottom: 253 * 3); // the keyboard
    await tester.pump();
    await app.settle();
    expect(tester.takeException(), isNull);
    final save = tester.getRect(_key('profileEdit.save'));
    expect(save.bottom, lessThanOrEqualTo(568 - 253 + 0.5), reason: 'above the keyboard');
    expect(save.height, greaterThanOrEqualTo(48 - 0.01));
  });

  testWidgets('an empty name says so under the field and the pill waits', (tester) async {
    await _open(tester);
    await tester.enterText(_key('profileEdit.name'), '   ');
    await tester.pump();
    expect(find.text('Ism bo‘sh bo‘lmasin'), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(_key('profileEdit.save')).onPressed, isNull);
  });

  List<Map<String, Object?>> patches(ProfileApp app) => [
    for (final r in app.h.backend.to(P.profile).where((r) => r.method == 'PATCH'))
      jsonDecode(r.bodyText) as Map<String, Object?>,
  ];

  testWidgets('the birth date (M8.4): under the name, picked on the wheels, saved as a calendar date', (tester) async {
    final app = await _open(tester);
    final name = tester.getRect(_key('profileEdit.nameCard'));
    final card = tester.getRect(_key('profileEdit.birthDateCard'));
    expect(card.top, greaterThan(name.bottom), reason: 'right under the name card');
    expect(
      find.descendant(of: _key('profileEdit.birthDateCard'), matching: find.text('Tug‘ilgan sana')),
      findsOneWidget,
    );

    await app.tap(_key('profileEdit.birthDate'));
    await turn(tester, 'year', -8); // 1998
    await turn(tester, 'month', 2); // mart
    await turn(tester, 'day', 14); // 15
    await app.tap(_key('birthDate.done'));
    expect(
      find.descendant(of: _key('profileEdit.birthDateCard'), matching: find.text('1998-yil 15-mart')),
      findsOneWidget,
    );

    await app.tap(_key('profileEdit.save'));
    expect(patches(app), [
      {'birthDate': '1998-03-15'},
    ]);
  });

  testWidgets('a saved birth date is shown; it can be changed, not cleared', (tester) async {
    final app = await _open(tester, profile: _profile(birthDate: '1995-07-04'));
    expect(find.text('1995-yil 4-iyul'), findsOneWidget);
    expect(_key('profileEdit.birthDate.clear'), findsNothing);
    await app.tap(_key('profileEdit.birthDate'));
    // The saved date is an answer already: "Tayyor" works at once.
    expect(tester.widget<Text>(_key('birthDate.value')).data, '1995-yil 4-iyul');
    await turn(tester, 'day', 1);
    await app.tap(_key('birthDate.done'));
    await app.tap(_key('profileEdit.save'));
    expect(patches(app), [
      {'birthDate': '1995-07-05'},
    ]);
  });

  testWidgets('a date of someone under 18: said under the field, "Saqlash" waits, nothing sent', (tester) async {
    final app = await _open(tester);
    await _pickUnder18(app, tester);
    expect(find.text('2008-yil 9-dekabr'), findsOneWidget); // 18 tomorrow
    expect(find.text(tooYoungMessage), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(_key('profileEdit.save')).onPressed, isNull);

    await app.tap(_key('profileEdit.birthDate'));
    await turn(tester, 'day', -1); // 8 December 2008: 18 today
    await app.tap(_key('birthDate.done'));
    expect(find.text(tooYoungMessage), findsNothing);
    await app.tap(_key('profileEdit.save'));
    expect(patches(app), [
      {'birthDate': '2008-12-08'},
    ]);
  });

  testWidgets('the date the server holds is not judged by the phone: no under-18 message, other changes save', (
    tester,
  ) async {
    // 2008-12-09 was accepted on the server's day; this phone's clock reads
    // 8 December 2026, so the date would look under 18 if judged again.
    final app = await _open(tester, profile: _profile(birthDate: '2008-12-09'));
    expect(find.text('2008-yil 9-dekabr'), findsOneWidget);
    expect(find.text(tooYoungMessage), findsNothing);
    await tester.enterText(_key('profileEdit.name'), 'Dilnoza K');
    await app.tap(_key('profileEdit.save'));
    expect(patches(app), [
      {'name': 'Dilnoza K'},
    ]);
  });

  testWidgets("the server's refusal of the date is shown under the field and the edit is kept", (tester) async {
    final app = await _open(tester);
    app.h.backend.handlers[P.profile] = (r) => r.method == 'PATCH'
        ? JsonReply(
            400,
            errorBody(
              'VALIDATION_ERROR',
              // The server's `error` is the first detail's message.
              error: 'Tug‘ilgan sana noto‘g‘ri.',
              details: [
                {'path': 'birthDate', 'message': 'Tug‘ilgan sana noto‘g‘ri.'},
              ],
            ),
          )
        : JsonReply(200, _profile());
    await app.tap(_key('profileEdit.birthDate'));
    await turn(tester, 'year', -1);
    await app.tap(_key('birthDate.done'));
    await app.tap(_key('profileEdit.save'));
    expect(
      find.descendant(of: _key('profileEdit.birthDateCard'), matching: find.text('Tug‘ilgan sana noto‘g‘ri.')),
      findsOneWidget,
    );
    expect(find.text('Tug‘ilgan sana noto‘g‘ri.'), findsOneWidget, reason: 'said once, under the field');
    expect(tester.widget<Text>(_key('profileEdit.failure')).data, 'Saqlab bo‘lmadi. O‘zgarishlaringiz saqlanib qoldi.');
    expect(find.text('2005-yil 1-yanvar'), findsOneWidget);
  });

  testWidgets('screen readers: each pill is one button that says whether it is chosen', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester);
    expect(
      tester.getSemantics(_key('profileEdit.likedStyle.casual')),
      matchesSemantics(
        label: 'Kundalik',
        isButton: true,
        hasSelectedState: true,
        isSelected: true,
        hasEnabledState: true,
        isEnabled: true,
        isFocusable: true,
        hasTapAction: true,
      ),
    );
    // The field is read as "Ism" with its text; the "n / 60" count is not
    // read on every keystroke (the field itself tells the 60 limit).
    expect(
      tester.getSemantics(_key('profileEdit.name')),
      isSemantics(label: 'Ism', value: 'Dilnoza', isTextField: true, maxValueLength: 60),
    );
    await tester.tap(_key('profileEdit.name'));
    await tester.enterText(_key('profileEdit.name'), 'Dilnoza K');
    await tester.pump();
    expect(find.bySemanticsLabel(RegExp(r'^\d+ / 60$')), findsNothing);
    expect(find.text('9 / 60'), findsOneWidget);
    expect(
      tester.getSemantics(_key('profileEdit.back')),
      matchesSemantics(label: 'Orqaga', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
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

  for (final (w, h, top, bottom, scale, dated) in [
    (390.0, 844.0, 47.0, 34.0, 1.0, false),
    (390.0, 844.0, 47.0, 34.0, 1.6, false),
    (320.0, 568.0, 20.0, 0.0, 1.0, false),
    (320.0, 568.0, 20.0, 0.0, 1.6, false),
    // A long date and the under-18 message together.
    (320.0, 568.0, 20.0, 0.0, 1.0, true),
    (320.0, 568.0, 20.0, 0.0, 1.6, true),
  ]) {
    testWidgets(
      '$w×$h at text $scale${dated ? ', an under-18 date picked' : ''}: nothing cut, the pills inside their cards, "Saqlash" pinned',
      (tester) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = await _open(tester);
        expect(tester.takeException(), isNull);
        if (dated) {
          await _pickUnder18(app, tester);
          await tester.scrollUntilVisible(find.text(tooYoungMessage), 100, scrollable: _list());
          final card = tester.getRect(_key('profileEdit.birthDateCard'));
          for (final inside in [find.text(tooYoungMessage), _key('profileEdit.birthDate')]) {
            final r = tester.getRect(inside);
            expect(r.left >= card.left && r.right <= card.right && r.bottom <= card.bottom, isTrue, reason: '$inside');
          }
          expect(tester.getRect(_key('profileEdit.birthDate')).height, greaterThanOrEqualTo(48 - 0.01));
          tester.state<ScrollableState>(_list()).position.jumpTo(0);
          await tester.pump();
        }

        final back = tester.getRect(_key('profileEdit.back'));
        expect(back.height, greaterThanOrEqualTo(48 - 0.01));
        expect(back.top, greaterThanOrEqualTo(top));
        final title = tester.getRect(find.text('Profilni tahrirlash'));
        expect(title.left, greaterThanOrEqualTo(back.right));
        expect(title.right, lessThanOrEqualTo(w - 16));

        final save = tester.getRect(_key('profileEdit.save'));
        expect(save.height, greaterThanOrEqualTo(48 - 0.01));
        expect(save.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5));
        expect(save.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));
        expect(save.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: 'above the home indicator');

        // Scrolled through: every word whole, every card inside the margins.
        expectWhole(tester, 'top');
        for (var i = 0; i < 60; i++) {
          final position = tester.state<ScrollableState>(_list()).position;
          for (final card in [
            'profileEdit.nameCard',
            'profileEdit.birthDateCard',
            'profileEdit.likedStyles',
            'profileEdit.dislikedStyles',
            'profileEdit.likedColors',
            'profileEdit.dislikedColors',
          ]) {
            if (_key(card).evaluate().isEmpty) continue;
            final box = tester.getRect(_key(card));
            expect(box.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: card);
            expect(box.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: card);
            for (final p in find.descendant(of: _key(card), matching: find.byType(LooklyChoicePill)).evaluate()) {
              final r = tester.getRect(find.byWidget(p.widget));
              expect(
                r.left,
                greaterThanOrEqualTo(box.left),
                reason: '${(p.widget as LooklyChoicePill).label} in $card',
              );
              expect(r.right, lessThanOrEqualTo(box.right), reason: '${(p.widget as LooklyChoicePill).label} in $card');
              expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: (p.widget as LooklyChoicePill).label);
            }
          }
          if (position.pixels >= position.maxScrollExtent) break;
          await tester.drag(_list(), const Offset(0, -250));
          await tester.pump();
          expectWhole(tester, 'step $i');
        }
        final note = tester.getRect(_key('profileEdit.bodyNote'));
        expect(
          note.bottom,
          lessThanOrEqualTo(tester.getRect(_key('profileEdit.save')).top),
          reason: 'the note scrolls clear of the pill',
        );
        expect(tester.takeException(), isNull);
      },
    );
  }
}
