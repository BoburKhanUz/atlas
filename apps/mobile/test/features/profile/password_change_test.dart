import 'dart:convert';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/auth/presentation/forgot_password_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/password_reset_code_screen.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:atlas_mobile/features/profile/presentation/password_change_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// Changing the password from the profile (B9; the owner's mockup
/// `design/m8-password-change.jpg`), and its "Parolni unutdingizmi?" — the
/// reset by code with the account's own address.

Finder _key(String k) => find.byKey(Key(k));

const _current = 'old-password-1';
const _new = 'new-password-9';

class _App {
  _App(this.tester) : app = ProfileApp(tester);
  final WidgetTester tester;
  final ProfileApp app;
  DateTime now = DateTime.utc(2026, 12, 22, 10);

  SessionHarness get h => app.h;

  /// [sms]: the owner's SMS sign-in on (the phone screen is the first
  /// sign-in screen), read from the start check.
  Future<void> start({String? email = 'a@test.local', String? phone, bool sms = false}) async {
    h.backend.handlers[P.profile] = (_) => JsonReply(200, profileJson(email: email, phone: phone));
    if (sms) {
      h.backend.handlers['/api/v1/app/version'] = (_) => JsonReply(200, {
        'minimumVersion': null,
        'features': {'stylist': true, 'colorProfile': true, 'smsSignIn': true},
      });
    }
    await app.start(overrides: [emailCodeClockProvider.overrideWithValue(() => now)], realUpdateCheck: sms);
  }

