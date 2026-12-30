import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/birth_date_wheels.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart' show phoneCodeJson, versionJson, versionPath;
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// "Kirish usullari" (docs/plan/AU-one-sign-in.md): the number and the address
/// of the account, linked, changed or confirmed by a code, on the fake
/// backend with the real start check telling the app which codes can be sent.
const _phone = ContactChannel.phone;
const _email = ContactChannel.email;

Finder _key(String k) => find.byKey(Key(k));

/// What differs between the two methods; the tests of what they share run
/// for both.
typedef _Method = ({
  ContactChannel channel,
  String route,
  String codeRoute,
  String askPath,
  String verifyPath,
  String typed,
  String sent,
  String shown,
  String oldOne,
  String oldShown,
  String linkTitle,
  String changeTitle,
  String sentLine,
  String done,
  String off,
  String wrong,
});

const _methods = <_Method>[
  (
    channel: _phone,
    route: AtlasRoutes.profilePhone,
    codeRoute: AtlasRoutes.profilePhoneCode,
    askPath: P.phoneLinkCode,
    verifyPath: P.phoneLinkVerify,
    typed: '+998 90 123-45-67',
    sent: '+998901234567',
    shown: '+998 90 123 45 67',
    oldOne: '+998935550011',
    oldShown: '+998 93 555 00 11',
    linkTitle: 'Telefon raqamni ulash',
    changeTitle: 'Raqamni o‘zgartirish',
    sentLine: '+998 90 123 45 67 raqamiga 6 xonali kod yubordik.',
    done: 'Telefon raqami ulandi.',
    off: 'Telefon raqamni ulash hozir ishlamayapti.',
    wrong: 'PHONE_CODE_INVALID',
  ),
  (
    channel: _email,
    route: AtlasRoutes.profileEmail,
    codeRoute: AtlasRoutes.profileEmailCode,
    askPath: P.emailLinkCode,
    verifyPath: P.emailLinkVerify,
    typed: ' Yangi@Test.local ',
    sent: 'yangi@test.local',
    shown: 'yangi@test.local',
    oldOne: 'eski@test.local',
    oldShown: 'eski@test.local',
    linkTitle: 'Emailni ulash',
    changeTitle: 'Emailni o‘zgartirish',
    sentLine: 'yangi@test.local manziliga 6 xonali kod yubordik.',
    done: 'Email tasdiqlandi.',
    off: 'Emailni ulash hozir ishlamayapti.',
    wrong: 'EMAIL_CODE_INVALID',
  ),
];

final _failed = JsonReply(500, errorBody('INTERNAL'));
FakeReply _known() => JsonReply(200, versionJson());

class _App {
  _App(this.tester) : app = ProfileApp(tester);
  final WidgetTester tester;
  final ProfileApp app;

  /// What the server holds for the account; the link sets it.
  String? phone;
  String? email;
  bool? verified;

  /// The clock of the version check's throttle.
  DateTime now = DateTime.utc(2026, 12, 29, 10);

  /// The server asks for the consent step (the birth date and the texts):
  /// everything of the account's is refused until it is passed.
  bool consentDue = false;

