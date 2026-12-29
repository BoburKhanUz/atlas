import 'dart:async';
import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/language/app_language_controller.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/features/language/presentation/language_screen.dart';
import 'package:atlas_mobile/features/language/presentation/language_settings_screen.dart';
import 'package:flutter/semantics.dart' show LocaleStringAttribute;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../core/language/app_language_controller_test.dart' show proposalPath;
import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/screens_app.dart';

/// The first-launch language screen (`design/m3-language-screen.jpg`) and
/// the profile's language picker (`design/m3-language-profile.jpg`) in the
/// real app on the fake backend (docs/plan/M3.md).
void main() {
  setUpAll(loadAppFonts);

  Future<(SessionHarness, ProviderContainer)> pumpApp(
    WidgetTester tester, {
    SessionHarness? harness,
    Locale phone = const Locale('ru', 'RU'),
    AppLanguage? chosen,
    bool signedIn = false,
    bool showIntro = true,
  }) async {
    final h = harness ?? SessionHarness(stored: signedIn ? livePair(1) : null);
    h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? profilePatchReply(r) : JsonReply(200, defaultProfileJson());
    final container = ProviderContainer(
      overrides: appOverrides(h, language: chosen, deviceLocale: phone, showIntro: showIntro),
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle(tester);
    return (h, container);
  }

  String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  bool isChecked(WidgetTester tester, String key) =>
      tester.getSemantics(find.byKey(Key(key))).getSemanticsData().flagsCollection.isChecked == CheckedState.isTrue;

  /// The parts of a language option's spoken label with the locale each is
  /// read in (null: the app's).
  List<(String, String?)> spokenParts(WidgetTester tester, String key) {
    final label = tester.getSemantics(find.byKey(Key(key))).getSemanticsData().attributedLabel;
    final parts = <(String, String?)>[];
    var at = 0;
    final spans = [
      for (final a in label.attributes)
        if (a is LocaleStringAttribute) a,
    ]..sort((a, b) => a.range.start.compareTo(b.range.start));
    for (final a in spans) {
      if (a.range.start > at) parts.add((label.string.substring(at, a.range.start), null));
      parts.add((label.string.substring(a.range.start, a.range.end), a.locale.toLanguageTag()));
      at = a.range.end;
    }
    if (at < label.string.length) parts.add((label.string.substring(at), null));
    return parts;
  }

  group('the first launch', () {
    testWidgets('a screen reader says each language in its own voice', (tester) async {
      await pumpApp(tester);
      expect(spokenParts(tester, 'language.uz'), [('O‘zbekcha', 'uz'), (', ', null), ('Asosiy til', 'uz')]);
      expect(spokenParts(tester, 'language.en'), [('English', 'en'), (', ', null), ('English language', 'en')]);
      expect(spokenParts(tester, 'language.ru'), [('Русский', 'ru'), (', ', null), ('Русский язык', 'ru')]);
    });

    testWidgets('the phone in Russian: the screen in Russian with Русский chosen; one tap continues', (tester) async {
      final (h, c) = await pumpApp(tester);
      expect(path(c), AtlasRoutes.language);
      expect(find.text('Выберите язык'), findsOneWidget);
      expect(find.text('Пользуйтесь Lookly на удобном для вас языке.'), findsOneWidget);
      expect(find.text('Продолжить'), findsOneWidget);
      // Each language under its own name, with the mockup's line.
      expect(find.text('O‘zbekcha'), findsOneWidget);
      expect(find.text('Asosiy til'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Русский'), findsOneWidget);
      expect(isChecked(tester, 'language.ru'), isTrue);
      expect(isChecked(tester, 'language.uz'), isFalse);
      expect(h.backend.calls(proposalPath), 0, reason: 'the phone\'s language is enough');

      await tester.tap(find.byKey(const Key('language.continue')));
      await settle(tester);
      expect(path(c), AtlasRoutes.intro, reason: 'the intro slides come next');
      expect(h.kv.values[AppLanguageController.storageKey], 'ru');
    });

    testWidgets('a tap on a language shows the screen in it at once; "Davom etish" keeps it', (tester) async {
      final (h, c) = await pumpApp(tester);
      await tester.tap(find.byKey(const Key('language.uz')));
      await settle(tester);
      expect(find.text('Ilova tilini tanlang'), findsOneWidget);
      expect(find.text('Lookly’dan sizga qulay bo‘lgan tilda foydalaning.'), findsOneWidget);
      expect(find.text('Davom etish'), findsOneWidget);
      expect(isChecked(tester, 'language.uz'), isTrue);
      expect(h.kv.values[AppLanguageController.storageKey], isNull, reason: 'not kept before "Davom etish"');

      await tester.tap(find.byKey(const Key('language.en')));
      await settle(tester);
      expect(find.text('Choose your language'), findsOneWidget);
      await tester.tap(find.byKey(const Key('language.continue')));
      await settle(tester);
      expect(path(c), AtlasRoutes.intro);
      expect(h.kv.values[AppLanguageController.storageKey], 'en');
    });

    testWidgets('a phone in another language: the server\'s proposal is chosen', (tester) async {
      final h = SessionHarness();
      h.backend.script(proposalPath, [
        JsonReply(200, {'country': 'GB', 'language': 'en'}),
      ]);
      final (_, c) = await pumpApp(tester, harness: h, phone: const Locale('de', 'DE'));
      expect(path(c), AtlasRoutes.language);
      expect(find.text('Choose your language'), findsOneWidget);
      expect(isChecked(tester, 'language.en'), isTrue);
    });

    testWidgets('neither, and no network: Uzbek is chosen', (tester) async {
      final (h, c) = await pumpApp(tester, harness: SessionHarness(online: false), phone: const Locale('de'));
      expect(path(c), AtlasRoutes.language);
      expect(find.text('Ilova tilini tanlang'), findsOneWidget);
      expect(isChecked(tester, 'language.uz'), isTrue);
      expect(h.backend.calls(proposalPath), 0);
    });

    testWidgets('once chosen, the next start goes straight on', (tester) async {
      final h = SessionHarness();
      h.kv.values[AppLanguageController.storageKey] = 'en';
      final (_, c) = await pumpApp(tester, harness: h, showIntro: false);
      expect(path(c), AtlasRoutes.emailSignIn);
      expect(find.byType(LanguageScreen), findsNothing);
    });

    testWidgets('a signed-in user (an older install) never sees it and keeps Uzbek', (tester) async {
      final (h, c) = await pumpApp(tester, signedIn: true);
      expect(path(c), AtlasRoutes.home);
      expect(find.byType(LanguageScreen), findsNothing);
      expect(h.kv.values[AppLanguageController.storageKey], 'uz');
    });

    for (final size in const [Size(320, 568), Size(360, 800)]) {
      for (final scale in const [1.0, 1.6, 2.0]) {
        for (final language in AppLanguage.values) {
          testWidgets('${language.name} at ${size.width.toInt()}×${size.height.toInt()}, text $scale: '
              'nothing overflows, "Davom etish" is whole on screen, every choice can be reached', (tester) async {
            tester.view.physicalSize = size * 3;
            tester.view.devicePixelRatio = 3;
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.view.reset);
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            await pumpApp(tester, phone: language.locale);
            expect(tester.takeException(), isNull);
            final button = tester.getRect(find.byKey(const Key('language.continue')));
            expect(button.top, greaterThanOrEqualTo(0));
            expect(button.bottom, lessThanOrEqualTo(size.height));
            expect(button.height, greaterThanOrEqualTo(48));
            for (final l in AppLanguage.values) {
              final option = find.byKey(Key('language.${l.name}'));
              await tester.ensureVisible(option);
              await tester.pump();
              final rect = tester.getRect(option);
              expect(rect.height, greaterThanOrEqualTo(48), reason: l.name);
              expect(rect.bottom, lessThanOrEqualTo(button.top), reason: '${l.name} clear of the button');
            }
            if (size.height >= 800 && scale == 1.0) {
              expect(
                tester.getSize(find.byKey(const Key('language.illustration'))).height,
                greaterThan(150),
                reason: 'the picture on a tall phone',
              );
            }
          });
        }
      }
    }

    // The illustration is painted on near-white. In the dark look it is the
    // copy with that white removed (tool/design/language_dark.py), on the
    // page itself: no white rectangle and no card (owner, 2026-12-23).
    for (final (look, asset) in [
      (Brightness.light, 'assets/illustrations/language.webp'),
      (Brightness.dark, 'assets/illustrations/language_dark.webp'),
    ]) {
      testWidgets('in the ${look.name} look the picture is $asset, straight on the page', (tester) async {
        final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: look);
        await app.start(signedIn: false, language: null);
        expect(find.byType(LanguageScreen), findsOneWidget);
        final picture = find.byKey(const Key('language.illustration'));
        final image = tester.widget<Image>(find.descendant(of: picture, matching: find.byType(Image)));
        expect((image.image as AssetImage).assetName, asset);
        expect(find.descendant(of: picture, matching: find.byType(ClipRRect)), findsNothing);
        expect(find.descendant(of: picture, matching: find.byType(DecoratedBox)), findsNothing);
      });
    }
  });

  group('the profile', () {
    testWidgets('the language row opens the picker; a tap changes the app at once and saves it in the profile', (
      tester,
    ) async {
      final (h, c) = await pumpApp(tester, signedIn: true, chosen: AppLanguage.uz);
      c.read(routerProvider).go(AtlasRoutes.profile);
      await settle(tester);
      final row = find.byKey(const Key('profile.language'));
      await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
      // Clear of the floating tab bar, as a user would scroll it.
      await tester.runAsync(() => Scrollable.ensureVisible(tester.element(row), alignment: 0.5));
      await settle(tester);
      expect(find.descendant(of: row, matching: find.text('Ilova tili')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('O‘zbekcha')), findsOneWidget);
      await tester.tap(row);
      await settle(tester);
      expect(find.byType(LanguageSettingsScreen), findsOneWidget);
      expect(find.text('Til darhol o‘zgaradi.'), findsOneWidget);
      // The phone is in Russian: the line is under Русский only.
      expect(
        find.descendant(of: find.byKey(const Key('languageSettings.ru')), matching: find.text('Telefoningiz tili')),
        findsOneWidget,
      );
      expect(find.text('Telefoningiz tili'), findsOneWidget);
      expect(find.text('UZ'), findsOneWidget);
      expect(isChecked(tester, 'languageSettings.uz'), isTrue);
      // The name in its own voice; the line about the phone in the app's.
      expect(spokenParts(tester, 'languageSettings.ru'), [('Русский', 'ru'), (', Telefoningiz tili', null)]);
      expect(spokenParts(tester, 'languageSettings.en'), [('English', 'en')]);

      await tester.tap(find.byKey(const Key('languageSettings.en')));
      await settle(tester);
      expect(find.text('App language'), findsOneWidget);
      expect(find.text('The language changes right away.'), findsOneWidget);
      expect(find.text('Your phone’s language'), findsOneWidget);
      expect(isChecked(tester, 'languageSettings.en'), isTrue);
      expect(h.kv.values[AppLanguageController.storageKey], 'en');
      final patch = h.backend.to(P.profile).where((r) => r.method == 'PATCH').single;
      expect(jsonDecode(patch.bodyText), {'language': 'en'});
      expect(patch.header('Accept-Language'), 'en');
      expect(h.kv.values[LocalUserData.languageSyncedKey('u1')], 'en');

      await tester.tap(find.byKey(const Key('languageSettings.back')));
      await settle(tester);
      expect(path(c), AtlasRoutes.profile);
      expect(find.descendant(of: row, matching: find.text('App language')), findsOneWidget);
      expect(find.descendant(of: row, matching: find.text('English')), findsOneWidget);
    });

    for (final size in const [Size(320, 568), Size(360, 800)]) {
      for (final (language, scale) in [
        for (final l in AppLanguage.values)
          for (final s in const [1.6, 2.0]) (l, s),
      ]) {
        testWidgets('the picker in ${language.name} at ${size.width.toInt()}×${size.height.toInt()}, text $scale: '
            'nothing overflows, every choice can be reached', (tester) async {
          tester.view.physicalSize = size * 3;
          tester.view.devicePixelRatio = 3;
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final (_, c) = await pumpApp(tester, signedIn: true, chosen: language);
          c.read(routerProvider).go(AtlasRoutes.profileLanguage);
          await settle(tester);
          expect(tester.takeException(), isNull);
          for (final l in AppLanguage.values) {
            final option = find.byKey(Key('languageSettings.${l.name}'));
            await tester.ensureVisible(option);
            await tester.pump();
            expect(tester.getSize(option).height, greaterThanOrEqualTo(48));
          }
        });
      }
    }
  });
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 25; i++) {
    await tester.pump(const Duration(milliseconds: 40));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}
