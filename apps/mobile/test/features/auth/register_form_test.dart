import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/features/auth/presentation/auth_messages.dart';
import 'package:atlas_mobile/features/auth/presentation/birth_date_field.dart';
import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../legal/legal_test.dart' show LegalApp;

/// Turns a wheel by [rows] (up: later values) and lets go without a fling,
/// as a finger that stops before lifting.
Future<void> turn(WidgetTester tester, String wheel, int rows) async {
  final f = find.byKey(Key('birthDate.$wheel'));
  final extent = tester.widget<ListWheelScrollView>(f).itemExtent;
  final g = await tester.startGesture(tester.getCenter(f));
  // The first kTouchSlop of a drag only decides that it is a drag.
  final dir = rows.sign.toDouble();
  await g.moveBy(Offset(0, -dir * (kTouchSlop + 1)));
  await tester.pump(const Duration(milliseconds: 16));
  const steps = 20;
  for (var i = 0; i < steps; i++) {
    await g.moveBy(Offset(0, -extent * rows / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await g.up();
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

const _rule = 'Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.';

/// Registration's new parts (owner decision, 2026-12-03): the password's
/// rules, the optional birth date, one consent box.
void main() {
  group('a new password', () {
    test('needs 8 characters with a letter and a digit', () {
      // Worked out by hand against the rule.
      for (final (password, ok) in [
        ('', false),
        ('abc1234', false), // 7
        ('abcdefgh', false), // no digit
        ('12345678', false), // no letter
        ('--------', false),
        ('abcdefg1', true),
        ('1234567a', true),
        ('Parol 2026', true),
        ('o‘zbek123', true),
        ('пароль12', true), // Cyrillic letters are letters
        ('abcdefg٣', false), // the digit is 0-9, as on the server
      ]) {
        expect(AuthValidators.newPassword(password), ok ? isNull : _rule, reason: '"$password"');
      }
    });

    test('signing in never checks the rule (passwords set before it keep working)', () {
      expect(AuthValidators.loginPassword('abcdefgh'), isNull);
      expect(AuthValidators.loginPassword('short'), isNull);
    });
  });

  Future<LegalApp> open(WidgetTester tester) async {
    final app = LegalApp(tester, overrides: [birthDateClockProvider.overrideWithValue(() => DateTime(2026, 12, 3, 9))]);
    app.h.backend.script(P.legal, [JsonReply(200, legalJson(version: 'v-test'))]);
    app.h.backend.script(P.register, [JsonReply(201, pairJson(1))]);
    await app.start(AtlasRoutes.register);
    return app;
  }

  testWidgets('the rules under the password are ticked while it is typed; a weak one is refused', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await open(tester);
    Finder rule(String label) => find.bySemanticsLabel(label);

    expect(rule('Kamida 8 ta belgi: hali bajarilmagan'), findsOneWidget);
    expect(rule('Harf va raqam: hali bajarilmagan'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('register.password')), 'abcdefgh');
    await app.settle();
    expect(rule('Kamida 8 ta belgi: bajarildi'), findsOneWidget);
    expect(rule('Harf va raqam: hali bajarilmagan'), findsOneWidget);

    // Settled: the field scrolls itself into view when focused.
    await tester.enterText(find.byKey(const Key('register.email')), 'new@test.local');
    await app.settle();
    await app.tickConsent();
    await app.tap(find.byKey(const Key('register.submit')));
    expect(find.text(_rule), findsOneWidget);
    expect(app.h.backend.calls(P.register), 0);

    await tester.enterText(find.byKey(const Key('register.password')), 'abcdefg1');
    await app.settle();
    expect(rule('Harf va raqam: bajarildi'), findsOneWidget);
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.h.backend.calls(P.register), 1);
    semantics.dispose();
  });

  testWidgets('the birth date: picked on the wheels, shown in Uzbek, sent as a calendar date', (tester) async {
    final app = await open(tester);
    await app.fillRegister();
    await app.tap(find.byKey(const Key('register.birthDate')));
    expect(find.byKey(const Key('birthDate.sheet')), findsOneWidget);
    // Nothing chosen yet: the wheels start on 1 January, twenty years back.
    expect(find.text('2006-yil 1-yanvar'), findsOneWidget);

    await turn(tester, 'year', -8); // 1998
    await turn(tester, 'month', 2); // mart
    await turn(tester, 'day', 14); // 15
    expect(find.byKey(const Key('birthDate.value')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '1998-yil 15-mart');

    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.byKey(const Key('birthDate.sheet')), findsNothing);
    expect(find.text('1998-yil 15-mart'), findsOneWidget);

    await app.tickConsent();
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.registerBody(0), allOf(containsPair('birthDate', '1998-03-15'), containsPair('guardianConsent', true)));
    expect(app.registerBody(0).containsKey('ageConfirmed'), isFalse);
  });

  testWidgets('the birth date can be cleared again; then none is sent', (tester) async {
    final app = await open(tester);
    await app.fillRegister();
    await app.tap(find.byKey(const Key('register.birthDate')));
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text('2006-yil 1-yanvar'), findsOneWidget);

    await app.tap(find.byKey(const Key('register.birthDate.clear')));
    expect(find.text('2006-yil 1-yanvar'), findsNothing);
    expect(find.byKey(const Key('register.birthDate.clear')), findsNothing);

    await app.tickConsent();
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.registerBody(0).containsKey('birthDate'), isFalse);
  });

  testWidgets('no date after today, no 31 February', (tester) async {
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    String value() => tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data!;

    await turn(tester, 'day', 30); // 31 January 2006
    expect(value(), '2006-yil 31-yanvar');
    await turn(tester, 'month', 1); // February 2006 has 28 days
    expect(value(), '2006-yil 28-fevral');
    expect(
      tester.widget<ListWheelScrollView>(find.byKey(const Key('birthDate.day'))).childDelegate.estimatedChildCount,
      28,
    );

    await turn(tester, 'year', 20); // 2026
    await turn(tester, 'month', 10); // December 2026: after 3 December
    expect(value(), '2026-yil 3-dekabr');
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text('2026-yil 3-dekabr'), findsOneWidget);
  });
}
