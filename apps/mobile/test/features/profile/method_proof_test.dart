import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart' show phoneCodeJson, supportPath, versionJson, versionPath;
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// The proof before a way to sign in changes, and signing the other devices
/// out (docs/plan/AP-account-protection.md), on the real app with a server
/// that refuses a change until one was proven.
final _refused = JsonReply(403, errorBody('METHOD_PROOF_REQUIRED'));

Finder _key(String k) => find.byKey(Key(k));

class _App {
  _App(this.tester) : app = ProfileApp(tester);
  final WidgetTester tester;
  final ProfileApp app;

  bool proven = false;
  String phone = '+998935550011';
  Map<String, Object?> options = methodProofJson();

  FakeBackend get b => app.h.backend;

  Future<void> start() async {
    Map<String, Object?> body(SentRequest r) => jsonDecode(r.bodyText) as Map<String, Object?>;
    b.handlers
      ..[versionPath] = ((_) => JsonReply(200, versionJson(smsOn: true, emailOn: true)))
      ..[P.profile] = ((_) => JsonReply(200, profileJson(email: 'eski@test.local', emailVerified: true, phone: phone)))
      ..[P.methodProof] = ((_) => JsonReply(200, {...options, 'required': !proven}))
      ..[P.methodProofCode] = ((r) {
        final channel = body(r)['channel']! as String;
        return JsonReply(200, methodProofCodeJson(channel, options[channel]! as String));
      })
      ..[P.methodProofVerify] = ((_) {
        proven = true;
        return JsonReply(200, {'ok': true});
      })
      ..[P.phoneLinkCode] = ((_) => proven ? JsonReply(200, phoneCodeJson()) : _refused)
      ..[P.phoneLinkVerify] = (r) {
        if (!proven) return _refused;
        phone = body(r)['phone']! as String;
        return JsonReply(200, {'phone': phone});
      };
    await app.start(realUpdateCheck: true);
    app.router.push(AtlasRoutes.profileSignInMethods).ignore();
    await app.settle();
  }

  /// Types a new number and asks for its code.
  Future<void> change() async {
    await press('signInMethods.phone.change');
    await tester.enterText(_key('phone.number'), '90 123 45 67');
    await press('phone.submit');
  }

  Future<void> press(String key) async {
    await app.open(_key(key));
    await app.settle();
  }

  Future<void> sendCode(String code) async {
    await tester.enterText(_key('code.field'), code);
    await app.settle();
    await app.settle();
  }

  Future<void> back() async {
    await tester.binding.handlePopRoute();
    await app.settle();
  }