  Future<void> start({
    bool sms = true,
    bool? mail = true,
    String? phone,
    String? email,
    bool? verified,
    List<FakeReply>? versionAnswers,
  }) async {
    this.phone = phone;
    this.email = email;
    this.verified = verified;
    final b = app.h.backend;
    if (versionAnswers != null) {
      b.script(versionPath, versionAnswers);
    } else {
      b.handlers[versionPath] = (_) => JsonReply(200, versionJson(smsOn: sms, emailOn: mail));
    }
    b.handlers[P.profile] = (_) => consentDue
        ? JsonReply(403, errorBody('CONSENT_REQUIRED'))
        : JsonReply(200, profileJson(email: this.email, emailVerified: this.verified, phone: this.phone));
    b.handlers[P.me] = (_) =>
        JsonReply(200, meJson(consentRequired: consentDue, ageStatus: consentDue ? 'missing' : 'ok'));
    b.handlers[P.legalConsent] = (_) {
      consentDue = false;
      return JsonReply(200, {'ok': true});
    };
    Map<String, Object?> body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;
    b.handlers.putIfAbsent(
      P.phoneLinkCode,
      () =>
          (_) => JsonReply(200, phoneCodeJson()),
    );
    b.handlers.putIfAbsent(
      P.emailLinkCode,
      () =>
          (r) => JsonReply(200, emailCodeJson(body(r)['email']! as String)),
    );
    b.handlers.putIfAbsent(
      P.phoneLinkVerify,
      () => (r) {
        this.phone = body(r)['phone'] as String?;
        return JsonReply(200, {'phone': this.phone});
      },
    );
    b.handlers.putIfAbsent(
      P.emailLinkVerify,
      () => (r) {
        // The account's first confirmed address secures it; its own address
        // also takes the number off, another one in its place does not.
        final confirmed = body(r)['email'] as String?;
        if (this.email != null && this.verified == false) {
          if (confirmed == this.email) this.phone = null;
          consentDue = true;
        }
        this.email = confirmed;
        this.verified = true;
        return JsonReply(200, {'email': this.email});
      },
    );
    await app.start(
      realUpdateCheck: true,
      consentRequired: null,
      overrides: [
        birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4)),
        featureSwitchesClockProvider.overrideWithValue(() => now),
      ],
    );
  }

  /// The server has carried out the linking of [m]'s contact.
  void linked(_Method m) {
    switch (m.channel) {
      case _phone:
        phone = m.sent;
      case _email:
        email = m.sent;
        verified = true;
    }
  }

  /// Starts with [m]'s contact [value] (none by default) and the other one
  /// known, and opens "Kirish usullari" from the profile.
  Future<void> openMethods(_Method m, {String? value}) async {
    await start(
      phone: m.channel == _phone ? value : '+998977770000',
      email: m.channel == _email ? value : 'boshqa@test.local',
    );
    await openFromProfile();
  }

  Future<void> openFromProfile() async {
    await tester.scrollUntilVisible(_key('profile.signInMethods'), 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
    await app.open(_key('profile.signInMethods'));
    expect(path, AtlasRoutes.profileSignInMethods);
  }

  /// The app goes to the background and comes back to the front.
  Future<void> comeBack() async {
    for (final s in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await app.settle();
  }

  /// Where the user is: the top page (a pushed page does not change the URI).
  String get path => app.router.routerDelegate.currentConfiguration.last.matchedLocation;

  String value(ContactChannel channel) =>
      tester.widget<Text>(_key('signInMethods.${channel.name}.value')).data!.replaceAll('\u200B', '');

  Future<void> openStep(ContactChannel channel) => app.open(_key('signInMethods.${channel.name}.change'));

  /// Types the number or the address and asks for a code.
  Future<void> askCode(_Method m, [String? typed]) async {
    await tester.enterText(_key(m.channel == _phone ? 'phone.number' : 'email.address'), typed ?? m.typed);
    await app.open(_key('${m.channel.name}.submit'));
  }

  Future<void> sendCode(String code) async {
    // The sixth digit sends it; the same code again is sent by its button.
    final field = tester.widget<TextField>(
      find.descendant(of: _key('code.field'), matching: find.byType(TextField), matchRoot: true),
    );
    if (field.controller!.text == code) return app.open(_key('code.submit'));
    await tester.enterText(_key('code.field'), code);
    await app.settle();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  Finder inCard(ContactChannel channel, String text) =>
      find.descendant(of: _key('signInMethods.${channel.name}'), matching: find.text(text));
}

void main() {
  setUpAll(loadAppFonts);

  group('the page', () {
    testWidgets('opened from the profile: each method with its value or "Ulanmagan", and what can be done', (
      tester,
    ) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local');
      await t.openFromProfile();
      expect(find.text('Kirish usullari'), findsOneWidget);
      expect(t.value(_phone), 'Ulanmagan');
      expect(t.inCard(_phone, 'Ulash'), findsOneWidget);
      expect(t.value(_email), 'a@test.local');
      expect(t.inCard(_email, 'O‘zgartirish'), findsOneWidget);
      expect(find.textContaining('arol'), findsNothing, reason: 'no password any more');
      await t.app.open(_key('signInMethods.back'));
      expect(t.path, AtlasRoutes.profile);
    });

    testWidgets('a phone-only account: the number grouped, the address can be linked', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011');
      await t.openFromProfile();
      expect(t.value(_phone), '+998 93 555 00 11');
      expect(t.inCard(_phone, 'O‘zgartirish'), findsOneWidget);
      expect(t.value(_email), 'Ulanmagan');
      expect(t.inCard(_email, 'Ulash'), findsOneWidget);
    });

    testWidgets('an action only while the server can send that code: SMS off', (tester) async {
      final t = _App(tester);
      await t.start(sms: false, email: 'a@test.local');
      await t.openFromProfile();
      expect(t.value(_phone), 'Ulanmagan');
      expect(_key('signInMethods.phone.change'), findsNothing);
      expect(_key('signInMethods.email.change'), findsOneWidget);
    });

    testWidgets('an older server without e-mail codes: the address without an action', (tester) async {
      final t = _App(tester);
      await t.start(mail: null, email: 'a@test.local');
      await t.openFromProfile();
      expect(t.value(_email), 'a@test.local');
      expect(_key('signInMethods.email.change'), findsNothing);
      expect(_key('signInMethods.phone.change'), findsOneWidget);
    });

    testWidgets('a screen reader hears which method each action is about; targets ≥ 48', (tester) async {
      final semantics = tester.ensureSemantics();
      final t = _App(tester);
      await t.start();
      await t.openFromProfile();
      for (final (channel, label) in [(_phone, 'Telefon raqami'), (_email, 'Email')]) {
        final link = find.descendant(
          of: _key('signInMethods.${channel.name}'),
          matching: find.bySemanticsLabel('Ulash'),
        );
        expect(tester.getSemantics(link).hint, label);
        expect(tester.getSize(_key('signInMethods.${channel.name}.change')).height, greaterThanOrEqualTo(48));
      }
      semantics.dispose();
    });

    testWidgets('the profile cannot be read: said so, and "Qayta urinish" loads it', (tester) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local');
      await t.openFromProfile();
      final works = t.app.h.backend.handlers[P.profile]!;
      t.app.h.backend.handlers[P.profile] = (_) => JsonReply(500, errorBody('INTERNAL'));
      t.app.container.invalidate(profileProvider);
      await t.app.settle();
      expect(_key('signInMethods.error'), findsOneWidget);
      t.app.h.backend.handlers[P.profile] = works;
      await t.app.open(find.text('Qayta urinish'));
      expect(t.value(_email), 'a@test.local');
    });
  });

  group('which codes can be sent is asked again', () {
    testWidgets('the start check failed: asked when the page opens, and the actions are there', (tester) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local', versionAnswers: [_failed, _known()]);
      final before = t.app.h.backend.calls(versionPath);
      await t.openFromProfile();
      expect(t.app.h.backend.calls(versionPath), before + 1);
      expect(t.inCard(_phone, 'Ulash'), findsOneWidget);
      expect(t.inCard(_email, 'O‘zgartirish'), findsOneWidget);
    });

    testWidgets('still no answer: said so with a retry, not cards without actions; the retry brings them', (
      tester,
    ) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local', versionAnswers: [_failed, _failed, _known()]);
      await t.openFromProfile();
      expect(_key('signInMethods.error'), findsOneWidget);
      expect(_key('signInMethods.phone'), findsNothing);
      expect(_key('signInMethods.email'), findsNothing);
      final before = t.app.h.backend.calls(versionPath);
      await t.app.open(find.text('Qayta urinish'));
      expect(t.app.h.backend.calls(versionPath), before + 1, reason: 'the user asked: not held back');
      expect(_key('signInMethods.error'), findsNothing);
      expect(t.value(_email), 'a@test.local');
      expect(t.inCard(_phone, 'Ulash'), findsOneWidget);
    });

    testWidgets('while it is being asked: loading, not cards without actions', (tester) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local', versionAnswers: [_failed, _known()]);
      final gate = t.app.h.backend.gates[versionPath] = Gate();
      await t.openFromProfile();
      expect(_key('signInMethods.loading'), findsOneWidget);
      expect(_key('signInMethods.phone'), findsNothing);
      gate.open();
      await t.app.settle();
      expect(t.inCard(_phone, 'Ulash'), findsOneWidget);
    });

    testWidgets('switched off for a while (one FEATURE_DISABLED): asked again when the app comes back and when the '
        'page is opened again, at most every 30 s', (tester) async {
      final t = _App(tester);
      final b = t.app.h.backend;
      await t.start(email: 'a@test.local');
      b.handlers[P.phoneLinkCode] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
      await t.openFromProfile();
      await t.openStep(_phone);
      final before = b.calls(versionPath);
      await t.askCode(_methods.first);
      expect(t.path, AtlasRoutes.profileSignInMethods);
      expect(_key('signInMethods.phone.change'), findsNothing);
      await t.comeBack();
      expect(b.calls(versionPath), before, reason: 'it was refused a moment ago');

      // The server says it is still off; coming back again and again asks once.
      b.handlers[versionPath] = (_) => JsonReply(200, versionJson(smsOn: false));
      t.now = t.now.add(const Duration(seconds: 31));
      await t.comeBack();
      await t.comeBack();
      await t.comeBack();
      expect(b.calls(versionPath), before + 1);
      expect(_key('signInMethods.phone.change'), findsNothing);
      await tester.pump(const Duration(minutes: 5));
      expect(b.calls(versionPath), before + 1, reason: 'no polling');

      b.handlers[versionPath] = (_) => JsonReply(200, versionJson());
      t.now = t.now.add(const Duration(seconds: 31));
      await t.app.open(_key('signInMethods.back'));
      await t.openFromProfile();
      expect(b.calls(versionPath), before + 2);
      expect(_key('signInMethods.phone.change'), findsOneWidget);
      // Both are on: nothing more to ask.
      t.now = t.now.add(const Duration(minutes: 1));
      await t.comeBack();
      expect(b.calls(versionPath), before + 2);
    });

    testWidgets('both are on: a failed check of something else is not told here', (tester) async {
      final t = _App(tester);
      await t.start(email: 'a@test.local');
      await t.openFromProfile();
      t.app.container.read(featureCheckProvider.notifier).failed(const NoNetworkFailure());
      await t.app.settle();
      expect(_key('refreshFailed'), findsNothing);
      expect(_key('signInMethods.phone.change'), findsOneWidget);
    });

    testWidgets('known, one way off, and the new ask fails: the cards stay, with a retry above them', (tester) async {
      final t = _App(tester);
      await t.start(sms: false, email: 'a@test.local');
      t.now = t.now.add(const Duration(minutes: 1));
      t.app.h.backend.handlers[versionPath] = (_) => _failed;
      await t.openFromProfile();
      expect(t.value(_email), 'a@test.local');
      expect(_key('signInMethods.email.change'), findsOneWidget);
      expect(_key('refreshFailed'), findsOneWidget);
      t.app.h.backend.handlers[versionPath] = (_) => _known();
      await t.app.open(_key('refreshFailed.retry'));
      expect(_key('refreshFailed'), findsNothing);
      expect(_key('signInMethods.phone.change'), findsOneWidget);
    });
  });

  for (final m in _methods) {
    group('the ${m.channel.name}', () {
      for (final (old, what, title) in [(null, 'linked', m.linkTitle), (m.oldOne, 'changed', m.changeTitle)]) {
        testWidgets('$what with the right code: back on the page showing it, with the notice', (tester) async {
          final t = _App(tester);
          await t.openMethods(m, value: old);
          expect(t.value(m.channel), old == null ? 'Ulanmagan' : m.oldShown);
          await t.openStep(m.channel);
          expect(t.path, m.route);
          expect(find.text(title), findsOneWidget);
          // No sign-in extras on the linking screen.
          expect(find.text('yoki'), findsNothing);
          expect(find.textContaining('Foydalanish shartlari', findRichText: true), findsNothing);
          await t.askCode(m);

          final ask = t.app.h.backend.to(m.askPath).single;
          expect(jsonDecode(ask.bodyText), {m.channel.name: m.sent});
          expect(t.app.h.bearers(m.askPath), ['Bearer ${access(1)}']);
          expect(t.path, m.codeRoute);
          expect(
            find.byWidgetPredicate(
              (w) => w is Text && (w.data ?? w.textSpan!.toPlainText()).replaceAll('\u200B', '') == m.sentLine,
            ),
            findsOneWidget,
          );

          await t.sendCode('275093');
          final verify = t.app.h.backend.to(m.verifyPath).single;
          expect(jsonDecode(verify.bodyText), {m.channel.name: m.sent, 'code': '275093'});
          expect(t.app.h.bearers(m.verifyPath), ['Bearer ${access(1)}']);
          expect(t.path, AtlasRoutes.profileSignInMethods);
          expect(find.text(m.done), findsOneWidget);
          expect(t.value(m.channel), m.shown);
          expect(t.inCard(m.channel, 'O‘zgartirish'), findsOneWidget);
          await t.app.open(_key('signInMethods.back'));
          expect(t.path, AtlasRoutes.profile);
        });
      }

      testWidgets('a wrong code: the server\'s message under the boxes, still on the code step', (tester) async {
        final t = _App(tester);
        const message = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
        t.app.h.backend.handlers[m.verifyPath] = (_) => JsonReply(400, errorBody(m.wrong, error: message));
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        await t.sendCode('000000');
        expect(t.path, m.codeRoute);
        expect(tester.widget<Text>(_key('code.rejected')).data, message);
        expect(find.text(m.done), findsNothing);
      });

      testWidgets('the account\'s own one (VALIDATION_ERROR): the server\'s field message, no code step', (
        tester,
      ) async {
        final t = _App(tester);
        const own = 'Bu hisobingizga allaqachon ulangan.';
        t.app.h.backend.handlers[m.askPath] = (_) => JsonReply(
          400,
          errorBody(
            'VALIDATION_ERROR',
            error: 'So‘rov ma’lumotlari noto‘g‘ri.',
            details: [
              {'path': m.channel.name, 'message': own},
            ],
          ),
        );
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        expect(t.path, m.route);
        expect(find.descendant(of: _key('${m.channel.name}.error'), matching: find.text(own)), findsOneWidget);
        expect(find.text('So‘rov ma’lumotlari noto‘g‘ri.'), findsNothing);
      });

      testWidgets('switched off meanwhile (FEATURE_DISABLED): back on the page, told so, the action gone', (
        tester,
      ) async {
        final t = _App(tester);
        t.app.h.backend.handlers[m.askPath] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        expect(t.path, AtlasRoutes.profileSignInMethods);
        expect(find.text(m.off), findsOneWidget);
        expect(_key('signInMethods.${m.channel.name}.change'), findsNothing);
      });

      testWidgets('switched off at the code step: back on the page, told so', (tester) async {
        final t = _App(tester);
        t.app.h.backend.handlers[m.verifyPath] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        await t.sendCode('275093');
        expect(t.path, AtlasRoutes.profileSignInMethods);
        expect(find.text(m.off), findsOneWidget);
        expect(find.text(m.done), findsNothing);
      });

      for (final step in ['first', 'code']) {
        testWidgets('switched off and the version check told the app, on the $step step: back on the page, told so', (
          tester,
        ) async {
          final t = _App(tester);
          await t.openMethods(m);
          await t.openStep(m.channel);
          if (step == 'code') await t.askCode(m);
          t.app.h.backend.handlers[versionPath] = (_) =>
              JsonReply(200, versionJson(smsOn: m.channel != _phone, emailOn: m.channel != _email));
          unawaited(t.app.container.read(appPolicyRepositoryProvider).get());
          await t.app.settle();
          await tester.pump(const Duration(seconds: 1));
          await t.app.settle();
          expect(t.path, AtlasRoutes.profileSignInMethods);
          expect(find.text(m.off), findsOneWidget);
          expect(_key('signInMethods.${m.channel.name}.change'), findsNothing);
        });

        testWidgets('the $step step fits a 320×568 phone at the 2.0 text cap; targets ≥ 48', (tester) async {
          tester.view.physicalSize = const Size(320 * 3, 568 * 3);
          tester.view.devicePixelRatio = 3;
          tester.view.padding = const FakeViewPadding(top: 20 * 3);
          tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final t = _App(tester);
          await t.openMethods(m, value: m.oldOne);
          expect(tester.takeException(), isNull);
          await t.openStep(m.channel);
          if (step == 'code') await t.askCode(m);
          expect(t.path, step == 'code' ? m.codeRoute : m.route);
          expect(tester.takeException(), isNull);
          final keys = step == 'code'
              ? ['auth.back', 'code.field', 'code.changeContact']
              : ['auth.back', m.channel == _phone ? 'phone.number' : 'email.address', '${m.channel.name}.submit'];
          for (final key in keys) {
            await tester.ensureVisible(_key(key));
            await tester.pump();
            final size = tester.getSize(_key(key));
            expect(size.height, greaterThanOrEqualTo(48), reason: key);
            expect(size.width, greaterThanOrEqualTo(48), reason: key);
          }
        });
      }

      testWidgets('back from the code to the first step: what was typed is still there', (tester) async {
        final t = _App(tester);
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        await t.app.open(_key('code.changeContact'));
        expect(t.path, m.route);
        final typed = tester.widget<TextField>(find.byType(TextField)).controller!.text;
        expect(typed.trim().toLowerCase(), m.channel == _phone ? '90 123 45 67' : m.sent);
        await t.app.open(_key('auth.back'));
        expect(t.path, AtlasRoutes.profileSignInMethods);
      });

      testWidgets('linked, but the profile is not read again at once: still told so, and it loads again', (
        tester,
      ) async {
        final t = _App(tester);
        await t.openMethods(m);
        final works = t.app.h.backend.handlers[P.profile]!;
        var failNext = false;
        t.app.h.backend.handlers[P.profile] = (r) {
          if (!failNext) return works(r);
          failNext = false;
          return JsonReply(500, errorBody('INTERNAL_ERROR'));
        };
        await t.openStep(m.channel);
        await t.askCode(m);
        final reads = t.app.h.backend.calls(P.profile);
        failNext = true;
        await t.sendCode('275093');
        expect(t.path, AtlasRoutes.profileSignInMethods);
        expect(find.text(m.done), findsOneWidget);
        expect(t.app.h.backend.calls(P.profile), reads + 2, reason: 'the failed read, then the reload');
        expect(t.value(m.channel), m.shown);
      });

      testWidgets('back does nothing while the code is checked; then linked', (tester) async {
        final t = _App(tester);
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        final gate = t.app.h.backend.gates[m.verifyPath] = Gate();
        await tester.enterText(_key('code.field'), '275093');
        await tester.pump();
        // The back chevron says so too: switched off and dimmed.
        expect(tester.widget<RoundIconButton>(_key('auth.back')).onPressed, isNull);
        expect(
          tester.widget<Opacity>(find.descendant(of: _key('auth.back'), matching: find.byType(Opacity)).first).opacity,
          0.5,
        );
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(milliseconds: 500));
        expect(t.path, m.codeRoute);
        gate.open();
        await t.app.settle();
        await tester.pump(const Duration(seconds: 1));
        await t.app.settle();
        expect(t.path, AtlasRoutes.profileSignInMethods);
        expect(find.text(m.done), findsOneWidget);
      });

      for (final (what, kept) in [('kept', true), ('not kept', false)]) {
        testWidgets('the answer to the right code is lost and the server has $what it: the page shows what it has', (
          tester,
        ) async {
          final t = _App(tester);
          await t.openMethods(m, value: m.oldOne);
          await t.openStep(m.channel);
          await t.askCode(m);
          t.app.h.backend.handlers[m.verifyPath] = (_) {
            if (kept) t.linked(m);
            return TransportFailure(DioExceptionType.receiveTimeout);
          };
          final reads = t.app.h.backend.calls(P.profile);
          await t.sendCode('275093');
          expect(t.app.h.backend.calls(P.profile), reads + 1);
          expect(t.app.h.backend.calls(m.verifyPath), 1);
          if (kept) {
            expect(t.path, AtlasRoutes.profileSignInMethods);
            expect(find.text(m.done), findsOneWidget);
            expect(t.value(m.channel), m.shown);
          } else {
            expect(t.path, m.codeRoute);
            expect(find.text('Server javobi kechikdi. Qayta urinib ko‘ring.'), findsOneWidget);
            expect(find.text(m.done), findsNothing);
          }
        });
      }

      testWidgets('the answer is lost and the profile cannot be read either: said so; the page reads it again', (
        tester,
      ) async {
        final t = _App(tester);
        await t.openMethods(m, value: m.oldOne);
        await t.openStep(m.channel);
        await t.askCode(m);
        final reads = t.app.h.backend.handlers[P.profile]!;
        t.app.h.backend.handlers[m.verifyPath] = (_) {
          t.linked(m);
          return JsonReply(500, errorBody('INTERNAL'));
        };
        t.app.h.backend.handlers[P.profile] = (_) => JsonReply(500, errorBody('INTERNAL'));
        await t.sendCode('275093');
        expect(t.path, m.codeRoute);
        expect(_key('code.error'), findsOneWidget);
        expect(find.text(m.done), findsNothing);
        t.app.h.backend.handlers[P.profile] = reads;
        t.app.router.go(AtlasRoutes.profile);
        await t.app.settle();
        await tester.pump(const Duration(seconds: 1));
        await t.openFromProfile();
        if (_key('signInMethods.error').evaluate().isNotEmpty) await t.app.open(find.text('Qayta urinish'));
        expect(t.value(m.channel), m.shown);
      });

      for (final (what, kept) in [('kept', true), ('not kept', false)]) {
        testWidgets('the answer and the profile are both lost, then the same code is tried again (the server has $what '
            'it): the used code is not taken for a failure', (tester) async {
          final t = _App(tester);
          await t.openMethods(m, value: m.oldOne);
          await t.openStep(m.channel);
          await t.askCode(m);
          final reads = t.app.h.backend.handlers[P.profile]!;
          t.app.h.backend.handlers[m.verifyPath] = (_) {
            if (kept) t.linked(m);
            return TransportFailure(DioExceptionType.receiveTimeout);
          };
          t.app.h.backend.handlers[P.profile] = (_) => TransportFailure(DioExceptionType.receiveTimeout);
          await t.sendCode('275093');
          expect(t.path, m.codeRoute);
          // Online again: the server used the code at the first try.
          t.app.h.backend.handlers[P.profile] = reads;
          t.app.h.backend.handlers[m.verifyPath] = (_) => JsonReply(400, errorBody(m.channel.expiredCode.wire));
          await t.sendCode('275093');
          if (kept) {
            expect(t.path, AtlasRoutes.profileSignInMethods);
            expect(find.text(m.done), findsOneWidget);
            expect(t.value(m.channel), m.shown);
          } else {
            expect(t.path, m.codeRoute);
            expect(find.textContaining('Kod eskirgan'), findsOneWidget);
            expect(find.text(m.done), findsNothing);
          }
        });
      }

      testWidgets('a refusal says what happened: the profile is not read for it', (tester) async {
        final t = _App(tester);
        await t.openMethods(m);
        await t.openStep(m.channel);
        await t.askCode(m);
        t.app.h.backend.handlers[m.verifyPath] = (_) => JsonReply(400, errorBody(m.wrong, error: 'Kod noto‘g‘ri.'));
        final reads = t.app.h.backend.calls(P.profile);
        await t.sendCode('000000');
        expect(t.app.h.backend.calls(P.profile), reads);
      });

      testWidgets('its steps share the sign-in\'s look: the logo and the chevron on one row, its picture, '
          'the title and the main button', (tester) async {
        useRoomyPhone(tester);
        final t = _App(tester);
        await t.openMethods(m);
        await t.openStep(m.channel);
        expectAuthLook(tester, pillKey: '${m.channel.name}.submit', title: 24);
        final logo = _key('${m.channel.name}.logo');
        final picture = _key('${m.channel.name}.illustration');
        expect((tester.getCenter(_key('auth.back')).dy - tester.getCenter(logo).dy).abs(), lessThan(1));
        final icon = tester.widget<LucideIcon>(find.descendant(of: picture, matching: find.byType(LucideIcon)));
        expect(icon.glyph, switch (m.channel) {
          _phone => LucideGlyph.messageCircle,
          _email => LucideGlyph.mail,
        });
        expect(tester.getRect(picture).bottom, lessThan(tester.getRect(find.text(m.linkTitle)).top));
        await t.askCode(m);
        expectAuthLook(tester, pillKey: null);
      });

      test('the screens close while the code is checked (the session moved the user away): the profile still learns of '
          'the link', () async {
        final h = SessionHarness(stored: livePair(1));
        var linked = false;
        h.backend.handlers[P.profile] = (_) => JsonReply(
          200,
          profileJson(
            email: linked && m.channel == _email ? m.sent : null,
            phone: linked && m.channel == _phone ? m.sent : null,
          ),
        );
        h.backend.handlers[m.askPath] = (_) =>
            JsonReply(200, m.channel == _phone ? phoneCodeJson() : emailCodeJson(m.sent));
        h.backend.handlers[m.verifyPath] = (_) {
          linked = true;
          return JsonReply(200, {m.channel.name: m.sent});
        };
        final c = ProviderContainer(overrides: appOverrides(h));
        addTearDown(c.dispose);
        await h.session.restore();
        c.listen(profileProvider, (_, _) {});
        final flow = contactLinkFlowProvider(m.channel);
        final screens = c.listen(flow, (_, _) {});
        await c.read(flow.notifier).request(m.typed);
        final gate = h.backend.gates[m.verifyPath] = Gate();
        final verify = c.read(flow.notifier).verify('275093');
        screens.close();
        await Future<void>.delayed(Duration.zero);
        gate.open();
        await verify;
        String? now() => switch (m.channel) {
          _phone => c.read(profileProvider).profile?.phone,
          _email => c.read(profileProvider).profile?.email,
        };
        for (var i = 0; i < 20 && now() != m.sent; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        expect(now(), m.sent);
      });
    });
  }

  testWidgets('a number of another account (PHONE_IN_USE): told so on the code step, where it can be changed', (
    tester,
  ) async {
    final m = _methods.first;
    final t = _App(tester);
    t.app.h.backend.handlers[m.verifyPath] = (_) =>
        JsonReply(409, errorBody('PHONE_IN_USE', error: 'Bu raqam boshqa hisobga tegishli.'));
    await t.openMethods(m);
    await t.openStep(m.channel);
    await t.askCode(m);
    await t.sendCode('275093');
    expect(t.path, m.codeRoute);
    expect(
      find.descendant(of: _key('code.error'), matching: find.text('Bu telefon raqami boshqa hisobga ulangan.')),
      findsOneWidget,
    );
    expect(find.text(m.done), findsNothing);
    await t.app.open(_key('code.changeContact'));
    expect(t.path, m.route);
  });

  testWidgets('an address of another account (CONFLICT): the server\'s message on the code step, where it can be '
      'changed', (tester) async {
    final m = _methods.last;
    final t = _App(tester);
    const message = 'Bu email boshqa hisobga ulangan.';
    t.app.h.backend.handlers[m.verifyPath] = (_) => JsonReply(409, errorBody('CONFLICT', error: message));
    await t.openMethods(m);
    await t.openStep(m.channel);
    await t.askCode(m);
    await t.sendCode('275093');
    expect(t.path, m.codeRoute);
    expect(find.descendant(of: _key('code.error'), matching: find.text(message)), findsOneWidget);
    expect(find.text(m.done), findsNothing);
    await t.app.open(_key('code.changeContact'));
    expect(t.path, m.route);
  });

  group('an address never confirmed', () {
    const own = 'a@test.local';
    final email = _methods.last;

    testWidgets('said under it, with "Tasdiqlash" beside "O‘zgartirish"', (tester) async {
      final t = _App(tester);
      await t.start(email: own, verified: false);
      await t.openFromProfile();
      expect(t.value(_email), own);
      expect(t.inCard(_email, 'Tasdiqlanmagan'), findsOneWidget);
      expect(t.inCard(_email, 'Tasdiqlash'), findsOneWidget);
      expect(t.inCard(_email, 'O‘zgartirish'), findsOneWidget);
      expect(t.inCard(_phone, 'Tasdiqlanmagan'), findsNothing);
      expect(tester.getSize(_key('signInMethods.email.confirm')).height, greaterThanOrEqualTo(48));
    });

    for (final (verified, what) in [(true, 'confirmed'), (null, 'an older server does not say')]) {
      testWidgets('$what: the address with "O‘zgartirish" only', (tester) async {
        final t = _App(tester);
        await t.start(email: own, verified: verified);
        await t.openFromProfile();
        expect(t.inCard(_email, 'O‘zgartirish'), findsOneWidget);
        expect(find.text('Tasdiqlanmagan'), findsNothing);
        expect(_key('signInMethods.email.confirm'), findsNothing);
      });
    }

    testWidgets('no address (the server says false for it too): only "Ulash"', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', verified: false);
      await t.openFromProfile();
      expect(t.inCard(_email, 'Ulash'), findsOneWidget);
      expect(find.text('Tasdiqlanmagan'), findsNothing);
      expect(_key('signInMethods.email.confirm'), findsNothing);
      await t.openStep(_email);
      expect(_key('email.takesPhone'), findsNothing, reason: 'linking a first address keeps the number');
    });

    testWidgets('the server sends no e-mail codes: said, without an action', (tester) async {
      final t = _App(tester);
      await t.start(mail: false, email: own, verified: false);
      await t.openFromProfile();
      expect(t.inCard(_email, 'Tasdiqlanmagan'), findsOneWidget);
      expect(_key('signInMethods.email.confirm'), findsNothing);
      expect(_key('signInMethods.email.change'), findsNothing);
    });

    const takesPhone =
        'Xavfsizlik uchun email tasdiqlanganda telefon raqami hisobdan olib tashlanadi. '
        'Keyin uni qayta ulashingiz mumkin.';

    testWidgets('"Tasdiqlash": the address filled in, and the number that goes said before a code is asked for; '
        'another address typed keeps the number, so nothing is said', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.confirm'));
      expect(t.path, AtlasRoutes.profileEmail);
      expect(find.text('Emailni tasdiqlash'), findsOneWidget);
      expect(tester.widget<TextFormField>(_key('email.address')).controller!.text, own);
      expect(find.descendant(of: _key('email.takesPhone'), matching: find.text(takesPhone)), findsOneWidget);
      expect(t.app.h.backend.calls(P.emailLinkCode), 0);

      for (final (typed, said) in [('b$own', false), ('', false), (' A@Test.local ', true)]) {
        await tester.enterText(_key('email.address'), typed);
        await tester.pump();
        expect(_key('email.takesPhone'), said ? findsOneWidget : findsNothing, reason: '"$typed"');
      }
    });

    testWidgets('"O‘zgartirish": nothing said for another address, only when its own is typed again', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.change'));
      expect(find.text('Emailni o‘zgartirish'), findsOneWidget);
      expect(tester.widget<TextFormField>(_key('email.address')).controller!.text, isEmpty);
      for (final (typed, said) in [('', false), (email.typed, false), (own, true), (email.typed, false)]) {
        await tester.enterText(_key('email.address'), typed);
        await tester.pump();
        expect(_key('email.takesPhone'), said ? findsOneWidget : findsNothing, reason: '"$typed"');
      }
    });

    testWidgets('nothing to say without a number, nor for a confirmed address', (tester) async {
      final t = _App(tester);
      await t.start(email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.confirm'));
      expect(_key('email.takesPhone'), findsNothing);
      t
        ..phone = '+998935550011'
        ..verified = true;
      t.app.container.invalidate(profileProvider);
      await t.app.settle();
      expect(_key('email.takesPhone'), findsNothing);
    });

    /// After the right code: "Yana bir qadam" passed, Home, and from there
    /// "Kirish usullari" again, all in the same session.
    Future<void> passConsentStep(_App t, {bool told = true}) async {
      expect(t.path, AtlasRoutes.consent);
      expect(find.text('Yana bir qadam'), findsOneWidget);
      if (told) expect(find.text(email.done), findsOneWidget, reason: 'the confirmation itself is told');
      await t.app.tap(find.descendant(of: _key('consent.accepted'), matching: find.byType(Checkbox)));
      await t.app.tap(_key('consent.birthDate'));
      await turnTo15March1998(t.tester);
      await t.app.tap(_key('birthDate.done'));
      await t.app.open(_key('consent.accept'));
      expect(t.path, AtlasRoutes.home);
      expect(t.app.h.session.state, isA<Authenticated>());
      expect(t.app.h.backend.calls(P.refresh), 0);
      t.app.router.go(AtlasRoutes.profile);
      await t.app.settle();
      await t.openFromProfile();
      expect(_key('signInMethods.email.unconfirmed'), findsNothing);
      expect(_key('signInMethods.email.confirm'), findsNothing);
    }

    testWidgets('its own address confirmed: "Yana bir qadam" asks again, the session stays, and the profile then shows '
        'the address without the number', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.confirm'));
      await t.app.open(_key('email.submit'));
      expect(jsonDecode(t.app.h.backend.to(P.emailLinkCode).single.bodyText), {'email': own});
      await t.sendCode('275093');
      expect(jsonDecode(t.app.h.backend.to(email.verifyPath).single.bodyText), {'email': own, 'code': '275093'});

      await passConsentStep(t);
      expect(t.value(_email), own);
      expect(t.value(_phone), 'Ulanmagan');
      expect(t.inCard(_phone, 'Ulash'), findsOneWidget);
    });

    testWidgets('its own address confirmed but the answer lost: "Yana bir qadam" asks again all the same', (
      tester,
    ) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.confirm'));
      await t.app.open(_key('email.submit'));
      final confirm = t.app.h.backend.handlers[email.verifyPath]!;
      t.app.h.backend.handlers[email.verifyPath] = (r) {
        confirm(r);
        return TransportFailure(DioExceptionType.receiveTimeout);
      };
      await t.sendCode('275093');
      await passConsentStep(t, told: false);
      expect(t.value(_email), own);
      expect(t.value(_phone), 'Ulanmagan');
    });

    testWidgets('the answer is lost and the profile does not say the address is confirmed: not told as linked', (
      tester,
    ) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.app.open(_key('signInMethods.email.confirm'));
      await t.app.open(_key('email.submit'));
      t.app.h.backend.handlers[email.verifyPath] = (_) => TransportFailure(DioExceptionType.receiveTimeout);
      t.app.h.backend.handlers[P.profile] = (_) =>
          JsonReply(200, profileJson(email: own, emailVerified: null, phone: '+998935550011'));
      await t.sendCode('275093');
      expect(t.path, email.codeRoute);
      expect(find.text(email.done), findsNothing);
      expect(_key('code.error'), findsOneWidget);
    });

    testWidgets('another address in its place: "Yana bir qadam" too, and the number stays', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: own, verified: false);
      await t.openFromProfile();
      await t.openStep(_email);
      await t.askCode(email);
      await t.sendCode('275093');
      expect(jsonDecode(t.app.h.backend.to(email.verifyPath).single.bodyText), {'email': email.sent, 'code': '275093'});

      await passConsentStep(t);
      expect(t.value(_email), email.shown);
      expect(t.value(_phone), '+998 93 555 00 11');
      expect(t.inCard(_phone, 'O‘zgartirish'), findsOneWidget);
    });
  });
}
