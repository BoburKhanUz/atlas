import 'dart:async';

import 'package:atlas_mobile/core/contact_code/code_entry_view.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/contact_code/contact_code_flow.dart';
import 'package:atlas_mobile/core/contact_code/contact_entry_view.dart';
import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// A flow whose server calls are scripted by the test.
class _ScriptedFlow extends ContactCodeFlow {
  _ScriptedFlow(this.channel);

  @override
  final ContactChannel channel;

  @override
  String get switchedOffText => 'Hozir ishlamayapti.';

  static Future<ContactCodeSent> Function(String contact) send = _sent;
  static Future<bool> Function(String contact, String code) check = (_, _) async => true;
  static final sent = <String>[];
  static final checked = <String>[];

  static Future<ContactCodeSent> _sent(String p) async =>
      ContactCodeSent(contact: p, resendAfter: const Duration(seconds: 60));

  @override
  Future<ContactCodeSent> sendCode(String contact) {
    sent.add(contact);
    return send(contact);
  }

  @override
  Future<bool> checkCode(String contact, String code) {
    checked.add(code);
    return check(contact, code);
  }
}

final _flow = NotifierProvider<_ScriptedFlow, ContactCodeState>(() => _ScriptedFlow(ContactChannel.phone));
final _emailFlow = NotifierProvider<_ScriptedFlow, ContactCodeState>(() => _ScriptedFlow(ContactChannel.email));

ApiHttpFailure _http(ApiErrorCode code, {String? message}) =>
    ApiHttpFailure(statusCode: 400, code: code, serverMessage: message);

