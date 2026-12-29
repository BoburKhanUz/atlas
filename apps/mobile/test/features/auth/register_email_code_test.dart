import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:atlas_mobile/core/widgets/form_scaffold.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/presentation/register_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/register_screen.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../legal/legal_test.dart' show LegalApp;

/// Registration with the owner's e-mail code (B9; the owner's mockup
/// `design/m8-email-code.jpg`): the form asks for a code, the code screen
/// registers with it; with the switch off, registration is as before.
class EmailCodeRegisterApp {
  EmailCodeRegisterApp(this.tester)
    : app = LegalApp(tester, overrides: [emailCodeClockProvider.overrideWithValue(() => codeNow)]);

  final WidgetTester tester;
  final LegalApp app;

  SessionHarness get h => app.h;

  /// The register form, the e-mail code switch [on] (as the server last
  /// said), the address and a valid password typed and the consent ticked.
  Future<void> start({bool on = true}) async {
    codeNow = DateTime.utc(2026, 12, 22, 10);
    h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('new@test.local', resendAfterSeconds: 45))]);
    h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
    await app.start(AtlasRoutes.register);
    app.container.read(featureSwitchesProvider.notifier).apply(AppFeatures(emailVerification: on));
    await app.settle();
    await app.fillRegister();
    await app.tickConsent();
  }

  /// "Davom etish", then the page transition.
  Future<void> submit() async {
    await app.tap(find.byKey(const Key('register.submit')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  /// The form sent, on the code screen.
  Future<void> openCode({bool on = true}) async {
    await start(on: on);
    await submit();
    expect(find.byType(RegisterCodeScreen), findsOneWidget);
  }

  Future<void> typeCode(String code) async {
    await tester.enterText(find.byKey(const Key('emailCode.field')), code);
    await tester.pump();
  }

  Future<void> confirm() async {
    await app.tap(find.byKey(const Key('registerCode.submit')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }
}

/// The e-mail code countdown's clock.
DateTime codeNow = DateTime.utc(2026, 12, 22, 10);

Finder _key(String key) => find.byKey(Key(key));

Finder get _redBoxes => find.descendant(
  of: find.byType(CodeBoxes),
  matching: find.byWidgetPredicate(
    (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
  ),
);

void main() {
  setUpAll(loadAppFonts);

  testWidgets('switch off: "Davom etish" registers at once, no code asked for, no code screen', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.start(on: false);
    await r.submit();
    expect(r.h.backend.calls(P.registerCode), 0);
    expect(r.h.backend.calls(P.register), 1);
    expect(r.app.registerBody(0).containsKey('emailCode'), isFalse);
    expect(r.h.session.state, isA<Authenticated>());
    expect(r.app.location, AtlasRoutes.home);
  });

  testWidgets('switch on: a code is asked for; the code screen shows the address; the right code registers', (
    tester,
  ) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    expect(r.h.backend.calls(P.register), 0, reason: 'nothing registered before the code');
    final line = tester.widget<RichText>(
      find.descendant(of: _key('registerCode.sentTo'), matching: find.byType(RichText)),
    );
    expect(line.text.toPlainText().replaceAll('\u200B', ''), 'Kodni quyidagi manzilga yubordik:\nnew@test.local');
    expect(find.text('Kodni qayta yuborish 0:45'), findsOneWidget);

    await r.typeCode('481920');
    await r.confirm();
    expect(r.app.registerBody(0), containsPair('emailCode', '481920'));
    expect(r.app.registerBody(0), containsPair('email', 'new@test.local'));
    expect(r.app.registerBody(0), containsPair('password', 'long-enough-pw1'));
    expect(r.h.session.state, isA<Authenticated>());
    expect(r.app.location, AtlasRoutes.home);
  });

  testWidgets('empty: "Tasdiqlash" with fewer than six digits says so and sends nothing', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    await r.typeCode('481');
    await r.confirm();
    expect(find.text('Kod 6 ta raqamdan iborat bo‘lishi kerak.'), findsOneWidget);
    expect(r.h.backend.calls(P.register), 0);
  });

  testWidgets('busy: the pill spins, the chevron and "Emailni o‘zgartirish" are off until the answer', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    final gate = r.h.backend.gates[P.register] = Gate();
    await r.typeCode('481920');
    await tester.ensureVisible(_key('registerCode.submit'));
    await tester.pump();
    await tester.tap(_key('registerCode.submit'));
    await tester.pump();
    expect(tester.widget<IconButton>(_key('auth.back')).onPressed, isNull);
    expect(
      tester
          .widget<TextButton>(find.descendant(of: _key('registerCode.changeEmail'), matching: find.byType(TextButton)))
          .onPressed,
      isNull,
    );
    expect(tester.widget<TextField>(_key('emailCode.field')).enabled, isFalse);
    gate.open();
    await r.app.settle();
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(r.h.session.state, isA<Authenticated>());
  });

  testWidgets('a wrong code: the boxes red, the server\'s words with the tries left under them', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    r.h.backend.script(P.register, [
      JsonReply(400, errorBody('EMAIL_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.')),
    ]);
    await r.typeCode('000000');
    await r.confirm();
    expect(
      tester.widget<Text>(_key('emailCode.rejected')).data,
      'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.',
    );
    expect(_redBoxes, findsNWidgets(6));
    expect(_key('registerCode.error'), findsNothing);
    expect(r.h.session.state, isNot(isA<Authenticated>()));
    await r.typeCode('00000');
    expect(_redBoxes, findsNothing);
  });

  testWidgets('an expired code: the boxes emptied, "ask for a new one" above them', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    r.h.backend.script(P.register, [JsonReply(400, errorBody('EMAIL_CODE_EXPIRED'))]);
    await r.typeCode('481920');
    await r.confirm();
    expect(tester.widget<TextField>(_key('emailCode.field')).controller!.text, isEmpty);
    expect(
      find.descendant(
        of: _key('registerCode.error'),
        matching: find.text('Kod eskirgan yoki ishlatilgan. Yangi kod so‘rang.'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('too many wrong codes: how long to wait; no network: said, and "Tasdiqlash" tries again', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    r.h.backend.script(P.register, [
      JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '120'}),
      TransportFailure(DioExceptionType.connectionError),
      JsonReply(201, pairJson(1)),
    ]);
    await r.typeCode('481920');
    await r.confirm();
    expect(find.text('Juda ko‘p urinish. 2 daqiqadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
    await r.confirm();
    expect(_key('registerCode.error'), findsOneWidget);
    expect(find.byType(RegisterCodeScreen), findsOneWidget);
    await r.confirm();
    expect(r.h.session.state, isA<Authenticated>());
  });

  testWidgets('resend: the countdown, then a new code; the boxes empty', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    r.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('new@test.local'))]);
    await r.typeCode('48');
    codeNow = codeNow.add(const Duration(seconds: 45));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Kodni qayta yuborish'), findsOneWidget);
    await r.app.tap(_key('emailCode.resend'));
    expect(r.h.backend.calls(P.registerCode), 2);
    expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
    expect(tester.widget<TextField>(_key('emailCode.field')).controller!.text, isEmpty);
  });

  testWidgets('"Emailni o‘zgartirish": back to the form with everything kept; a new address gets its own code', (
    tester,
  ) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    await r.app.tap(_key('registerCode.changeEmail'));
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.byType(RegisterCodeScreen), findsNothing);
    String typed(String key) =>
        tester.widget<TextField>(find.descendant(of: _key(key), matching: find.byType(TextField))).controller!.text;
    expect(typed('register.email'), 'new@test.local');
    expect(typed('register.password'), 'long-enough-pw1');
    expect(
      tester.widget<Checkbox>(find.descendant(of: _key('register.consent'), matching: find.byType(Checkbox))).value,
      isTrue,
      reason: 'the consent kept',
    );
    // The same address while its code still counts down: the code screen again, no new code.
    await r.submit();
    expect(find.byType(RegisterCodeScreen), findsOneWidget);
    expect(r.h.backend.calls(P.registerCode), 1);
    await r.app.tap(find.descendant(of: find.byType(RegisterCodeScreen), matching: _key('auth.back')));
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(find.byType(RegisterCodeScreen), findsNothing);
    r.h.backend.script(P.registerCode, [JsonReply(200, emailCodeJson('other@test.local'))]);
    await tester.enterText(_key('register.email'), 'other@test.local');
    await r.app.settle(); // the page follows the focused field first
    await r.submit();
    expect(r.h.backend.calls(P.registerCode), 2);
    final line = tester.widget<RichText>(
      find.descendant(of: _key('registerCode.sentTo'), matching: find.byType(RichText)),
    );
    expect(line.text.toPlainText().replaceAll('\u200B', ''), endsWith('other@test.local'));
  });

  testWidgets('resend finds the code switched off and the registration is refused: back to the form, which says why', (
    tester,
  ) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    r.h.backend.script(P.registerCode, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
    r.h.backend.script(P.register, [JsonReply(409, errorBody('CONFLICT'))]);
    codeNow = codeNow.add(const Duration(seconds: 45));
    await tester.pump(const Duration(seconds: 1));
    await r.app.tap(_key('emailCode.resend'));
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(find.byType(RegisterCodeScreen), findsNothing, reason: 'never stuck on a busy code screen');
    expect(find.byType(RegisterScreen), findsOneWidget);
    expect(find.text('Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.'), findsOneWidget);
    final back = find.descendant(of: find.byType(RegisterScreen), matching: _key('auth.back'));
    expect(tester.widget<IconButton>(back).onPressed, isNotNull);
    // With the code off now, "Davom etish" registers at once.
    r.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
    await r.submit();
    expect(r.h.session.state, isA<Authenticated>());
  });

  testWidgets('two quick taps on "Davom etish" with a counting-down code open the code screen once', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    await r.app.tap(_key('registerCode.changeEmail'));
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    await tester.ensureVisible(_key('register.submit'));
    await tester.pump();
    await tester.tap(_key('register.submit'));
    await tester.tap(_key('register.submit'), warnIfMissed: false);
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(find.byType(RegisterCodeScreen), findsOneWidget);
    await r.app.tap(find.descendant(of: find.byType(RegisterCodeScreen), matching: _key('auth.back')));
    await tester.pump(const Duration(seconds: 1));
    await r.app.settle();
    expect(find.byType(RegisterCodeScreen), findsNothing, reason: 'one code screen was on top, not two');
    expect(r.h.backend.calls(P.registerCode), 1);
  });

  testWidgets('an address with an account: the form\'s "email taken" message; codes asked too often: the wait', (
    tester,
  ) async {
    final r = EmailCodeRegisterApp(tester);
    await r.start();
    r.h.backend.script(P.registerCode, [
      JsonReply(409, errorBody('CONFLICT')),
      JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '45'}),
    ]);
    await r.submit();
    expect(find.byType(RegisterCodeScreen), findsNothing);
    expect(find.text('Bu email allaqachon ro‘yxatdan o‘tgan. Kirish sahifasidan foydalaning.'), findsOneWidget);
    await r.submit();
    expect(find.text('Juda ko‘p urinish. 45 soniyadan so‘ng qayta urinib ko‘ring.'), findsOneWidget);
    expect(r.h.backend.calls(P.register), 0);
  });

  testWidgets('no network at the code request: said on the form, "Davom etish" tries again', (tester) async {
    final r = EmailCodeRegisterApp(tester);
    await r.start();
    r.h.backend.script(P.registerCode, [
      TransportFailure(DioExceptionType.connectionError),
      JsonReply(200, emailCodeJson('new@test.local')),
    ]);
    await r.submit();
    expect(find.byType(RegisterCodeScreen), findsNothing);
    expect(find.descendant(of: find.byType(RegisterScreen), matching: find.byType(AuthNotice)), findsOneWidget);
    await r.submit();
    expect(find.byType(RegisterCodeScreen), findsOneWidget);
  });

  testWidgets('the code screen to its mockup: the chevron and the logo, the envelope, the title, the address in bold', (
    tester,
  ) async {
    useRoomyPhone(tester);
    final r = EmailCodeRegisterApp(tester);
    await r.openCode();
    final screen = find.byType(RegisterCodeScreen);
    final back = find.descendant(of: screen, matching: _key('auth.back'));
    final logo = find.descendant(of: screen, matching: _key('registerCode.logo'));
    expect((tester.getCenter(back).dy - tester.getCenter(logo).dy).abs(), lessThan(1), reason: 'one row');
    final picture = find.descendant(of: screen, matching: _key('registerCode.illustration'));
    final image = tester.widget<Image>(picture);
    expect((image.image as AssetImage).assetName, 'assets/illustrations/reset_envelope.webp');
    expect(image.excludeFromSemantics, isTrue);
    expect(tester.getRect(picture).bottom, lessThan(tester.getRect(find.text('Emailingizni tasdiqlang')).top));
    final line = tester.widget<RichText>(
      find.descendant(of: _key('registerCode.sentTo'), matching: find.byType(RichText)),
    );
    final spans = <TextSpan>[];
    line.text.visitChildren((s) {
      if (s is TextSpan && s.text != null) spans.add(s);
      return true;
    });
    expect(spans.last.style?.fontWeight, FontWeight.w700, reason: 'the address in bold');
    expect(
      {
        for (final i in tester.widgetList<LucideIcon>(find.descendant(of: screen, matching: find.byType(LucideIcon))))
          i.glyph,
      },
      {LucideGlyph.chevronLeft},
      reason: 'the envelope is a picture',
    );
    final order = ['emailCode.field', 'emailCode.resend', 'registerCode.submit', 'registerCode.changeEmail'];
    for (var i = 1; i < order.length; i++) {
      expect(tester.getRect(_key(order[i - 1])).bottom, lessThanOrEqualTo(tester.getRect(_key(order[i])).top));
    }
    expectAuthLook(tester, pillKey: 'registerCode.submit');
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the code screen whole, targets ≥ 48 pt, the end reachable', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final r = EmailCodeRegisterApp(tester);
      await r.openCode();
      expect(tester.takeException(), isNull);
      final screen = find.byType(RegisterCodeScreen);
      for (final e in find.descendant(of: screen, matching: find.byType(RichText)).evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        if (!p.attached || p.size.isEmpty) continue;
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"${p.text.toPlainText()}": no word split',
        );
      }
      for (final key in [
        'auth.back',
        'emailCode.field',
        'emailCode.resend',
        'registerCode.submit',
        'registerCode.changeEmail',
      ]) {
        final f = find.descendant(of: screen, matching: _key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: key);
        expect(tester.getSize(f).width, greaterThanOrEqualTo(48), reason: key);
        final rect = tester.getRect(f);
        expect(rect.bottom, lessThanOrEqualTo(568), reason: '$key above the bottom edge');
        expect(rect.top, greaterThanOrEqualTo(20), reason: '$key below the status bar');
      }
      // A wrong code's words under the boxes fit too.
      r.h.backend.script(P.register, [
        JsonReply(
          400,
          errorBody('EMAIL_CODE_INVALID', error: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.'),
        ),
      ]);
      await r.typeCode('000000');
      await r.confirm();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(_key('emailCode.rejected'));
      await tester.pump();
      expect(tester.getRect(_key('emailCode.rejected')).right, lessThanOrEqualTo(320));
    });
  }
}