  /// The profile's "Parolni o‘zgartirish" row, then the screen.
  Future<void> open() async {
    await app.reveal(_key('profile.password'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(PasswordChangeScreen), findsOneWidget);
  }

  Future<void> fill({String current = _current, String password = _new, String? repeat}) async {
    await tester.enterText(_key('passwordChange.current'), current);
    await tester.enterText(_key('passwordChange.new'), password);
    await tester.enterText(_key('passwordChange.repeat'), repeat ?? password);
    await tester.pump();
  }

  Future<void> save() async {
    await app.tap(_key('passwordChange.submit'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }

  String? errorUnder(String key) {
    final texts = tester
        .widgetList<Text>(find.descendant(of: _key(key), matching: find.byType(Text)))
        .map((t) => t.data)
        .whereType<String>();
    return texts.where((t) => t != 'Hozirgi parol' && t != 'Yangi parol').lastOrNull;
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the row is there for an account with an e-mail, not for a phone-only one', (tester) async {
    final withEmail = _App(tester);
    await withEmail.start(email: 'a@test.local', phone: '+998901234567');
    await tester.scrollUntilVisible(
      _key('profile.password'),
      200,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
    );
    expect(_key('profile.password'), findsOneWidget);
    expect(find.descendant(of: _key('profile.password'), matching: find.text('Parolni o‘zgartirish')), findsOneWidget);
    expect(tester.getSize(_key('profile.password')).height, greaterThanOrEqualTo(48));
  });

  testWidgets('a phone-only account has no password to change: no row', (tester) async {
    final t = _App(tester);
    await t.start(email: null, phone: '+998901234567');
    await tester.scrollUntilVisible(
      _key('profile.logout'),
      200,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last,
    );
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(_key('profile.password'), findsNothing);
    expect(find.text('Parolni o‘zgartirish'), findsNothing);
  });

  testWidgets('the right present password: "Parol o‘zgartirildi", back to the profile, still signed in', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(200, {'ok': true}),
    ]);
    await t.open();
    await t.fill();
    await t.save();
    final sent = t.h.backend.to(P.profilePassword).single;
    expect(sent.method, 'POST');
    expect(jsonDecode(sent.bodyText), {'currentPassword': _current, 'newPassword': _new});
    expect(sent.header('Authorization'), startsWith('Bearer '));
    expect(find.byType(PasswordChangeScreen), findsNothing);
    expect(find.byType(ProfileScreen), findsOneWidget);
    expect(
      find.descendant(of: _key('passwordChange.done'), matching: find.text('Parol o‘zgartirildi')),
      findsOneWidget,
    );
    expect(t.h.session.state, isA<Authenticated>());
    expect(t.h.kv.stored, isNotNull, reason: 'this phone keeps its session');
  });

  testWidgets('checked before sending: the present password, the two rules, the repeat', (tester) async {
    final t = _App(tester);
    await t.start();
    await t.open();
    await t.save();
    expect(find.text('Hozirgi parolni kiriting'), findsOneWidget);
    await t.fill(password: 'short', repeat: 'short');
    await t.save();
    expect(find.text('Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.'), findsOneWidget);
    await t.fill(repeat: 'new-password-8');
    await t.save();
    expect(find.text('Parollar bir xil emas.'), findsOneWidget);
    expect(t.h.backend.calls(P.profilePassword), 0);
  });

  testWidgets('a wrong present password: the server\'s words under that field until it is typed again', (tester) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'currentPassword', 'message': 'Hozirgi parol noto‘g‘ri.'},
          ],
        ),
      ),
    ]);
    await t.open();
    await t.fill(current: 'wrong-password-1');
    await t.save();
    expect(find.byType(PasswordChangeScreen), findsOneWidget);
    expect(
      find.descendant(of: _key('passwordChange.current'), matching: find.text('Hozirgi parol noto‘g‘ri.')),
      findsOneWidget,
    );
    expect(_key('passwordChange.error'), findsNothing, reason: 'under the field, not above the form');
    expect(t.h.session.state, isA<Authenticated>());
    await tester.enterText(_key('passwordChange.current'), _current);
    await tester.pump();
    expect(find.text('Hozirgi parol noto‘g‘ri.'), findsNothing);
  });

  testWidgets('a new password the server refuses: under the new password', (tester) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'newPassword', 'message': 'Yangi parol hozirgisidan farq qilsin.'},
          ],
        ),
      ),
    ]);
    await t.open();
    await t.fill();
    await t.save();
    expect(
      find.descendant(of: _key('passwordChange.new'), matching: find.text('Yangi parol hozirgisidan farq qilsin.')),
      findsOneWidget,
    );
  });

  testWidgets('too many tries: how long to wait; no network: said above the form, "Saqlash" tries again', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '300'}),
      TransportFailure(DioExceptionType.connectionError),
      JsonReply(200, {'ok': true}),
    ]);
    await t.open();
    await t.fill();
    await t.save();
    expect(
      find.descendant(
        of: _key('passwordChange.error'),
        matching: find.text('Juda ko‘p urinish. 5 daqiqadan so‘ng qayta urinib ko‘ring.'),
      ),
      findsOneWidget,
    );
    await t.save();
    expect(_key('passwordChange.error'), findsOneWidget);
    expect(find.byType(PasswordChangeScreen), findsOneWidget);
    await t.save();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('busy: the pill spins, the chevron, the fields and the link are off; no way back mid-change', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(200, {'ok': true}),
    ]);
    final gate = t.h.backend.gates[P.profilePassword] = Gate();
    await t.open();
    await t.fill();
    await tester.ensureVisible(_key('passwordChange.submit'));
    await tester.pump();
    await tester.tap(_key('passwordChange.submit'));
    await tester.pump();
    expect(tester.widget<IconButton>(_key('auth.back')).onPressed, isNull);
    expect(
      tester
          .widget<TextField>(find.descendant(of: _key('passwordChange.current'), matching: find.byType(TextField)))
          .enabled,
      isFalse,
    );
    expect(
      tester
          .widget<TextButton>(find.descendant(of: _key('passwordChange.forgot'), matching: find.byType(TextButton)))
          .onPressed,
      isNull,
    );
    gate.open();
    await t.app.settle();
    await tester.pump(const Duration(seconds: 1));
    await t.app.settle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('"Parolni unutdingizmi?": a code to the account\'s own address; the reset signs this phone out too', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('a@test.local'))]);
    t.h.backend.script(P.passwordResetCode, [
      JsonReply(200, {'ok': true}),
    ]);
    await t.open();
    await t.app.open(_key('passwordChange.forgot'));
    expect(find.byType(ForgotPasswordScreen), findsOneWidget);
    final field = tester.widget<TextField>(find.descendant(of: _key('forgot.email'), matching: find.byType(TextField)));
    expect(field.controller!.text, 'a@test.local', reason: 'the account\'s own address');
    expect(field.readOnly, isTrue, reason: 'another account\'s password is not reset from here');
    expect(_key('forgot.toLogin'), findsNothing);

    await t.app.open(_key('forgot.submit'));
    expect(jsonDecode(t.h.backend.to(P.passwordCode).single.bodyText), {'email': 'a@test.local'});
    expect(find.byType(PasswordResetCodeScreen), findsOneWidget);
    await tester.enterText(_key('emailCode.field'), '619204');
    await tester.enterText(_key('resetCode.password'), _new);
    await tester.enterText(_key('resetCode.repeat'), _new);
    await t.app.open(_key('resetCode.submit'));
    expect(t.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
    expect(t.h.kv.stored, isNull);
    // Signed out: the e-mail sign-in, which says the password changed.
    expect(find.byType(PasswordResetCodeScreen), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Parol yangilandi. Yangi parol bilan kiring.'), findsOneWidget);
    expect(t.app.router.routerDelegate.currentConfiguration.uri.path, AtlasRoutes.login);
  });

  testWidgets('with the phone sign-in first, the reset from the profile still lands on the e-mail sign-in', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start(sms: true);
    t.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('a@test.local'))]);
    t.h.backend.script(P.passwordResetCode, [
      JsonReply(200, {'ok': true}),
    ]);
    await t.open();
    await t.app.open(_key('passwordChange.forgot'));
    await t.app.open(_key('forgot.submit'));
    await tester.enterText(_key('emailCode.field'), '619204');
    await tester.enterText(_key('resetCode.password'), _new);
    await tester.enterText(_key('resetCode.repeat'), _new);
    await t.app.open(_key('resetCode.submit'));
    expect(t.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
    expect(t.app.router.routerDelegate.currentConfiguration.uri.path, AtlasRoutes.login);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.text('Parol yangilandi. Yangi parol bilan kiring.'), findsOneWidget);
  });

  testWidgets('the address is the profile\'s (the row\'s), and its reset ends this session', (tester) async {
    final t = _App(tester);
    // The profile has an address the stored session does not (changed on the website).
    await t.start(email: 'renamed@test.local');
    t.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('renamed@test.local'))]);
    t.h.backend.script(P.passwordResetCode, [
      JsonReply(200, {'ok': true}),
    ]);
    await t.open();
    await t.app.open(_key('passwordChange.forgot'));
    final field = tester.widget<TextField>(find.descendant(of: _key('forgot.email'), matching: find.byType(TextField)));
    expect(field.controller!.text, 'renamed@test.local');
    await t.app.open(_key('forgot.submit'));
    expect(jsonDecode(t.h.backend.to(P.passwordCode).single.bodyText), {'email': 'renamed@test.local'});
    await tester.enterText(_key('emailCode.field'), '619204');
    await tester.enterText(_key('resetCode.password'), _new);
    await tester.enterText(_key('resetCode.repeat'), _new);
    await t.app.open(_key('resetCode.submit'));
    expect(t.h.session.state, const Unauthenticated(SignedOutReason.passwordReset));
    expect(find.byType(LoginScreen), findsOneWidget);
  });

  testWidgets('an account without a password (made by phone): the server\'s words under the present password', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start();
    t.h.backend.script(P.profilePassword, [
      JsonReply(
        400,
        errorBody(
          'VALIDATION_ERROR',
          details: [
            {'path': 'currentPassword', 'message': 'Bu hisobda parol o‘rnatilmagan.'},
          ],
        ),
      ),
    ]);
    await t.open();
    await t.fill();
    await t.save();
    expect(
      find.descendant(of: _key('passwordChange.current'), matching: find.text('Bu hisobda parol o‘rnatilmagan.')),
      findsOneWidget,
    );
    expect(t.h.session.state, isA<Authenticated>());
  });

  testWidgets('the screen to its mockup: the chevron and the title on one row, the fields on the page, the pill', (
    tester,
  ) async {
    useRoomyPhone(tester);
    final t = _App(tester);
    await t.start();
    await t.open();
    final back = _key('auth.back');
    final title = _key('passwordChange.title');
    expect((tester.getCenter(back).dy - tester.getCenter(title).dy).abs(), lessThan(1), reason: 'one row');
    expect(tester.getCenter(title).dx, closeTo(tester.getSize(find.byType(PasswordChangeScreen)).width / 2, 1));
    final order = [
      'passwordChange.current',
      'passwordChange.new',
      'passwordChange.repeat',
      'passwordChange.forgot',
      'passwordChange.submit',
    ];
    for (var i = 1; i < order.length; i++) {
      expect(tester.getRect(_key(order[i - 1])).bottom, lessThanOrEqualTo(tester.getRect(_key(order[i])).top));
    }
    final d = tester
        .widget<TextField>(find.descendant(of: _key('passwordChange.current'), matching: find.byType(TextField)))
        .decoration!;
    // On the page under their names, as on registration: the theme's white field.
    expect(d.fillColor, AtlasColors.surface);
    expect(d.labelText, isNull);
    expect(tester.getSize(_key('passwordChange.submit')).height, greaterThanOrEqualTo(56));
    expect(find.text('Kamida 8 ta belgi'), findsOneWidget, reason: 'the two rules under the new password');
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the three screens whole, targets ≥ 48 pt, the end reachable', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      Future<void> check(Type screen, List<String> targets) async {
        expect(tester.takeException(), isNull);
        for (final e in find.descendant(of: find.byType(screen), matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          if (!p.attached || p.size.isEmpty) continue;
          expect(
            p.size.width,
            greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
            reason: '"${p.text.toPlainText()}" on $screen: no word split',
          );
        }
        for (final key in targets) {
          final f = find.descendant(of: find.byType(screen), matching: _key(key));
          await tester.ensureVisible(f);
          await tester.pump();
          final size = tester.getSize(f);
          expect(size.height, greaterThanOrEqualTo(48), reason: key);
          expect(size.width, greaterThanOrEqualTo(48), reason: key);
          final r = tester.getRect(f);
          expect(r.bottom, lessThanOrEqualTo(568), reason: '$key above the bottom edge');
          expect(r.top, greaterThanOrEqualTo(20), reason: '$key below the status bar');
        }
      }

      final t = _App(tester);
      await t.start();
      t.h.backend.script(P.passwordCode, [JsonReply(200, emailCodeJson('a@test.local'))]);
      await t.open();
      await check(PasswordChangeScreen, [
        'auth.back',
        'passwordChange.current',
        'passwordChange.new',
        'passwordChange.repeat',
        'passwordChange.forgot',
        'passwordChange.submit',
      ]);
      await t.app.open(_key('passwordChange.forgot'));
      await check(ForgotPasswordScreen, ['auth.back', 'forgot.submit']);
      await t.app.open(_key('forgot.submit'));
      await check(PasswordResetCodeScreen, [
        'auth.back',
        'emailCode.field',
        'emailCode.resend',
        'resetCode.password',
        'resetCode.repeat',
        'resetCode.submit',
      ]);
      // The address on the code screen wraps at its parts, never mid-word
      // past the edge (checked above with the rest of its text).
      expect(find.byType(LoginScreen), findsNothing);
    });
  }
}
