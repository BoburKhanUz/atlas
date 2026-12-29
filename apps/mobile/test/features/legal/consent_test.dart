import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/legal/consent_gate.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/legal/presentation/consent_screen.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/delete_account_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/birth_date_wheels.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../onboarding/onboarding_flow_test.dart' show profileJson, profilePath;

/// The real app on a fake backend, signed in as u1; the consent check asks
/// the backend (GET /api/v1/auth/me) like the app does.
Future<(SessionHarness, ProviderContainer)> pumpSignedIn(
  WidgetTester tester, {
  required bool consentRequired,
  bool onboarded = true,
  String? ageStatus = 'ok',
  Map<String, Object?>? consents,
}) async {
  final h = SessionHarness(stored: pair(1));
  h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: consentRequired, ageStatus: ageStatus))]);
  if (consents != null) h.backend.script(P.consents, [JsonReply(200, consents)]);
  final container = ProviderContainer(
    overrides: [
      ...appOverrides(h, onboarded: onboarded, consentRequired: null),
      birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4)),
    ],
  );
  addTearDown(container.dispose);
  unawaited(h.session.restore());
  await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
  await settle(tester);
  return (h, container);
}

String path(ProviderContainer c) => c.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

/// Back from a pushed screen (the page transition outlasts [settle]): its
/// round back [button], or the app bar's.
Future<void> back(WidgetTester tester, {Finder? button}) async {
  if (button != null) {
    await tester.tap(button);
  } else {
    await tester.pageBack();
  }
  await tester.pump(const Duration(seconds: 1));
  await settle(tester);
}

/// Ticks the one box itself; its sentence holds the links.
Future<void> tickConsent(WidgetTester tester) =>
    tap(tester, find.descendant(of: find.byKey(const Key('consent.accepted')), matching: find.byType(Checkbox)));

