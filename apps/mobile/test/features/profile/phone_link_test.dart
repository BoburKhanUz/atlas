import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/form_scaffold.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// Linking a phone number from the profile (M8 stories 15–17), on the fake
/// backend with the real start check telling the app whether SMS is on.

const _version = '/api/v1/app/version';
const _number = '+998901234567';
const _linked = 'Telefon raqami bog‘landi.';
const _switchedOff = 'Telefon raqamni bog‘lash hozir ishlamayapti.';

Finder _key(String k) => find.byKey(Key(k));

Map<String, Object?> _codeSent() => {'phone': _number, 'expiresInSeconds': 300, 'resendAfterSeconds': 60};

class _App {
  _App(this.tester) : app = ProfileApp(tester);
  final WidgetTester tester;
  final ProfileApp app;

  /// The number the server holds for the account; the link sets it.
  String? phone;

  Future<void> start({bool sms = true, String? phone, String? email = 'a@test.local'}) async {
    this.phone = phone;
    final h = app.h;
    h.backend.handlers[_version] = (_) => JsonReply(200, {
      'minimumVersion': null,
      'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': sms},
    });
    h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(email: email, phone: this.phone));
    h.backend.handlers.putIfAbsent(
      P.phoneLinkCode,
      () =>
          (_) => JsonReply(200, _codeSent()),
    );
    h.backend.handlers.putIfAbsent(
      P.phoneLinkVerify,
      () => (r) {
        this.phone = (jsonDecode(r.bodyText) as Map<String, Object?>)['phone'] as String?;
        return JsonReply(200, {'phone': this.phone});
      },
    );
    await app.start(realUpdateCheck: true);
  }

  /// Where the user is: the top page (a pushed page does not change the URI).
  String get path => app.router.routerDelegate.currentConfiguration.last.matchedLocation;

  Future<void> reveal(String k) async {
    await tester.scrollUntilVisible(_key(k), 200, scrollable: find.byType(Scrollable).first);
    await tester.pump();
  }

  /// From the profile row to the phone step.
  Future<void> openPhoneStep() async {
    await reveal('profile.linkPhone');
    await app.open(_key('profile.linkPhone'));
  }

  /// Types the number and asks for a code.
  Future<void> askCode([String typed = '90 123 45 67']) async {
    await tester.enterText(_key('phone.number'), typed);
    await app.open(_key('phone.submit'));
  }

  Future<void> sendCode(String code) async {
    await tester.enterText(_key('code.field'), code);
    await app.open(_key('code.submit'));
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the phone step on a 320×568 phone at text 1.6: "+998" and a whole number fit, '
      'targets ≥ 48 pt, the field named for a screen reader', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = const FakeViewPadding(top: 20 * 3);
    tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final semantics = tester.ensureSemantics();
    final t = _App(tester);
    await t.start();
    await t.openPhoneStep();
    expect(tester.takeException(), isNull);
    expect(find.descendant(of: _key('phone.countryCode'), matching: find.text('+998')), findsOneWidget);
    await tester.enterText(_key('phone.number'), '90 123 45 67');
    await tester.pump();
    final field = find.descendant(of: _key('phone.number'), matching: find.byType(EditableText));
    final editable = tester.state<EditableTextState>(field).renderEditable;
    expect(editable.getMaxIntrinsicWidth(double.infinity), lessThanOrEqualTo(editable.size.width + 0.5));
    expect(tester.getSemantics(_key('phone.number')).label, contains('Telefon raqami'));
    for (final key in ['auth.back', 'phone.number', 'phone.submit']) {
      await tester.ensureVisible(_key(key));
      await tester.pump();
      final size = tester.getSize(_key(key));
      expect(size.height, greaterThanOrEqualTo(48), reason: key);
      expect(size.width, greaterThanOrEqualTo(48), reason: key);
    }
    semantics.dispose();
  });

  testWidgets('the phone and code steps share the sign-in\'s look: a 40 pt title, the 56 pt violet pill', (
    tester,
  ) async {
    useRoomyPhone(tester);
    final t = _App(tester);
    await t.start();
    await t.openPhoneStep();
    expectAuthLook(tester, pillKey: 'phone.submit');
    await t.askCode();
    expectAuthLook(tester, pillKey: 'code.submit');
  });

  testWidgets(
    'the number step looks like the code step: the chevron and the Lookly logo on one row, the bubble picture',
    (tester) async {
      useRoomyPhone(tester);
      final t = _App(tester);
      await t.start();
      await t.openPhoneStep();
      final back = _key('auth.back');
      final logo = _key('phone.logo');
      final picture = _key('phone.illustration');
      expect(logo, findsOneWidget);
      expect(picture, findsOneWidget);
      expect(find.byType(AuthIconTile), findsNothing, reason: 'no icon tile');
      expect((tester.getCenter(back).dy - tester.getCenter(logo).dy).abs(), lessThan(1), reason: 'one row');
      final image = tester.widget<Image>(picture);
      expect((image.image as AssetImage).assetName, 'assets/illustrations/sms_bubble.webp');
      expect(image.excludeFromSemantics, isTrue);
      expect(
        tester.getRect(picture).bottom,
        lessThan(tester.getRect(find.text('Telefon raqamni bog‘lash')).top),
        reason: 'the picture above the title',
      );
      // The code step shows the same picture at the same size.
      final size = tester.getSize(picture);
      await t.askCode();
      expect(tester.getSize(_key('code.illustration')), size);
    },
  );

  group('the profile row', () {
    testWidgets('hidden while SMS sign-in is off: the profile as before', (tester) async {
      final t = _App(tester);
      await t.start(sms: false);
      await t.reveal('profile.logout');
      expect(_key('profile.linkPhone'), findsNothing);
      expect(_key('profile.linkedPhone'), findsNothing);
      expect(find.text('Telefon raqamni bog‘lash'), findsNothing);
    });

    testWidgets('hidden when the account has a number, which the profile shows grouped', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011');
      await t.reveal('profile.linkedPhone');
      expect(_key('profile.linkPhone'), findsNothing);
      expect(
        find.descendant(of: _key('profile.linkedPhone'), matching: find.text('+998 93 555 00 11')),
        findsOneWidget,
      );
    });

    testWidgets('a phone-only account shows its number on the card, once, and no link row', (tester) async {
      final t = _App(tester);
      await t.start(phone: '+998935550011', email: null);
      expect(find.text('+998 93 555 00 11'), findsOneWidget);
      await t.reveal('profile.logout');
      expect(_key('profile.linkPhone'), findsNothing);
      expect(_key('profile.linkedPhone'), findsNothing);
    });

    testWidgets('shown while on and the account has no number; opens the phone step', (tester) async {
      final t = _App(tester);
      await t.start();
      await t.openPhoneStep();
      expect(t.path, AtlasRoutes.profilePhone);
      expect(find.text('Telefon raqamni bog‘lash'), findsOneWidget);
      expect(find.text('Raqamingizga SMS kod yuboramiz.'), findsOneWidget);
      // No sign-in extras on the linking screen.
      expect(find.text('Email bilan kirish'), findsNothing);
      expect(find.textContaining('Foydalanish shartlari'), findsNothing);

      await t.app.open(_key('auth.back'));
      expect(t.path, AtlasRoutes.profile);
      expect(find.byType(ProfileScreen), findsOneWidget);
    });
  });

  testWidgets('the right code links the number: back on the profile showing it, with the notice', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.openPhoneStep();
    await t.askCode('+998 90 123-45-67');

    final ask = t.app.h.backend.to(P.phoneLinkCode);
    expect(ask, hasLength(1));
    expect(jsonDecode(ask.single.bodyText), {'phone': _number});
    expect(t.app.h.bearers(P.phoneLinkCode), ['Bearer ${access(1)}']);
    expect(t.path, AtlasRoutes.profilePhoneCode);
    expect(find.text('+998 90 123 45 67 raqamiga 6 xonali kod yubordik.'), findsOneWidget);
    expect(find.text('Tasdiqlash'), findsOneWidget);

    await t.sendCode('275093');
    final verify = t.app.h.backend.to(P.phoneLinkVerify);
    expect(verify, hasLength(1));
    expect(jsonDecode(verify.single.bodyText), {'phone': _number, 'code': '275093'});
    expect(t.app.h.bearers(P.phoneLinkVerify), ['Bearer ${access(1)}']);

    expect(t.path, AtlasRoutes.profile);
    expect(find.text(_linked), findsOneWidget);
    await t.reveal('profile.linkedPhone');
    expect(find.descendant(of: _key('profile.linkedPhone'), matching: find.text('+998 90 123 45 67')), findsOneWidget);
    expect(_key('profile.linkPhone'), findsNothing);
  });

  testWidgets('a number of another account (PHONE_IN_USE): told so on the code step, nothing linked', (tester) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.phoneLinkVerify] = (_) =>
        JsonReply(409, errorBody('PHONE_IN_USE', error: 'Bu raqam boshqa hisobga tegishli.'));
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    await t.sendCode('275093');
    expect(t.path, AtlasRoutes.profilePhoneCode);
    expect(
      find.descendant(of: _key('code.error'), matching: find.text('Bu telefon raqami boshqa hisobga bog‘langan.')),
      findsOneWidget,
    );
    expect(find.text(_linked), findsNothing);
  });

  testWidgets('the account\'s own number (VALIDATION_ERROR on phone): the server\'s field message, no code step', (
    tester,
  ) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.phoneLinkCode] = (_) => JsonReply(
      400,
      errorBody(
        'VALIDATION_ERROR',
        error: 'So‘rov ma’lumotlari noto‘g‘ri.',
        details: [
          {'path': 'phone', 'message': 'Bu raqam hisobingizga allaqachon bog‘langan.'},
        ],
      ),
    );
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    expect(t.path, AtlasRoutes.profilePhone);
    expect(
      find.descendant(of: _key('phone.error'), matching: find.text('Bu raqam hisobingizga allaqachon bog‘langan.')),
      findsOneWidget,
    );
    expect(find.text('So‘rov ma’lumotlari noto‘g‘ri.'), findsNothing);
  });

  testWidgets('a wrong code: the server\'s message under the boxes, still on the code step', (tester) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.phoneLinkVerify] = (_) => JsonReply(
      400,
      errorBody('PHONE_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.'),
    );
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    await t.sendCode('000000');
    expect(t.path, AtlasRoutes.profilePhoneCode);
    expect(tester.widget<Text>(_key('code.rejected')).data, 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.');
    expect(find.text(_linked), findsNothing);
  });

  testWidgets('switched off meanwhile (FEATURE_DISABLED): back on the profile, told so, the row gone', (tester) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.phoneLinkCode] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    expect(t.path, AtlasRoutes.profile);
    expect(find.text(_switchedOff), findsOneWidget);
    await t.reveal('profile.logout');
    expect(_key('profile.linkPhone'), findsNothing);
  });

  testWidgets('switched off at the code step: back on the profile, told so', (tester) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.phoneLinkVerify] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    await t.sendCode('275093');
    expect(t.path, AtlasRoutes.profile);
    expect(find.text(_switchedOff), findsOneWidget);
    expect(find.text(_linked), findsNothing);
  });

  testWidgets('"Raqamni o‘zgartirish" goes back to the phone step with the number still typed', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.openPhoneStep();
    await t.askCode('901234567');
    await t.app.open(_key('code.changeNumber'));
    expect(t.path, AtlasRoutes.profilePhone);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '90 123 45 67');
  });

  testWidgets('linked, but the profile is not read again at once: still told so, and it loads again', (tester) async {
    final t = _App(tester);
    await t.start();
    var failNext = false;
    t.app.h.backend.handlers[P.profile] = (_) {
      if (failNext) {
        failNext = false;
        return JsonReply(500, errorBody('INTERNAL_ERROR'));
      }
      return JsonReply(200, profileJson(email: 'a@test.local', phone: t.phone));
    };
    await t.openPhoneStep();
    await t.askCode();
    final reads = t.app.h.backend.calls(P.profile);
    failNext = true;
    await t.sendCode('275093');
    expect(t.path, AtlasRoutes.profile);
    expect(find.text(_linked), findsOneWidget);
    expect(t.app.h.backend.calls(P.profile), reads + 2, reason: 'the failed read, then the reload');
    await t.reveal('profile.linkedPhone');
    expect(find.descendant(of: _key('profile.linkedPhone'), matching: find.text('+998 90 123 45 67')), findsOneWidget);
  });

  test('the screens close while the code is checked (the session moved the user away): the profile still learns of the link', () async {
    final h = SessionHarness(stored: livePair(1));
    String? phone;
    h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(email: 'a@test.local', phone: phone));
    h.backend.handlers[P.phoneLinkCode] = (_) => JsonReply(200, _codeSent());
    h.backend.handlers[P.phoneLinkVerify] = (_) {
      phone = _number;
      return JsonReply(200, {'phone': _number});
    };
    final c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
    await h.session.restore();
    c.listen(profileProvider, (_, _) {});
    final screens = c.listen(phoneLinkFlowProvider, (_, _) {});
    await c.read(phoneLinkFlowProvider.notifier).request('901234567');
    final gate = h.backend.gates[P.phoneLinkVerify] = Gate();
    final verify = c.read(phoneLinkFlowProvider.notifier).verify('275093');
    screens.close();
    await Future<void>.delayed(Duration.zero);
    gate.open();
    await verify;
    for (var i = 0; i < 20 && c.read(profileProvider).profile?.phone != _number; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(c.read(profileProvider).profile?.phone, _number);
  });

  testWidgets('back does nothing while the code is checked; then linked', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.openPhoneStep();
    await t.askCode();
    final gate = t.app.h.backend.gates[P.phoneLinkVerify] = Gate();
    await tester.enterText(_key('code.field'), '275093');
    await tester.tap(_key('code.submit'));
    await tester.pump();
    // The back chevron says so too: switched off and dimmed.
    expect(tester.widget<IconButton>(_key('auth.back')).onPressed, isNull);
    expect(
      tester.widget<Opacity>(find.ancestor(of: _key('auth.back'), matching: find.byType(Opacity)).first).opacity,
      0.5,
    );
    await tester.binding.handlePopRoute();
    await tester.pump(const Duration(milliseconds: 500));
    expect(t.path, AtlasRoutes.profilePhoneCode);
    gate.open();
    await t.app.settle();
    await tester.pump(const Duration(seconds: 1));
    await t.app.settle();
    expect(t.path, AtlasRoutes.profile);
    expect(find.text(_linked), findsOneWidget);
  });

  for (final step in ['phone', 'code']) {
    testWidgets('switched off and the version check told the app, on the $step step: back on the profile, told so', (
      tester,
    ) async {
      final t = _App(tester);
      await t.start();
      await t.openPhoneStep();
      if (step == 'code') await t.askCode();
      t.app.h.backend.handlers[_version] = (_) => JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': false},
      });
      unawaited(t.app.container.read(appPolicyRepositoryProvider).get());
      await t.app.settle();
      await tester.pump(const Duration(seconds: 1));
      await t.app.settle();
      expect(t.path, AtlasRoutes.profile);
      expect(find.text(_switchedOff), findsOneWidget);
      await t.reveal('profile.logout');
      expect(_key('profile.linkPhone'), findsNothing);
    });
  }

  for (final step in ['phone', 'code']) {
    testWidgets('the $step step fits a 320×568 phone at the 1.6 text cap without overflow', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final t = _App(tester);
      await t.start();
      await t.openPhoneStep();
      if (step == 'code') {
        await t.askCode();
        expect(t.path, AtlasRoutes.profilePhoneCode);
      } else {
        expect(t.path, AtlasRoutes.profilePhone);
      }
      expect(tester.takeException(), isNull);
    });
  }
}
