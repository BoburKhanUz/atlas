import 'package:atlas_mobile/core/phone/phone_code_flow.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/presentation/login_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/phone_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/phone_sign_in_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/register_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import 'phone_sign_in_test.dart' show PhoneSignInApp;

/// The phone sign-in's two screens (the owner's mockups
/// `design/m8-phone-sign-in.jpg`, `design/m8-sms-code-error.jpg`; the phone
/// screen first, docs/plan/R3.md) and the e-mail sign-in
/// with the phone option, with the app's real font.
void main() {
  setUpAll(loadAppFonts);

  Set<LucideGlyph> glyphsIn(WidgetTester tester, Type screen) => {
    for (final i in tester.widgetList<LucideIcon>(
      find.descendant(of: find.byType(screen), matching: find.byType(LucideIcon)),
    ))
      i.glyph,
  };

  testWidgets(
    'Lucide icons only: the handset, the country chevron and the mail button on the phone screen; the e-mail screen\'s; the message tile',
    (tester) async {
      final app = PhoneSignInApp(tester);
      await app.start();
      expect(glyphsIn(tester, PhoneSignInScreen), {
        LucideGlyph.phoneFilled,
        LucideGlyph.chevronDown,
        LucideGlyph.mail,
      }, reason: 'the picture\'s handset, the country chevron, no tile');
      await app.openEmail();
      expect(glyphsIn(tester, LoginScreen), {
        LucideGlyph.chevronLeft,
        LucideGlyph.mail,
        LucideGlyph.lock,
        LucideGlyph.eye,
        LucideGlyph.smartphone,
      });
      await app.openCode();
      expect(glyphsIn(tester, PhoneCodeScreen), {LucideGlyph.chevronLeft, LucideGlyph.messageCircle});
    },
  );

  testWidgets('the SMS code screen shares the sign-in\'s look: a 40 pt title, the 56 pt violet pill', (tester) async {
    useRoomyPhone(tester);
    final app = PhoneSignInApp(tester);
    await app.start();
    await app.openCode();
    expectAuthLook(tester, pillKey: 'code.submit');
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: nothing cut, targets ≥ 48 pt, the end reachable', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      Future<void> check(Type screen, List<String> targets, String last) async {
        expect(tester.takeException(), isNull);
        for (final e in find.descendant(of: find.byType(screen), matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(
            p.size.width,
            greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
            reason: '"${p.text.toPlainText()}" on $screen: no word split',
          );
        }
        for (final key in targets) {
          final f = find.byKey(Key(key));
          await tester.ensureVisible(f);
          await tester.pump();
          final size = tester.getSize(f);
          expect(size.height, greaterThanOrEqualTo(48), reason: key);
          expect(size.width, greaterThanOrEqualTo(48), reason: key);
        }
        final end = find.byKey(Key(last));
        await tester.ensureVisible(end);
        await tester.pump();
        final r = tester.getRect(end);
        expect(r.bottom, lessThanOrEqualTo(h - bottom), reason: '$last above the bottom edge');
        expect(r.top, greaterThanOrEqualTo(top), reason: '$last below the status bar');
      }

      final app = PhoneSignInApp(tester);
      await app.start();
      await check(PhoneSignInScreen, ['phone.number', 'phone.submit', 'phone.toEmail'], 'phone.legal');
      // A whole number fits behind "+998" without scrolling inside the field.
      await tester.enterText(find.byKey(const Key('phone.number')), '90 123 45 67');
      await tester.pump();
      expectNumberWhole(tester);
      final typed = find.descendant(of: find.byKey(const Key('phone.number')), matching: find.byType(EditableText));
      final numberSize = tester.widget<EditableText>(typed).style.fontSize!;
      if (w == 390 && scale == 1.0) {
        expect(numberSize, 20, reason: 'room enough: the mockup\'s size, not shrunk');
      }
      if (w == 320 && scale == 1.6) expect(numberSize, lessThan(20), reason: 'shrunk to stay whole');
      // Only the number shrinks: an error under the field keeps the phone's text size.
      await tester.enterText(find.byKey(const Key('phone.number')), '90 12');
      await app.tap(find.byKey(const Key('phone.submit')));
      final error = tester.renderObject<RenderParagraph>(find.text(PhoneCodeFlow.incompletePhone));
      expect(error.textScaler.scale(10), closeTo(10 * scale, 0.01));
      await tester.enterText(find.byKey(const Key('phone.number')), '90 123 45 67');
      await tester.pump();

      await app.openEmail();
      await check(LoginScreen, ['auth.back', 'login.submit', 'login.phone', 'login.toRegister'], 'login.toRegister');
      if (scale == 1.0) {
        // The phone pill under "Kirish" matches its height (one line each).
        expect(
          tester.getSize(find.byKey(const Key('login.phone'))).height,
          tester.getSize(find.byKey(const Key('login.submit'))).height,
        );
      }

      // Registration with the switch on: "yoki" and the phone option fit too.
      await app.tap(find.byKey(const Key('login.toRegister')));
      await check(RegisterScreen, [
        'auth.back',
        'register.submit',
        'register.phone',
        'register.toLogin',
      ], 'register.toLogin');
      if (scale == 1.0) {
        // "Telefon raqam bilan" matches "Davom etish" (both large pills).
        expect(
          tester.getSize(find.byKey(const Key('register.phone'))).height,
          tester.getSize(find.byKey(const Key('register.submit'))).height,
        );
      }
      await app.tap(find.byKey(const Key('auth.back')));
      expect(find.byType(LoginScreen), findsOneWidget);

      await app.openCode();
      await check(PhoneCodeScreen, [
        'auth.back',
        'code.field',
        'code.resend',
        'code.submit',
        'code.changeNumber',
      ], 'code.changeNumber');

      await app.tap(find.byKey(const Key('code.changeNumber')));
      await check(PhoneSignInScreen, ['phone.number', 'phone.submit', 'phone.toEmail'], 'phone.legal');
    });
  }
}

/// The number field shows the whole typed number: its text is no wider than
/// the room it has (else the start would scroll out of sight).
void expectNumberWhole(WidgetTester tester) {
  final field = find.descendant(of: find.byKey(const Key('phone.number')), matching: find.byType(EditableText));
  final editable = tester.state<EditableTextState>(field).renderEditable;
  expect(
    editable.getMaxIntrinsicWidth(double.infinity),
    lessThanOrEqualTo(editable.size.width + 0.5),
    reason: 'the typed number whole beside +998',
  );
}