void main() {
  setUpAll(loadAppFonts);

  testWidgets('changed texts: the app opens on the consent screen; accepting sends the version and opens Home', (
    tester,
  ) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true);
    expect(path(c), AtlasRoutes.consent);
    expect(find.byType(ConsentScreen), findsOneWidget);
    expect(find.text('Hujjatlar yangilandi'), findsOneWidget);

    expect(find.byType(Checkbox), findsOneWidget, reason: 'both AI consents are still in force');
    expect(find.byKey(const Key('consent.birthDate')), findsNothing, reason: 'the account has one');
    expect(
      find.text('Foydalanish shartlari va Maxfiylik siyosatiga roziman. 18 yoshga to‘lganman.', findRichText: true),
      findsOneWidget,
    );
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(
      find.text(
        'Davom etish uchun 18 yoshga to‘lganingizni tasdiqlang, Foydalanish shartlari va Maxfiylik siyosatiga rozilik bering.',
      ),
      findsOneWidget,
    );
    expect(h.backend.calls(P.legalConsent), 0);

    h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    final sent = h.backend.to(P.legalConsent).single;
    expect(jsonDecode(sent.bodyText), {'acceptedLegalVersion': '2026-10-17-draft', 'ageConfirmed': true});
    expect(sent.header('Authorization'), isNotNull);
    expect(path(c), AtlasRoutes.home);
    expect(c.read(consentGateProvider).status, ConsentStatus.notRequired);
  });

  testWidgets('the consent screen shares the sign-in\'s look: a 40 pt title, the 56 pt violet pill', (tester) async {
    useRoomyPhone(tester);
    await pumpSignedIn(tester, consentRequired: true);
    expect(find.byType(ConsentScreen), findsOneWidget);
    expectAuthLook(tester, pillKey: 'consent.accept');
  });

  testWidgets(
    'the consent screen carries the Lookly logo on top (no way back) and the document on the sparkles circle',
    (tester) async {
      useRoomyPhone(tester);
      await pumpSignedIn(tester, consentRequired: true);
      final logo = find.byKey(const Key('consent.logo'));
      final picture = find.byKey(const Key('consent.illustration'));
      expect(logo, findsOneWidget);
      expect(find.byKey(const Key('auth.back')), findsNothing, reason: 'nothing to go back to');
      expect(tester.getCenter(logo).dx, closeTo(tester.getCenter(find.byType(ConsentScreen)).dx, 1), reason: 'centred');
      expect(tester.getSize(picture), const Size(176, 176 * 264 / 384));
      final circle = tester.widget<Image>(find.descendant(of: picture, matching: find.byType(Image)));
      expect((circle.image as AssetImage).assetName, 'assets/illustrations/circle_sparkles.webp');
      expect(circle.excludeFromSemantics, isTrue);
      final icon = find.descendant(of: picture, matching: find.byType(LucideIcon));
      expect(tester.widget<LucideIcon>(icon).glyph, LucideGlyph.fileText);
      expect(tester.getCenter(icon).dx, closeTo(tester.getCenter(picture).dx, 2), reason: 'on the circle');
      expect(tester.getRect(logo).bottom, lessThan(tester.getRect(picture).top));
      expect(
        tester.getRect(picture).bottom,
        lessThan(tester.getRect(find.text('Hujjatlar yangilandi')).top),
        reason: 'the picture above the title',
      );
    },
  );

  testWidgets('an account that never finished onboarding gets it after accepting the changed texts', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true, onboarded: false);
    expect(path(c), AtlasRoutes.consent);
    expect(h.backend.calls(profilePath), 0);

    h.backend.script(profilePath, [JsonReply(200, profileJson())]);
    h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(path(c), AtlasRoutes.onboarding);
  });

  testWidgets('the texts changed again meanwhile: the new ones are loaded and the consent asked again', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true);
    h.backend.script(P.legalConsent, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {
              'path': 'acceptedLegalVersion',
              'message': 'Foydalanish shartlari yangilangan. Ularni qayta ko‘rib chiqing va tasdiqlang.',
            },
          ],
        ),
      ),
    ]);
    final legalLoads = h.backend.calls(P.legal);
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(find.textContaining('Foydalanish shartlari yangilangan'), findsOneWidget);
    expect(path(c), AtlasRoutes.consent);
    expect(h.backend.calls(P.legal), greaterThan(legalLoads));
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(h.backend.calls(P.legalConsent), 1, reason: 'the consent box was cleared');
  });

  testWidgets('the documents open from the consent screen; back returns to it', (tester) async {
    await pumpSignedIn(tester, consentRequired: true);
    await tester.ensureVisible(find.byKey(const Key('consent.accepted')));
    await tester.pump();
    await tester.tapOnText(find.textRange.ofSubstring('Maxfiylik siyosati').last);
    await settle(tester);
    expect(find.byType(LegalDocumentScreen), findsOneWidget);
    await back(tester, button: find.byKey(const Key('legal.back')));
    expect(find.byType(LegalDocumentScreen), findsNothing);
    expect(find.byType(ConsentScreen), findsOneWidget);
  });

  testWidgets('declining: the account deletion screen opens; signing out leads to sign-in', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true);
    await tap(tester, find.byKey(const Key('consent.delete')));
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
    await back(tester, button: find.byKey(const Key('delete.back')));

    h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await tap(tester, find.byKey(const Key('consent.signOut')));
    expect(h.session.state, isA<Unauthenticated>());
    expect(path(c), AtlasRoutes.emailSignIn);
  });

  testWidgets('a CONSENT_REQUIRED answer while using the app opens the consent screen', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: false);
    expect(path(c), AtlasRoutes.home);
    // Home already loaded the wardrobe; the stylist tab asks the server next.
    h.backend.script(P.conversations, [JsonReply(403, errorBody('CONSENT_REQUIRED'))]);
    await tap(tester, find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Stilist')));
    expect(path(c), AtlasRoutes.consent);
  });

  testWidgets('blocked in an open app: the refusal does not say why, so the server is asked, and the page follows', (
    tester,
  ) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: false);
    h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true, ageStatus: 'under_age'))]);
    h.backend.script(P.conversations, [JsonReply(403, errorBody('CONSENT_REQUIRED'))]);
    await tap(tester, find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Stilist')));
    expect(path(c), AtlasRoutes.consent);
    expect(find.text('Lookly 18 yoshga to‘lganlar uchun'), findsOneWidget);
    expect(find.byKey(const Key('consent.accept')), findsNothing);
  });

  testWidgets('a small phone: accepting without a birth date brings the empty field into view', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final (h, _) = await pumpSignedIn(
      tester,
      consentRequired: true,
      ageStatus: 'missing',
      consents: consentsJson(ai: false, abroad: false),
    );
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    await settle(tester);
    final field = tester.getRect(find.byKey(const Key('consent.birthDate')));
    expect(field.top, greaterThanOrEqualTo(0));
    expect(field.bottom, lessThanOrEqualTo(568));
    expect(h.backend.calls(P.legalConsent), 0);
  });

  testWidgets('new texts ended the AI consents too: accepted, the next AI function asks for them again', (
    tester,
  ) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: false, consents: consentsJson());
    // Reads the consents: both in force. Opened and left as the app does it.
    unawaited(c.read(routerProvider).push(AtlasRoutes.wardrobeAdd));
    await settle(tester);
    expect(h.backend.calls(P.consents), 1);
    c.read(routerProvider).pop();
    await settle(tester);
    await tester.pump(const Duration(seconds: 1)); // the page's way out is over
    h.backend.script(P.consents, [JsonReply(200, consentsJson(ai: false, abroad: false))]);
    h.backend.script(P.conversations, [JsonReply(403, errorBody('CONSENT_REQUIRED'))]);
    await tap(tester, find.descendant(of: find.byType(LooklyTabBar), matching: find.text('Stilist')));
    expect(path(c), AtlasRoutes.consent);
    expect(find.byType(Checkbox), findsOneWidget);

    h.backend.script(P.legalConsent, [
      JsonReply(200, {'ok': true}),
    ]);
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(path(c), isNot(AtlasRoutes.consent));
    unawaited(c.read(routerProvider).push(AtlasRoutes.wardrobeAdd));
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await tap(tester, find.byKey(const Key('add.gallery')));
    expect(find.byKey(const Key('aiConsent.sheet')), findsOneWidget);
  });

  testWidgets('refused for a birth date the app did not know was missing: the date is asked for', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true, ageStatus: null);
    expect(find.byKey(const Key('consent.birthDate')), findsNothing);
    h.backend.script(P.me, [JsonReply(200, meJson(consentRequired: true, ageStatus: 'missing'))]);
    h.backend.script(P.legalConsent, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'birthDate', 'message': 'Tug‘ilgan sanangizni kiriting.'},
          ],
        ),
      ),
    ]);
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    expect(path(c), AtlasRoutes.consent);
    expect(find.byKey(const Key('consent.error')), findsOneWidget);
    expect(find.byKey(const Key('consent.birthDate')), findsOneWidget);
  });

  testWidgets(
    'no birth date in the account: it is asked for and sent with the acceptance; no AI consent is asked for here',
    (tester) async {
      final (h, c) = await pumpSignedIn(
        tester,
        consentRequired: true,
        ageStatus: 'missing',
        consents: consentsJson(ai: false, abroad: false),
      );
      expect(path(c), AtlasRoutes.consent);
      expect(find.text('Yana bir qadam'), findsOneWidget);
      expect(find.byType(Checkbox), findsOneWidget);

      await tickConsent(tester);
      await tap(tester, find.byKey(const Key('consent.accept')));
      expect(find.text('Tug‘ilgan sanangizni kiriting.'), findsOneWidget);
      expect(h.backend.calls(P.legalConsent), 0);

      await tap(tester, find.byKey(const Key('consent.birthDate')));
      await turnTo15March1998(tester);
      await tap(tester, find.byKey(const Key('birthDate.done')));
      h.backend.script(P.legalConsent, [
        JsonReply(200, {'ok': true}),
      ]);
      await tap(tester, find.byKey(const Key('consent.accept')));
      expect(jsonDecode(h.backend.to(P.legalConsent).single.bodyText), {
        'acceptedLegalVersion': '2026-10-17-draft',
        'birthDate': '1998-03-15',
        'ageConfirmed': true,
      });
      expect(path(c), AtlasRoutes.home);
    },
  );

  testWidgets('under 18 on the consent step: nothing sent; signing out and deleting still work', (tester) async {
    final (h, _) = await pumpSignedIn(tester, consentRequired: true, ageStatus: 'missing');
    await tap(tester, find.byKey(const Key('consent.birthDate')));
    await turn(tester, 'year', 10); // 2016
    await tap(tester, find.byKey(const Key('birthDate.done')));
    await tickConsent(tester);
    await tap(tester, find.byKey(const Key('consent.accept')));
    await tap(tester, find.byKey(const Key('birthDate.confirm')));
    expect(find.byKey(const Key('consent.underAge')), findsOneWidget);
    expect(h.backend.calls(P.legalConsent), 0);
    await tap(tester, find.byKey(const Key('consent.delete')));
    expect(find.byType(DeleteAccountScreen), findsOneWidget);
  });

  testWidgets('an account of someone under 18: only signing out and deleting it are offered', (tester) async {
    final (h, c) = await pumpSignedIn(tester, consentRequired: true, ageStatus: 'under_age');
    expect(path(c), AtlasRoutes.consent);
    expect(find.text('Lookly 18 yoshga to‘lganlar uchun'), findsOneWidget);
    expect(find.byKey(const Key('consent.accept')), findsNothing);
    expect(find.byKey(const Key('consent.birthDate')), findsNothing, reason: 'the date cannot be replaced here');
    expect(find.byKey(const Key('consent.delete')), findsOneWidget);
    h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await tap(tester, find.byKey(const Key('consent.signOut')));
    expect(path(c), AtlasRoutes.emailSignIn);
  });

  testWidgets('a server from before the rule says nothing of the age: the changed texts alone', (tester) async {
    await pumpSignedIn(tester, consentRequired: true, ageStatus: null);
    expect(find.text('Hujjatlar yangilandi'), findsOneWidget);
    expect(find.byKey(const Key('consent.birthDate')), findsNothing);
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 2.0),
  ]) {
    testWidgets('$w×$h at text $scale: nothing cut, every action reachable and ≥ 48 pt', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      // The longest form: the birth date and the box.
      await pumpSignedIn(
        tester,
        consentRequired: true,
        ageStatus: 'missing',
        consents: consentsJson(ai: false, abroad: false),
      );
      expect(find.byType(ConsentScreen), findsOneWidget);
      expect(tester.takeException(), isNull);
      final screen = find.byType(ConsentScreen);
      for (final e in find.descendant(of: screen, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: p.text.toPlainText(),
        );
      }
      for (final key in [
        'consent.birthDate',
        'consent.accepted',
        'consent.accept',
        'consent.signOut',
        'consent.delete',
      ]) {
        final f = find.byKey(Key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        final rect = tester.getRect(f);
        expect(rect.top, greaterThanOrEqualTo(0), reason: key);
        expect(rect.bottom, lessThanOrEqualTo(h), reason: key);
        expect(rect.height, greaterThanOrEqualTo(48), reason: key);
      }
    });
  }
}
