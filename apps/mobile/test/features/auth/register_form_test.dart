import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/profile/birth_date_rules.dart';
import 'package:atlas_mobile/features/auth/domain/auth_validators.dart';
import 'package:flutter/semantics.dart' show SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/birth_date_wheels.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../legal/legal_test.dart' show LegalApp;

const _tooYoung = 'Lookly’dan 18 yoshdan boshlab foydalanish mumkin.';
const _rule = 'Parol kamida 8 belgidan iborat bo‘lsin va harf hamda raqamni o‘z ichiga olsin.';

/// Registration's new parts (owner decision, 2026-12-03): the password's
/// rules; and only for adults (owner decision, 2026-12-28): the required birth date.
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
    final app = LegalApp(tester);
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
    await app.pickBirthDate();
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
    await app.fillRegister(birthDate: false);
    await app.tap(find.byKey(const Key('register.birthDate')));
    expect(find.byKey(const Key('birthDate.sheet')), findsOneWidget);
    // Nothing chosen yet: the place the wheels start is not an answer.
    expect(find.text('2006-yil 1-yanvar'), findsNothing);
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.byKey(const Key('birthDate.sheet')), findsOneWidget, reason: '"Tayyor" waits for a wheel to turn');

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
    expect(app.registerBody(0), allOf(containsPair('birthDate', '1998-03-15'), containsPair('ageConfirmed', true)));
  });

  testWidgets('without a birth date: the field asks for it, nothing is sent', (tester) async {
    final app = await open(tester);
    await app.fillRegister(birthDate: false);
    await app.tickConsent();
    await app.tap(find.byKey(const Key('register.submit')));
    expect(find.text('Tug‘ilgan sanangizni kiriting.'), findsOneWidget);
    expect(app.h.backend.calls(P.register), 0);
    await app.pickBirthDate();
    expect(find.text('Tug‘ilgan sanangizni kiriting.'), findsNothing);
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.h.backend.calls(P.register), 1);
  });

  testWidgets('no date after today, no 31 February', (tester) async {
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    String value() => tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data!;

    await turn(tester, 'day', 30); // 31 January 2006
    expect(value(), '2006-yil 31-yanvar');
    await turn(tester, 'month', 1); // February 2006 has 28 days
    expect(value(), '2006-yil 28-fevral');
    // The day wheel has 28 days now: one more comes round to the 1st.
    await turn(tester, 'day', 1);
    expect(value(), '2006-yil 1-fevral');
    await turn(tester, 'day', -1);
    expect(value(), '2006-yil 28-fevral');

    await turn(tester, 'year', 20); // 2026
    await turn(tester, 'month', 10); // December 2026: after 3 December
    expect(value(), '2026-yil 3-dekabr');
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text('2026-yil 3-dekabr'), findsOneWidget);
  });

  test('"today" is the Tashkent day, whatever the phone\'s zone', () {
    // Worked out by hand: Tashkent is UTC+5 all year.
    expect(tashkentToday(DateTime.utc(2026, 12, 3, 18, 59)), DateTime(2026, 12, 3));
    expect(tashkentToday(DateTime.utc(2026, 12, 3, 19)), DateTime(2026, 12, 4));
    expect(tashkentToday(DateTime.utc(2026, 12, 31, 19, 30)), DateTime(2027));
  });

  testWidgets('the picker stops at the Tashkent day, not the phone\'s', (tester) async {
    // 19:30 UTC: still the 3rd in London, already the 4th in Tashkent.
    final app = LegalApp(tester, now: DateTime.utc(2026, 12, 3, 19, 30));
    await app.start(AtlasRoutes.register);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'year', 20); // 2026
    await turn(tester, 'month', 11); // dekabr
    await turn(tester, 'day', 9); // 10 → after today
    expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '2026-yil 4-dekabr');
  });

  test('18 or older, by the calendar (as the server judges it)', () {
    // Worked out by hand: the age goes up on the month and day of birth;
    // born on 29 February, 18 on 1 March in a year without one.
    for (final (birth, today, ok) in [
      (DateTime(2008, 12, 4), DateTime(2026, 12, 4), true),
      (DateTime(2008, 12, 5), DateTime(2026, 12, 4), false),
      (DateTime(2009, 1, 1), DateTime(2026, 12, 31), false),
      (DateTime(2008, 12, 31), DateTime(2026, 12, 31), true),
      (DateTime(1900), DateTime(2026, 12, 4), true),
      (DateTime(2010, 3, 1), DateTime(2028, 2, 29), false),
      (DateTime(2010, 2, 28), DateTime(2028, 2, 29), true),
      (DateTime(2008, 2, 29), DateTime(2026, 2, 28), false),
      (DateTime(2008, 2, 29), DateTime(2026, 3, 1), true),
    ]) {
      expect(oldEnough(birth, today), ok, reason: '$birth on $today');
    }
  });

  test('tooYoungToSend: a changed date is judged; the date the server holds is not', () {
    final today = DateTime(2026, 6, 1); // a phone clock set behind
    final held = DateTime(2008, 12, 8); // accepted on 8 December 2026
    expect(tooYoungToSend(null, today), isFalse);
    expect(tooYoungToSend(held, today), isTrue, reason: 'registration: nothing is held');
    expect(tooYoungToSend(held, today, accepted: held), isFalse);
    expect(tooYoungToSend(DateTime(2008, 12, 8, 23, 59), today, accepted: held), isFalse, reason: 'same day');
    expect(tooYoungToSend(DateTime(2008, 12, 9), today, accepted: held), isTrue);
    expect(tooYoungToSend(DateTime(2000, 1, 1), today, accepted: held), isFalse);
    expect(sameCalendarDay(null, null), isTrue);
    expect(sameCalendarDay(held, null), isFalse);
  });

  /// The form filled in by someone born on 4 December 2008: 18 tomorrow.
  Future<LegalApp> filledByAMinor(WidgetTester tester) async {
    final app = await open(tester); // 3 December 2026 in Tashkent
    await app.fillRegister(birthDate: false);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'year', 2); // 2008
    await turn(tester, 'month', 11); // dekabr
    await turn(tester, 'day', 3); // 4
    await app.tap(find.byKey(const Key('birthDate.done')));
    await app.tickConsent();
    return app;
  }

  testWidgets('a date of someone under 18: the form does not say which dates pass; it asks once', (tester) async {
    final app = await filledByAMinor(tester);
    expect(find.text('2008-yil 4-dekabr'), findsOneWidget);
    expect(find.text(_tooYoung), findsNothing, reason: 'picking a date tells nothing about the limit');

    // A slip of the wheel: "Bekor qilish" goes back to the form, nothing is held against the user.
    await app.tap(find.byKey(const Key('register.submit')));
    expect(find.text('Tug‘ilgan sanangiz: 2008-yil 4-dekabr.'), findsOneWidget);
    expect(find.text(_tooYoung), findsNothing);
    await app.tap(find.text('Bekor qilish'));
    expect(find.byKey(const Key('register.underAge')), findsNothing);
    expect(app.h.backend.calls(P.register), 0);

    // 3 December 2008: 18 today. No question, the account is made.
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'day', -1);
    await app.tap(find.byKey(const Key('birthDate.done')));
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.registerBody(0), containsPair('birthDate', '2008-12-03'));
  });

  testWidgets('confirmed under 18: nothing sent, the reason in view, and no other date is taken', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 568 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final app = await filledByAMinor(tester);
    app.container.read(featureSwitchesProvider.notifier).apply(const AppFeatures(smsSignIn: true));
    await app.settle();
    await app.tap(find.byKey(const Key('register.submit')));
    await app.tap(find.byKey(const Key('birthDate.confirm')));
    final notice = find.byKey(const Key('register.underAge'));
    expect(find.descendant(of: notice, matching: find.text(_tooYoung)), findsOneWidget);
    expect(tester.getRect(notice).top, greaterThanOrEqualTo(0), reason: 'scrolled back to it');
    expect(app.h.backend.calls(P.register), 0);

    // Nor is an account made with a phone number instead.
    await app.tap(find.byKey(const Key('register.phone')));
    expect(app.location, AtlasRoutes.register);

    // The date cannot be changed to an older one, nor the form sent.
    await app.tap(find.byKey(const Key('register.birthDate')));
    expect(find.byKey(const Key('birthDate.sheet')), findsNothing);
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.h.backend.calls(P.register), 0);
  });

  testWidgets('24 hours later the form opens again: on coming back to the app, and on opening the screen', (
    tester,
  ) async {
    final notice = find.byKey(const Key('register.underAge'));
    void background() {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    void foreground() {
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    Future<void> refuse(LegalApp app) async {
      await app.tap(find.byKey(const Key('register.submit')));
      await app.tap(find.byKey(const Key('birthDate.confirm')));
      expect(notice, findsOneWidget);
    }

    final app = await filledByAMinor(tester);
    await refuse(app);
    app.now = app.now.add(const Duration(hours: 23, minutes: 59));
    background();
    foreground();
    await app.settle();
    expect(notice, findsOneWidget);
    app.now = app.now.add(const Duration(minutes: 1));
    background();
    foreground();
    await app.settle();
    expect(notice, findsNothing);

    // Again, and this time the app stays in front: 18 since the day before,
    // so a date one day later is picked first.
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'day', 1); // 5 December 2008
    await app.tap(find.byKey(const Key('birthDate.done')));
    await refuse(app);
    app.router.go(AtlasRoutes.login);
    await app.settle();
    app.now = app.now.add(const Duration(hours: 24));
    app.router.go(AtlasRoutes.register);
    await app.settle();
    expect(notice, findsNothing);
    await app.tap(find.byKey(const Key('register.birthDate')));
    expect(find.byKey(const Key('birthDate.sheet')), findsOneWidget);
  });

  testWidgets('day and month wheels loop: before the 1st comes the 31st, before yanvar dekabr', (tester) async {
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'day', -1);
    await turn(tester, 'month', -1);
    expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '2006-yil 31-dekabr');
  });

  testWidgets('with a screen reader: each wheel is named and steps up and down', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    String value() => tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data!;

    final month = find.semantics.byLabel('Oy');
    expect(month, findsOne);
    // Read out as "Oy, yanvar".
    expect(tester.getSemantics(find.byKey(const Key('birthDate.month'))).value, 'yanvar');
    tester.semantics.performAction(month, SemanticsAction.increase);
    await app.settle();
    expect(value(), '2006-yil 1-fevral');
    tester.semantics.performAction(find.semantics.byLabel('Yil'), SemanticsAction.decrease);
    await app.settle();
    expect(value(), '2005-yil 1-fevral');
    tester.semantics.performAction(find.semantics.byLabel('Kun'), SemanticsAction.decrease);
    await app.settle();
    expect(value(), '2005-yil 28-fevral', reason: 'the day wheel loops');

    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text('2005-yil 28-fevral'), findsOneWidget);
    expect(find.semantics.byLabel('Tug‘ilgan sana'), findsOne);
    semantics.dispose();
  });

  testWidgets('with a screen reader: the documents open from their links in the consent sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await open(tester);
    await tester.ensureVisible(find.byKey(const Key('register.consent')));
    await app.settle();
    tester.semantics.performAction(find.semantics.byLabel('Maxfiylik siyosatiga'), SemanticsAction.tap);
    await app.settle();
    expect(find.text('Maxfiylik siyosati: asosiy qoida'), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('the password keyboard\'s "next" skips the eye; the password ends the typing', (tester) async {
    await open(tester);
    final eye = tester.widget<IconButton>(
      find.ancestor(of: find.byTooltip('Parolni ko‘rsatish'), matching: find.byType(IconButton)).first,
    );
    expect(eye.focusNode?.skipTraversal, isTrue);
    final field = tester.widget<EditableText>(
      find.descendant(of: find.byKey(const Key('register.password')), matching: find.byType(EditableText)),
    );
    expect(field.textInputAction, TextInputAction.done, reason: 'the next field is a picker, not a keyboard');
  });

  group('reduced motion', () {
    setUp(() {
      final dispatcher = TestWidgetsFlutterBinding.instance.platformDispatcher;
      dispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(dispatcher.clearAccessibilityFeaturesTestValue);
    });

    testWidgets('a wheel stepped by a screen reader jumps to the next row in one frame', (tester) async {
      final semantics = tester.ensureSemantics();
      final app = await open(tester);
      await app.tap(find.byKey(const Key('register.birthDate')));
      tester.semantics.performAction(find.semantics.byLabel('Oy'), SemanticsAction.increase);
      await tester.pump();
      expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '2006-yil 1-fevral');
      semantics.dispose();
    });

    testWidgets('a password rule is ticked in the frame it is met', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(const Key('register.password')), 'abcdefgh');
      await tester.pump();
      final rule = find.bySemanticsLabel('Kamida 8 ta belgi: bajarildi');
      final circle = tester.widget<DecoratedBox>(find.descendant(of: rule, matching: find.byType(DecoratedBox)).first);
      expect((circle.decoration as BoxDecoration).color, AtlasColors.success);
    });

    testWidgets('a missing birth date: the page is at the field in one frame', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 480 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final app = await open(tester);
      await app.fillRegister(birthDate: false);
      await app.tickConsent();
      await tester.ensureVisible(find.byKey(const Key('register.submit')));
      await app.settle();
      final field = find.byKey(const Key('register.birthDate'));
      expect(tester.getRect(field).top, lessThan(0), reason: 'the field is above the screen before the tap');
      await tester.tap(find.byKey(const Key('register.submit')));
      await tester.pump();
      await tester.pump();
      expect(tester.getRect(field).top, greaterThanOrEqualTo(0));
      expect(app.h.backend.calls(P.register), 0);
    });
  });
}
