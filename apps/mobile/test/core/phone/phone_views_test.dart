import 'dart:async';

import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/phone/code_entry_view.dart';
import 'package:atlas_mobile/core/phone/phone_code_flow.dart';
import 'package:atlas_mobile/core/phone/phone_entry_view.dart';
import 'package:atlas_mobile/core/widgets/code_boxes.dart';
import 'package:flutter/rendering.dart' show RenderEditable, RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// A flow whose server calls are scripted by the test.
class _ScriptedFlow extends PhoneCodeFlow {
  static Future<PhoneCodeSent> Function(String phone) send = _sent;
  static Future<bool> Function(String phone, String code) check = (_, _) async => true;
  static final sent = <String>[];
  static final checked = <String>[];

  static Future<PhoneCodeSent> _sent(String p) async =>
      PhoneCodeSent(phone: p, resendAfter: const Duration(seconds: 60));

  @override
  Future<PhoneCodeSent> sendCode(String phone) {
    sent.add(phone);
    return send(phone);
  }

  @override
  Future<bool> checkCode(String phone, String code) {
    checked.add(code);
    return check(phone, code);
  }
}

final _flow = NotifierProvider<_ScriptedFlow, PhoneCodeState>(_ScriptedFlow.new);

ApiHttpFailure _http(ApiErrorCode code, {String? message}) =>
    ApiHttpFailure(statusCode: 400, code: code, serverMessage: message);

void main() {
  setUpAll(loadAppFonts);
  late DateTime now;
  late ProviderContainer container;
  late int codeSteps;
  late int numberChanges;

  setUp(() {
    now = DateTime.utc(2026, 12, 8, 10);
    codeSteps = 0;
    numberChanges = 0;
    _ScriptedFlow.send = _ScriptedFlow._sent;
    _ScriptedFlow.check = (_, _) async => true;
    _ScriptedFlow.sent.clear();
    _ScriptedFlow.checked.clear();
  });

  Future<void> pump(WidgetTester tester, Widget view, {Size size = const Size(390, 844), double text = 1}) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    container = ProviderContainer(overrides: [phoneCodeClockProvider.overrideWithValue(() => now)]);
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          locale: testLocale,
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: testSupportedLocales,
          theme: AtlasTheme.light(),
          home: MediaQuery.withClampedTextScaling(minScaleFactor: text, maxScaleFactor: text, child: view),
        ),
      ),
    );
    await tester.pump();
  }

  Widget phoneView() => PhoneEntryView(
    flow: _flow,
    title: 'Telefon raqam bilan kirish',
    subtitle: 'Raqamingizga SMS kod yuboramiz.',
    onCodeStep: () => codeSteps++,
  );

  Widget codeView() => CodeEntryView(flow: _flow, submitLabel: 'Kirish', onChangeNumber: () => numberChanges++);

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
      expect(find.text(PhoneCodeFlow.incompletePhone), findsOneWidget);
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
      final answer = Completer<PhoneCodeSent>();
      _ScriptedFlow.send = (_) => answer.future;
      await pump(tester, phoneView());
      await tester.enterText(find.byKey(const Key('phone.number')), '901234567');
      await tester.tap(find.byKey(const Key('phone.submit')));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      answer.complete(const PhoneCodeSent(phone: '+998901234567', resendAfter: Duration(seconds: 60)));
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
      await tester.tap(find.byKey(const Key('code.submit')));
      await tester.pump();
      expect(_ScriptedFlow.checked, ['275093']);
      expect(container.read(_flow).step, PhoneCodeStep.done);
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
      await tester.tap(find.byKey(const Key('code.submit')));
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
      await tester.tap(find.byKey(const Key('code.submit')));
      await tester.pump();
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).controller!.text, isEmpty);
      expect(find.text('Kod eskirgan yoki yaroqsiz. Yangi kod so‘rang.'), findsOneWidget);
    });

    testWidgets('resend counts down from the server\'s wait, then sends a new code', (tester) async {
      await pump(tester, codeView());
      await codeSent(tester);
      expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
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
      expect(find.text('Kodni qayta yuborish 0:42'), findsOneWidget);
      now = now.add(const Duration(seconds: 42));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Kodni qayta yuborish'), findsOneWidget);
      await tester.tap(find.byKey(const Key('code.resend')));
      await tester.pump();
      expect(_ScriptedFlow.sent, hasLength(2));
      expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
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
      await tester.tap(find.byKey(const Key('code.submit')));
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
      await tester.tap(find.byKey(const Key('code.changeNumber')));
      await tester.tap(find.byKey(const Key('auth.back')));
      expect(numberChanges, 2);
    });

    testWidgets('after SMS_UNAVAILABLE the code can still be typed, with a note rather than an error', (tester) async {
      _ScriptedFlow.send = (_) async => throw const ApiHttpFailure(statusCode: 503, code: ApiErrorCode.smsUnavailable);
      await pump(tester, codeView());
      await codeSent(tester);
      expect(find.text(PhoneCodeFlow.smsMayArrive), findsOneWidget);
      expect(find.text('+998 90 123 45 67 raqamiga kod so‘raldi.'), findsOneWidget);
      expect(find.textContaining('kod yubordik'), findsNothing);
      expect(tester.widget<TextField>(find.byKey(const Key('code.field'))).enabled, isTrue);
      expect(find.text('Kodni qayta yuborish 1:00'), findsOneWidget);
    });
  });

  for (final (name, view) in [('phone', phoneView), ('code', codeView)]) {
    testWidgets('the $name step fits a 320×568 phone at the 1.6 text cap without overflow', (tester) async {
      await pump(tester, view(), size: const Size(320, 568), text: 1.6);
      if (name == 'code') await codeSent(tester);
      await tester.pump();
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('on a 320×568 phone at the 1.6 text cap the whole number shows in the field, and the hint', (
    tester,
  ) async {
    await pump(tester, phoneView(), size: const Size(320, 568), text: 1.6);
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