  String get path => app.router.routerDelegate.currentConfiguration.last.matchedLocation;
  int sent(String path) => b.to(path).length;
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('a refused change opens the proof; the user picks where the code goes, and the change goes on', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    await t.change();
    expect(t.path, AtlasRoutes.profileMethodProof);
    expect(find.text('Bu siz ekaningizni tasdiqlang'), findsOneWidget);
    String shown(String key) => tester.widget<Text>(_key(key)).data!.replaceAll('\u200B', '');
    expect(shown('methodProof.phone.contact'), '+998 93 555 00 11');
    expect(shown('methodProof.email.contact'), 'eski@test.local');
    expect(find.textContaining('kirish usullarini o‘zingiz o‘zgartira olmaysiz'), findsOneWidget);
    expect(t.sent(P.methodProofCode), 0, reason: 'an SMS costs: nothing is sent before the user picks');

    await t.press('methodProof.email');
    expect(jsonDecode(t.b.to(P.methodProofCode).single.bodyText), {'channel': 'email'});
    expect(_key('code.changeContact'), findsNothing);
    await t.sendCode('111111');
    expect(jsonDecode(t.b.to(P.methodProofVerify).single.bodyText), {'channel': 'email', 'code': '111111'});

    // The number typed before, asked for once more by itself.
    expect(t.path, AtlasRoutes.profilePhoneCode);
    expect(t.sent(P.phoneLinkCode), 2);
    await t.sendCode('222222');
    expect(t.path, AtlasRoutes.profileSignInMethods);
    expect(t.phone, '+998901234567');
    expect(find.text('Telefon raqami ulandi.'), findsOneWidget);
  });

  testWidgets('left without a proof: back on the change, told why, and it can be tried again', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.change();
    await t.press('methodProof.phone');
    expect(_key('code.field'), findsOneWidget);
    await t.back();
    expect(_key('methodProof.phone'), findsOneWidget, reason: 'back from the code is the choice');
    await t.back();
    expect(t.path, AtlasRoutes.profilePhone);
    expect(find.text('Kirish usullarini o‘zgartirishdan oldin bu siz ekaningizni tasdiqlang.'), findsOneWidget);
    expect(t.sent(P.phoneLinkCode), 1);
    await t.press('phone.submit');
    expect(t.path, AtlasRoutes.profileMethodProof);
  });

  testWidgets('the proof ran out before the new number\'s code: proven again, the same code goes on', (tester) async {
    final t = _App(tester)..proven = true;
    await t.start();
    await t.change();
    expect(t.path, AtlasRoutes.profilePhoneCode);
    t.proven = false;
    await t.sendCode('222222');
    expect(t.path, AtlasRoutes.profileMethodProof);
    await t.press('methodProof.phone');
    await t.sendCode('111111');
    expect(t.path, AtlasRoutes.profileSignInMethods);
    expect(t.b.to(P.phoneLinkVerify).map((r) => (jsonDecode(r.bodyText) as Map)['code']), ['222222', '222222']);
    expect(t.phone, '+998901234567');
  });

  testWidgets('a wrong code says the tries left; an answer that was lost is looked up', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.change();
    await t.press('methodProof.phone');
    final right = t.b.handlers[P.methodProofVerify]!;
    t.b.handlers[P.methodProofVerify] = (_) => JsonReply(400, {
      ...errorBody('PHONE_CODE_INVALID'),
      'error': 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.',
    });
    await t.sendCode('999999');
    expect(find.textContaining('Yana 4 marta'), findsOneWidget);
    t.b.handlers[P.methodProofVerify] = (r) {
      right(r);
      return TransportFailure(DioExceptionType.receiveTimeout);
    };
    await t.sendCode('111111');
    expect(t.path, AtlasRoutes.profilePhoneCode);
  });

  testWidgets('one way only, one that is refused, and one that was switched off', (tester) async {
    final t = _App(tester)..options = methodProofJson(email: null);
    await t.start();
    await t.change();
    expect(_key('methodProof.email'), findsNothing);
    t.b.handlers[P.methodProofCode] = (_) => JsonReply(429, errorBody('RATE_LIMITED'), headers: {'retry-after': '45'});
    await t.press('methodProof.phone');
    expect(_key('methodProof.refused'), findsOneWidget);
    expect(t.path, AtlasRoutes.profileMethodProof);
    t.b.handlers[P.methodProofCode] = (_) => JsonReply(503, errorBody('FEATURE_DISABLED'));
    await t.press('methodProof.phone');
    expect(find.textContaining('Kod yuborish hozircha o‘chirilgan'), findsOneWidget);
    expect(t.app.container.read(featureSwitchesProvider).smsSignIn, isFalse);
  });

  testWidgets('a number and Telegram: who lost the number is sent to Telegram, not to support', (tester) async {
    final t = _App(tester)..options = methodProofJson(email: null, telegram: true);
    await t.start();
    await t.change();
    expect(_key('methodProof.phone'), findsOneWidget);
    expect(find.textContaining('Telegram orqali qayta kiring'), findsOneWidget);
    expect(find.textContaining('o‘zgartira olmaysiz'), findsNothing);
  });

  testWidgets('nowhere to send a code: through Telegram again, or support', (tester) async {
    final t = _App(tester)..options = methodProofJson(phone: null, email: null, telegram: true);
    t.b.handlers[supportPath] = (_) =>
        JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
    await t.start();
    await t.change();
    expect(find.textContaining('Telegram orqali qayta kiring'), findsOneWidget);
    expect(_key('methodProof.support.telegram'), findsNothing, reason: 'writing to support is not the way on here');
    await t.back();
    t.options = methodProofJson(phone: null, email: null);
    await t.press('phone.submit');
    expect(find.textContaining('Hozir tasdiqlash kodini yubora olmaymiz'), findsOneWidget);
    expect(_key('methodProof.support.telegram'), findsOneWidget);
  });

  testWidgets('the state could not be read: tried again', (tester) async {
    final t = _App(tester);
    await t.start();
    final answers = t.b.handlers[P.methodProof]!;
    t.b.handlers[P.methodProof] = (_) => JsonReply(500, errorBody('INTERNAL'));
    await t.change();
    expect(_key('methodProof.error'), findsOneWidget);
    t.b.handlers[P.methodProof] = answers;
    await t.app.open(find.text('Qayta urinish'));
    await t.app.settle();
    expect(_key('methodProof.phone'), findsOneWidget);
  });

  testWidgets('proven meanwhile: the change goes on without a code', (tester) async {
    final t = _App(tester);
    await t.start();
    t.b.handlers[P.methodProof] = (_) {
      t.proven = true;
      return JsonReply(200, methodProofJson(required: false));
    };
    await t.change();
    expect(t.path, AtlasRoutes.profilePhoneCode);
    expect(t.sent(P.methodProofCode), 0);
  });

  testWidgets('no way through while the session goes: the change is given up', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.change();
    expect(t.app.container.read(methodProofGateProvider), isNotNull);
    t.app.router.go(AtlasRoutes.profile);
    await t.app.settle();
    expect(t.app.container.read(methodProofGateProvider), isNull);
  });

  group('signing the other devices out', () {
    testWidgets('asked first; cancelled, nothing is sent; confirmed, said so', (tester) async {
      final t = _App(tester);
      t.b.handlers[P.signOutOthers] = (_) => JsonReply(200, {'ok': true});
      await t.start();
      await t.press('signOutOthers');
      expect(find.text('Boshqa qurilmalardan chiqilsinmi?'), findsOneWidget);
      expect(find.textContaining('Bu qurilmada hech narsa o‘zgarmaydi'), findsOneWidget);
      await t.app.open(find.text('Bekor qilish'));
      expect(t.sent(P.signOutOthers), 0);
      await t.press('signOutOthers');
      await t.press('signOutOthers.confirm');
      expect(t.sent(P.signOutOthers), 1);
      expect(_key('signOutOthers.done'), findsOneWidget);
      expect(t.path, AtlasRoutes.profileSignInMethods);
    });

    testWidgets('failed: said so, and tried again', (tester) async {
      final t = _App(tester);
      t.b.handlers[P.signOutOthers] = (_) => JsonReply(500, errorBody('INTERNAL'));
      await t.start();
      await t.press('signOutOthers');
      await t.press('signOutOthers.confirm');
      expect(_key('signOutOthers.error'), findsOneWidget);
      expect(_key('signOutOthers.done'), findsNothing);
      t.b.handlers[P.signOutOthers] = (_) => JsonReply(200, {'ok': true});
      await t.press('signOutOthers');
      await t.press('signOutOthers.confirm');
      expect(_key('signOutOthers.error'), findsNothing);
      expect(_key('signOutOthers.done'), findsOneWidget);
    });
  });
}