void main() {
  setUpAll(loadAppFonts);
  late DateTime now;
  late ProviderContainer container;
  late int codeSteps;
  late int contactChanges;

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 10);
    codeSteps = 0;
    contactChanges = 0;
    _ScriptedFlow.send = _ScriptedFlow._sent;
    _ScriptedFlow.check = (_, _) async => true;
    _ScriptedFlow.sent.clear();
    _ScriptedFlow.checked.clear();
  });

  Future<void> pump(
    WidgetTester tester,
    Widget view, {
    Size size = const Size(390, 844),
    double text = 1,
    Locale? locale,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [contactCodeClockProvider.overrideWithValue(() => now)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: locale ?? testLocale,
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: testSupportedLocales,
          theme: AtlasTheme.light(),
          home: MediaQuery.withClampedTextScaling(minScaleFactor: text, maxScaleFactor: text, child: view),
        ),
      ),
    );
    await tester.pump();
  }

  Widget phoneView() => ContactEntryView(
    flow: _flow,
    title: 'Telefon raqam bilan kirish',
    subtitle: 'Raqamingizga SMS kod yuboramiz.',
    onCodeStep: () => codeSteps++,
  );

  Widget codeView() => CodeEntryView(flow: _flow, submitLabel: 'Kirish', onChangeContact: () => contactChanges++);

  Widget emailView() => ContactEntryView(
    flow: _emailFlow,
    title: 'Email bilan kirish',
    subtitle: 'Emailingizga 6 xonali kod yuboramiz.',
    onCodeStep: () => codeSteps++,
  );

  Widget emailCodeView() =>
      CodeEntryView(flow: _emailFlow, submitLabel: 'Kirish', onChangeContact: () => contactChanges++);

  Future<void> emailCodeSent(WidgetTester tester, {String email = 'ali@test.local'}) async {
    await container.read(_emailFlow.notifier).request(email);
    await tester.pump();
  }

  Future<void> codeSent(WidgetTester tester) async {
    await container.read(_flow.notifier).request('901234567');
    await tester.pump();
  }

  group('the phone step', () {
    testWidgets('the number is grouped as typed and "Kod olish" sends +998 and nine digits', (tester) async {
      await pump(tester, phoneView());
      await tester.enterText(find.byKey(const Key('phone.number')), '+998901234567');
      await tester.pump();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, '90 123 45 67');
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(_ScriptedFlow.sent, ['+998901234567']);
      expect(codeSteps, 1);
    });

    testWidgets('an incomplete number is refused on the field, nothing is sent', (tester) async {
      await pump(tester, phoneView());
      await tester.enterText(find.byKey(const Key('phone.number')), '90 123');
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(find.text('Telefon raqamini to‘liq kiriting: 9 ta raqam.'), findsOneWidget);
      expect(_ScriptedFlow.sent, isEmpty);
      expect(codeSteps, 0);
    });

    testWidgets('a refusal is shown and the code step does not open; SMS_UNAVAILABLE opens it', (tester) async {
      await pump(tester, phoneView());
      _ScriptedFlow.send = (_) async => throw const NoNetworkFailure();
      await tester.enterText(find.byKey(const Key('phone.number')), '901234567');
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(find.byKey(const Key('phone.error')), findsOneWidget);
      expect(codeSteps, 0);
      _ScriptedFlow.send = (_) async => throw const ApiHttpFailure(statusCode: 503, code: ApiErrorCode.smsUnavailable);
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(codeSteps, 1);
      expect(find.byKey(const Key('phone.error')), findsNothing);
    });

    testWidgets('the button shows progress while the request runs', (tester) async {
      final answer = Completer<ContactCodeSent>();
      _ScriptedFlow.send = (_) => answer.future;
      await pump(tester, phoneView());
      await tester.enterText(find.byKey(const Key('phone.number')), '901234567');
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      answer.complete(const ContactCodeSent(contact: '+998901234567', resendAfter: Duration(seconds: 60)));
      await tester.pump();
      expect(codeSteps, 1);
    });
  });

  group('the code step', () {
    testWidgets('names the number, sends the six digits typed', (tester) async {
      await pump(tester, codeView());
      await codeSent(tester);
      expect(find.text('+998 90 123 45 67 raqamiga 6 xonali kod yubordik.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('code.field')), '275093');
      await tester.pump();
      for (final d in ['2', '7', '5', '0', '9', '3']) {
        expect(find.descendant(of: find.byType(CodeBoxes), matching: find.text(d)), findsOneWidget);
      }
      await tester.pump();
      expect(_ScriptedFlow.checked, ['275093']);
      expect(container.read(_flow).step, ContactCodeStep.done);
    });

    testWidgets('only digits, at most six, go in the boxes (a pasted code with spaces too)', (tester) async {
      await pump(tester, codeView());
      await codeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '27 50 93 11');
      await tester.pump();
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, '275093');
    });

    testWidgets('a wrong code: the boxes turn red with the message under them; typing clears it', (tester) async {
      _ScriptedFlow.check = (_, _) async => throw _http(
        ApiErrorCode.phoneCodeInvalid,
        message: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.',
      );
      await pump(tester, codeView());
      await codeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '000000');
      await tester.pump();
      expect(find.byKey(const Key('code.rejected')), findsOneWidget);
      expect(find.text('Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.'), findsOneWidget);
      final redBoxes = find.descendant(
        of: find.byType(CodeBoxes),
        matching: find.byWidgetPredicate(
          (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
        ),
      );
      expect(redBoxes, findsNWidgets(6));
      // Only the boxes are red: the invisible field over them draws no
      // error outline of its own (the theme's would frame all six).
      final hidden = tester.widget<InputDecorator>(
        find.descendant(of: find.byType(CodeBoxes), matching: find.byType(InputDecorator)),
      );
      expect(hidden.decoration.errorText, isNotNull, reason: 'the field is in its error state');
      for (final border in [hidden.decoration.errorBorder, hidden.decoration.focusedErrorBorder]) {
        expect(border, InputBorder.none);
      }
      await tester.enterText(find.byKey(const Key('code.field')), '00000');
      await tester.pump();
      expect(find.byKey(const Key('code.rejected')), findsNothing);
      expect(redBoxes, findsNothing);
    });

    testWidgets('an expired code empties the boxes and says to ask for a new one', (tester) async {
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.phoneCodeExpired);
      await pump(tester, codeView());
      await codeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '123456');
      await tester.pump();
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, isEmpty);
      expect(find.text('Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.'), findsOneWidget);
    });

    testWidgets('resend counts down from the server\'s wait, then sends a new code', (tester) async {
      await pump(tester, codeView());
      await codeSent(tester);
      expect(find.text('Yangi kod: 1:00'), findsOneWidget);
      expect(
        tester
            .widget<TextButton>(
              find.descendant(of: find.byKey(const Key('code.resend')), matching: find.byType(TextButton)),
            )
            .onPressed,
        isNull,
      );
      now = now.add(const Duration(seconds: 18));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Yangi kod: 0:42'), findsOneWidget);
      now = now.add(const Duration(seconds: 42));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Kodni qayta yuborish'), findsOneWidget);
      await tester.tap(find.byKey(const Key('code.resend')));
      await tester.pump();
      expect(_ScriptedFlow.sent, hasLength(2));
      expect(find.text('Yangi kod: 1:00'), findsOneWidget);
    });

    testWidgets('after a wrong code, "Kodni qayta yuborish": the boxes empty and back to their normal colour', (
      tester,
    ) async {
      _ScriptedFlow.check = (_, _) async => throw _http(
        ApiErrorCode.phoneCodeInvalid,
        message: 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.',
      );
      await pump(tester, codeView());
      await codeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '000000');
      await tester.pump();
      final redBoxes = find.descendant(
        of: find.byType(CodeBoxes),
        matching: find.byWidgetPredicate(
          (w) => w is AnimatedContainer && (w.decoration as BoxDecoration?)?.color == AtlasColors.errorSoft,
        ),
      );
      expect(redBoxes, findsNWidgets(6));
      now = now.add(const Duration(seconds: 60));
      await tester.pump(const Duration(seconds: 1));
      expect(redBoxes, findsNWidgets(6), reason: 'still the wrong code until a new one is asked for');
      await tester.tap(find.byKey(const Key('code.resend')));
      await tester.pump();
      expect(_ScriptedFlow.sent, hasLength(2));
      expect(redBoxes, findsNothing);
      expect(find.byKey(const Key('code.rejected')), findsNothing);
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, isEmpty);
    });

    testWidgets('"Raqamni o‘zgartirish" and the back button go back to the number', (tester) async {
      await pump(tester, codeView());
      await codeSent(tester);
      await tester.tap(find.byKey(const Key('code.changeContact')));
      await tester.tap(find.byKey(const Key('auth.back')));
      expect(contactChanges, 2);
    });

    testWidgets('after SMS_UNAVAILABLE the code can still be typed, with a note rather than an error', (tester) async {
      _ScriptedFlow.send = (_) async => throw const ApiHttpFailure(statusCode: 503, code: ApiErrorCode.smsUnavailable);
      await pump(tester, codeView());
      await codeSent(tester);
      expect(
        find.text('SMS yuborishda muammo bo‘ldi. Kod kelsa, uni kiriting; kelmasa, birozdan so‘ng qayta so‘rang.'),
        findsOneWidget,
      );
      expect(find.text('+998 90 123 45 67 raqamiga kod so‘raldi.'), findsOneWidget);
      expect(find.textContaining('kod yubordik'), findsNothing);
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).enabled, isTrue);
      expect(find.text('Yangi kod: 1:00'), findsOneWidget);
    });
  });

  group('the e-mail step', () {
    testWidgets('the address is sent trimmed and in lower case; the field is an e-mail field', (tester) async {
      await pump(tester, emailView());
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.keyboardType, TextInputType.emailAddress);
      expect(field.autofillHints, contains(AutofillHints.email));
      expect(field.autocorrect, isFalse);
      expect(find.text('siz@example.com'), findsOneWidget, reason: 'an example in the empty field');
      final semantics = tester.ensureSemantics();
      await tester.pump();
      expect(tester.getSemantics(find.byKey(const Key('email.address'))).label, contains('Email'));
      semantics.dispose();
      await tester.enterText(find.byKey(const Key('email.address')), ' Ali@Test.local ');
      await tester.tap(find.byKey(const Key('email.submit')));
      await tester.pump();
      expect(_ScriptedFlow.sent, ['ali@test.local']);
      expect(codeSteps, 1);
    });

    testWidgets('an empty or malformed address is refused on the field, nothing is sent', (tester) async {
      await pump(tester, emailView());
      await tester.tap(find.byKey(const Key('email.submit')));
      await tester.pump();
      expect(find.text('Emailni kiriting'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('email.address')), 'ali@test');
      await tester.tap(find.byKey(const Key('email.submit')));
      await tester.pump();
      expect(find.text('Email noto‘g‘ri ko‘rinishda'), findsOneWidget);
      expect(_ScriptedFlow.sent, isEmpty);
      expect(codeSteps, 0);
    });

    testWidgets('the keyboard\'s "done" asks for the code too', (tester) async {
      await pump(tester, emailView());
      await tester.enterText(find.byKey(const Key('email.address')), 'ali@test.local');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(_ScriptedFlow.sent, ['ali@test.local']);
    });

    testWidgets('a refusal shows on this step; its picture is the envelope', (tester) async {
      _ScriptedFlow.send = (_) async => throw const NoNetworkFailure();
      await pump(tester, emailView());
      final picture = tester.widget<Image>(
        find.descendant(of: find.byKey(const Key('email.illustration')), matching: find.byType(Image)),
      );
      expect((picture.image as AssetImage).assetName, 'assets/illustrations/envelope.webp');
      await tester.enterText(find.byKey(const Key('email.address')), 'ali@test.local');
      await tester.tap(find.byKey(const Key('email.submit')));
      await tester.pump();
      expect(find.byKey(const Key('email.error')), findsOneWidget);
      expect(codeSteps, 0);
    });
  });

  group('the e-mailed code step', () {
    Text sentTo(WidgetTester tester) => tester.widget<Text>(find.byKey(const Key('code.sentTo')));

    testWidgets('names the address in bold, with "Emailni o‘zgartirish"', (tester) async {
      await pump(tester, emailCodeView());
      await emailCodeSent(tester);
      expect(find.text('Emaildagi kodni kiriting'), findsOneWidget);
      expect(
        sentTo(tester).textSpan!.toPlainText().replaceAll('\u200B', ''),
        'ali@test.local manziliga 6 xonali kod yubordik.',
      );
      // A screen reader hears the address whole.
      expect(sentTo(tester).textSpan!.toPlainText(), startsWith('ali@test.local'));
      expect(find.textContaining('SMS'), findsNothing);
      await tester.tap(find.text('Emailni o‘zgartirish'));
      expect(contactChanges, 1);
    });

    testWidgets('no answer in time: a code was asked for, not sent; it can still be typed', (tester) async {
      _ScriptedFlow.send = (_) async => throw const TimeoutFailure('receive', mayHaveArrived: true);
      await pump(tester, emailCodeView());
      await emailCodeSent(tester);
      expect(
        sentTo(tester).textSpan!.toPlainText(includeSemanticsLabels: false).replaceAll('\u200B', ''),
        'ali@test.local manziliga kod so‘raldi.',
      );
      expect(find.byKey(const Key('code.error')), findsOneWidget);
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).enabled, isTrue);
      expect(find.text('Yangi kod: 1:00'), findsOneWidget);
    });

    testWidgets('a code pasted from the mail with its words around it goes in the boxes', (tester) async {
      await pump(tester, emailCodeView());
      await emailCodeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), 'Lookly kodi: 619 204.');
      await tester.pump();
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, '619204');
      expect(
        tester.widget<TextField>(find.byKey(const Key('code.field'))).autofillHints,
        contains(AutofillHints.oneTimeCode),
      );
    });

    for (final (clip, what) in [
      ('Lookly kodi: 619204. Uni hech kimga aytmang.', 'a message with a code'),
      ('salom', 'a text without a code'),
      (null, 'nothing copied'),
    ]) {
      testWidgets('"Kodni qo‘yish": $what', (tester) async {
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async => call.method == 'Clipboard.getData' && clip != null ? {'text': clip} : null,
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null),
        );
        await pump(tester, emailCodeView());
        await emailCodeSent(tester);
        await tester.tap(find.byKey(const Key('code.paste')));
        await tester.pump();
        await tester.pump();
        final typed = tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text;
        if (clip != null && clip.contains('619')) {
          expect(typed, '619204');
          expect(_ScriptedFlow.checked, ['619204'], reason: 'sent at once, as a typed code is');
          expect(find.byKey(const Key('code.pasteNone')), findsNothing);
        } else {
          expect(typed, isEmpty);
          expect(_ScriptedFlow.checked, isEmpty);
          expect(find.text('Nusxa olingan 6 xonali kod topilmadi.'), findsOneWidget);
          await tester.enterText(find.byKey(const Key('code.field')), '6');
          await tester.pump();
          expect(find.byKey(const Key('code.pasteNone')), findsNothing, reason: 'gone once the user types');
        }
      });
    }

    testWidgets('a wrong code: the server\'s words with the tries left, under red boxes', (tester) async {
      const message = 'Kod noto‘g‘ri. Yana 2 marta urinib ko‘rishingiz mumkin.';
      _ScriptedFlow.check = (_, _) async => throw _http(ApiErrorCode.emailCodeInvalid, message: message);
      await pump(tester, emailCodeView());
      await emailCodeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '000000');
      await tester.pump();
      expect(find.text(message), findsOneWidget);
    });

    testWidgets('the app put away and brought back: the typed digits stay and the countdown is right', (tester) async {
      await pump(tester, emailCodeView());
      await emailCodeSent(tester);
      await tester.enterText(find.byKey(const Key('code.field')), '619');
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      now = now.add(const Duration(seconds: 25));
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(const Duration(seconds: 1));
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, '619');
      expect(find.text('Yangi kod: 0:35'), findsOneWidget);
    });
  });

  for (final (name, view) in [
    ('phone', phoneView),
    ('code', codeView),
    ('e-mail', emailView),
    ('e-mailed code', emailCodeView),
  ]) {
    testWidgets('the $name step fits a 320×568 phone at the 2.0 text cap without overflow', (tester) async {
      await pump(tester, view(), size: const Size(320, 568), text: 2);
      if (name == 'code') await codeSent(tester);
      if (name == 'e-mailed code') {
        await emailCodeSent(tester, email: 'gulnoraxon.abdurahmonova1990@example-company.uz');
      }
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  for (final language in AppLocalizations.supportedLocales) {
    for (final width in [320.0, 360.0]) {
      for (final (name, view, field, typed) in [
        ('phone', phoneView, 'phone.number', ['', '90 1']),
        ('e-mail', emailView, 'email.address', ['', 'ali@test']),
      ]) {
        testWidgets('${language.languageCode}, $width wide, text 2.0: what is wrong with the $name is said whole', (
          tester,
        ) async {
          AppStrings.use(language);
          addTearDown(() => AppStrings.use(testLocale));
          await pump(tester, view(), size: Size(width, 800), text: 2, locale: language);
          final key = field.split('.').first;
          for (final value in typed) {
            await tester.enterText(find.byKey(Key(field)), value);
            await tester.ensureVisible(find.byKey(Key('$key.submit')));
            await tester.tap(find.byKey(Key('$key.submit')));
            await tester.pump(const Duration(seconds: 1));
            final channel = key == 'phone' ? ContactChannel.phone : ContactChannel.email;
            final error = tester.renderObject<RenderParagraph>(find.text(channel.problemWith(value)!));
            expect(error.didExceedMaxLines, isFalse, reason: channel.problemWith(value));
          }
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('on a 320×568 phone at the 2.0 text cap the whole number shows in the field, and the hint', (
    tester,
  ) async {
    await pump(tester, phoneView(), size: const Size(320, 568), text: 2);
    // The hint (one line, cut with an ellipsis when it does not fit).
    final hint = tester.renderObject<RenderParagraph>(find.text('90 123 45 67'));
    expect(hint.size.width, greaterThanOrEqualTo(hint.getMaxIntrinsicWidth(double.infinity) - 0.5));
    await tester.enterText(find.byKey(const Key('phone.number')), '901234567');
    await tester.pump();
    // The typed number: a single-line field scrolls what does not fit.
    final typed = tester.allRenderObjects.whereType<RenderEditable>().single;
    expect(typed.size.width, greaterThanOrEqualTo(typed.getMaxIntrinsicWidth(double.infinity) - 0.5));
  });
}
