import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_closed_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/auth_look.dart';
import '../../support/fake_http.dart';
import '../../support/sign_in_app.dart';

const _phone = ContactChannel.phone;
const _email = ContactChannel.email;

/// The sign-in's screens (the owner's mockups `design/m8-phone-sign-in.jpg`,
/// `design/m8-sms-code-error.jpg`), by phone and by e-mail, and the closed
/// screen, with the app's real font.
void main() {
  setUpAll(loadAppFonts);

  Set<LucideGlyph> glyphsIn(WidgetTester tester, Type screen) => {
    for (final i in tester.widgetList<LucideIcon>(
      find.descendant(of: find.byType(screen), matching: find.byType(LucideIcon)),
    ))
      i.glyph,
  };

  testWidgets(
    'Lucide icons only: the handset, the country chevron and the mail button on the number; the envelope and the handset on the address; the code screen\'s back chevron',
    (tester) async {
      final app = SignInApp(tester);
      await app.start();
      expect(glyphsIn(tester, SignInScreen), {
        LucideGlyph.phoneFilled,
        LucideGlyph.chevronDown,
        LucideGlyph.mail,
      }, reason: 'the picture\'s handset, the country chevron, no tile');
      await app.open(_email);
      expect(glyphsIn(tester, SignInScreen), {LucideGlyph.mail, LucideGlyph.phone});
      await app.askCode(_phone);
      expect(glyphsIn(tester, SignInCodeScreen), {
        LucideGlyph.chevronLeft,
      }, reason: 'the back chevron; the bubble is a picture');
    },
  );

  testWidgets(
    'the SMS code screen to its mockup: the chevron and the Lookly logo on one row, the bubble picture, the number in bold',
    (tester) async {
      useRoomyPhone(tester);
      final app = SignInApp(tester);
      await app.start();
      await app.askCode(_phone);
      final screen = find.byType(SignInCodeScreen);
      final back = find.descendant(of: screen, matching: find.byKey(const Key('auth.back')));
      final logo = find.descendant(of: screen, matching: find.byKey(const Key('code.logo')));
      final picture = find.descendant(of: screen, matching: find.byKey(const Key('code.illustration')));
      expect(back, findsOneWidget);
      expect(logo, findsOneWidget);
      expect(picture, findsOneWidget);
      expect(
        (tester.getCenter(back).dy - tester.getCenter(logo).dy).abs(),
        lessThan(1),
        reason: 'the chevron and the logo on one row',
      );
      expect(tester.getCenter(logo).dx, closeTo(tester.getCenter(screen).dx, 1), reason: 'the logo centred');
      final image = tester.widget<Image>(picture);
      expect((image.image as AssetImage).assetName, 'assets/illustrations/sms_bubble.webp');
      expect(image.excludeFromSemantics, isTrue, reason: 'decoration');
      // Its place is kept before the picture decodes (both sides given, in the
      // picture's 384×264 proportion), so nothing below jumps.
      expect(image.width, 176);
      expect(image.height, closeTo(176 * 264 / 384, 0.01));
      expect(tester.getCenter(picture).dx, closeTo(tester.getCenter(screen).dx, 1), reason: 'the picture centred');
      expect(
        tester.getRect(picture).bottom,
        lessThan(tester.getRect(find.text('SMS kodni kiriting')).top),
        reason: 'the picture above the title',
      );
      // The number stands out in the line under the title.
      final line = tester.widget<RichText>(
        find.descendant(of: find.byKey(const Key('code.sentTo')), matching: find.byType(RichText)),
      );
      final spans = <TextSpan>[];
      line.text.visitChildren((s) {
        if (s is TextSpan && s.text != null) spans.add(s);
        return true;
      });
      expect(line.text.toPlainText(), '+998 90 123 45 67 raqamiga 6 xonali kod yubordik.');
      final number = spans.firstWhere((s) => s.text == '+998 90 123 45 67');
      expect(number.style?.fontWeight, FontWeight.w700);
    },
  );

  for (final channel in ContactChannel.values) {
    testWidgets('the ${channel.name} code screen: a 40 pt title, the 56 pt violet pill', (tester) async {
      useRoomyPhone(tester);
      final app = SignInApp(tester);
      await app.start();
      await app.askCode(channel);
      expectAuthLook(tester, pillKey: 'code.submit');
    });
  }

  testWidgets('the address and the number are twins: the same field height, buttons and legal line', (tester) async {
    useRoomyPhone(tester);
    final app = SignInApp(tester);
    await app.start();
    Map<String, Size> sizes(String prefix, String field, String other) => {
      for (final (what, key) in [
        ('field', field),
        ('submit', '$prefix.submit'),
        ('other way', other),
        ('legal', '$prefix.legal'),
      ])
        what: tester.getSize(find.byKey(Key(key))),
    };
    final phone = sizes('phone', 'phone.number', 'phone.toEmail');
    await app.open(_email);
    final email = sizes('email', 'email.address', 'email.toPhone');
    for (final MapEntry(key: what, value: size) in phone.entries) {
      expect(email[what]!.width, closeTo(size.width, 1), reason: what);
      expect(email[what]!.height, closeTo(size.height, 3), reason: what);
    }
  });

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 2.0),
    (360.0, 740.0, 24.0, 16.0, 2.0),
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

      final app = SignInApp(tester);
      await app.start();
      await check(SignInScreen, ['phone.number', 'phone.submit', 'phone.toEmail'], 'phone.legal');
      // A whole number fits behind "+998" without scrolling inside the field.
      await tester.enterText(find.byKey(const Key('phone.number')), '90 123 45 67');
      await tester.pump();
      expectNumberWhole(tester);
      final typed = find.descendant(of: find.byKey(const Key('phone.number')), matching: find.byType(EditableText));
      final numberSize = tester.widget<EditableText>(typed).style.fontSize!;
      if (w == 390 && scale == 1.0) {
        expect(numberSize, 20, reason: 'room enough: the mockup\'s size, not shrunk');
      }
      if (w == 320 && scale > 1) expect(numberSize, lessThan(20), reason: 'shrunk to stay whole');
      // Only the number shrinks: an error under the field keeps the phone's text size.
      await tester.enterText(find.byKey(const Key('phone.number')), '90 12');
      await app.tapAndGo(find.byKey(const Key('phone.submit')));
      final error = tester.renderObject<RenderParagraph>(find.text('Telefon raqamini to‘liq kiriting: 9 ta raqam.'));
      expect(error.textScaler.scale(10), closeTo(10 * scale, 0.01));
      await tester.enterText(find.byKey(const Key('phone.number')), '90 123 45 67');
      await tester.pump();

      await app.open(_email);
      await check(SignInScreen, ['email.address', 'email.submit', 'email.toPhone'], 'email.legal');
      await app.askCode(_email);
      await check(SignInCodeScreen, [
        'auth.back',
        'code.field',
        'code.resend',
        'code.submit',
        'code.changeContact',
      ], 'code.changeContact');
      await app.tapAndGo(find.byKey(const Key('code.changeContact')));

      await app.askCode(_phone);
      await check(SignInCodeScreen, [
        'auth.back',
        'code.field',
        'code.resend',
        'code.submit',
        'code.changeContact',
      ], 'code.changeContact');

      await app.tapAndGo(find.byKey(const Key('code.changeContact')));
      await check(SignInScreen, ['phone.number', 'phone.submit', 'phone.toEmail'], 'phone.legal');
    });

    testWidgets('$w×$h at text $scale: the closed screen fits, its retry and contacts reachable', (tester) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = SignInApp(tester);
      app.h.backend.handlers[supportPath] = (_) => JsonReply(200, {
        'email': 'support@lookly.uz',
        'telegram': 'lookly_uz',
        'faqUrl': 'https://lookly.uz/#savollar',
      });
      await app.start(smsOn: false, emailOn: false, expectAt: AtlasRoutes.signInClosed);
      expect(tester.takeException(), isNull);
      expect(find.byType(SignInClosedScreen), findsOneWidget);
      for (final key in ['signInClosed.retry', 'signInClosed.support.telegram', 'signInClosed.support.faq']) {
        final f = find.byKey(Key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: key);
        expect(tester.getRect(f).bottom, lessThanOrEqualTo(h - bottom), reason: '$key above the bottom edge');
      }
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
