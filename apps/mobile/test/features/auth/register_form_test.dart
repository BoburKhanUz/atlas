import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/profile/birth_date_rules.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/features/auth/domain/auth_validators.dart';
import 'package:atlas_mobile/features/auth/presentation/register_controller.dart';
import 'package:atlas_mobile/features/auth/providers.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction, SemanticsAction;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/birth_date_wheels.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../legal/legal_test.dart' show LegalApp;

/// A registration notifier that answers every submit with "under 13", as
/// the real one does for such a date: the screen acts on that answer.
class _UnderThirteen extends RegisterController {
  int submits = 0;

  @override
  Future<RegisterSubmit> submit({
    required String email,
    required String password,
    DateTime? birthDate,
    VoidCallback? onGoingAhead,
  }) async {
    submits++;
    return RegisterSubmit.tooYoung;
  }
}

const _tooYoung = 'Lookly’dan 13 yoshdan boshlab foydalanish mumkin.';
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
    final app = LegalApp(
      tester,
      overrides: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 4))],
    );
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
    final app = LegalApp(
      tester,
      overrides: [birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 3, 19, 30))],
    );
    await app.start(AtlasRoutes.register);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'year', 20); // 2026
    await turn(tester, 'month', 11); // dekabr
    await turn(tester, 'day', 9); // 10 → after today
    expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '2026-yil 4-dekabr');
  });

  test('13 or older, by the calendar (as the server judges it)', () {
    // Worked out by hand: the age goes up on the month and day of birth;
    // born on 29 February, 13 on 1 March in a year without one.
    for (final (birth, today, ok) in [
      (DateTime(2013, 12, 4), DateTime(2026, 12, 4), true),
      (DateTime(2013, 12, 5), DateTime(2026, 12, 4), false),
      (DateTime(2014, 1, 1), DateTime(2026, 12, 31), false),
      (DateTime(2013, 12, 31), DateTime(2026, 12, 31), true),
      (DateTime(1900), DateTime(2026, 12, 4), true),
      (DateTime(2015, 3, 1), DateTime(2028, 2, 29), false),
      (DateTime(2015, 2, 28), DateTime(2028, 2, 29), true),
      (DateTime(2016, 2, 29), DateTime(2029, 2, 28), false),
      (DateTime(2016, 2, 29), DateTime(2029, 3, 1), true),
    ]) {
      expect(oldEnough(birth, today), ok, reason: '$birth on $today');
    }
  });

  test('tooYoungToSend: a changed date is judged; the date the server holds is not', () {
    final today = DateTime(2026, 6, 1); // a phone clock set behind
    final held = DateTime(2013, 12, 8); // accepted on 8 December 2026
    expect(tooYoungToSend(null, today), isFalse);
    expect(tooYoungToSend(held, today), isTrue, reason: 'registration: nothing is held');
    expect(tooYoungToSend(held, today, accepted: held), isFalse);
    expect(tooYoungToSend(DateTime(2013, 12, 8, 23, 59), today, accepted: held), isFalse, reason: 'same day');
    expect(tooYoungToSend(DateTime(2013, 12, 9), today, accepted: held), isTrue);
    expect(tooYoungToSend(DateTime(2000, 1, 1), today, accepted: held), isFalse);
    expect(sameCalendarDay(null, null), isTrue);
    expect(sameCalendarDay(held, null), isFalse);
  });

  testWidgets('a date of someone under 13: said under the field, and no account is asked for', (tester) async {
    final app = await open(tester); // 3 December 2026 in Tashkent
    await app.fillRegister();
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'year', 7); // 2013
    await turn(tester, 'month', 11); // dekabr
    await turn(tester, 'day', 3); // 4: 13 tomorrow
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text('2013-yil 4-dekabr'), findsOneWidget);
    // The hint is gone with a date, not just hidden (its space would sit
    // beside the clear button).
    expect(find.text('Tug‘ilgan sanani tanlang'), findsNothing);
    expect(find.text(_tooYoung), findsOneWidget);
    expect(
      find.text('Boshqalarga ko‘rinmaydi.'),
      findsNothing,
      reason: 'the message replaces the line under the field',
    );

    await app.tickConsent();
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.h.backend.calls(P.register), 0);

    // 3 December 2013: 13 today. The message goes and the account is asked for.
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'day', -1);
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(find.text(_tooYoung), findsNothing);
    await app.tap(find.byKey(const Key('register.submit')));
    expect(app.registerBody(0), containsPair('birthDate', '2013-12-03'));
  });

  testWidgets('with a screen reader: the field says the date is too young', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'year', 10); // 2016: ten
    await app.tap(find.byKey(const Key('birthDate.done')));
    expect(tester.getSemantics(find.byKey(const Key('register.birthDate'))).hint, _tooYoung);
    semantics.dispose();
  });

  testWidgets('day and month wheels loop: before the 1st comes the 31st, before yanvar dekabr', (tester) async {
    final app = await open(tester);
    await app.tap(find.byKey(const Key('register.birthDate')));
    await turn(tester, 'day', -1);
    await turn(tester, 'month', -1);
    expect(tester.widget<Text>(find.byKey(const Key('birthDate.value'))).data, '2006-yil 31-dekabr');
  });

  testWidgets('with a screen reader: each wheel is named and steps up and down; a date can be cleared', (tester) async {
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
    // The cross is not a separate item: the field offers "remove" itself.
    final field = find.semantics.byLabel('Tug‘ilgan sana (ixtiyoriy)');
    tester.semantics.performAction(
      field,
      SemanticsAction.customAction,
      args: CustomSemanticsAction.getIdentifier(const CustomSemanticsAction(label: 'Sanani olib tashlash')),
    );
    await app.settle();
    expect(find.text('2005-yil 28-fevral'), findsNothing);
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

    testWidgets('a too young birth date: the page is at the field in one frame', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 480 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final app = await open(tester);
      await app.fillRegister();
      await app.tap(find.byKey(const Key('register.birthDate')));
      await turn(tester, 'year', 7); // 2013
      await turn(tester, 'month', 11); // dekabr
      await turn(tester, 'day', 3); // 4: 13 tomorrow
      await app.tap(find.byKey(const Key('birthDate.done')));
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

    testWidgets('the notifier says under 13: the screen asked it, and brings the date field into view', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 480 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final register = _UnderThirteen();
      final app = LegalApp(tester, overrides: [registerControllerProvider.overrideWith(() => register)]);
      await app.start(AtlasRoutes.register);
      await app.fillRegister();
      await app.tickConsent();
      await tester.ensureVisible(find.byKey(const Key('register.submit')));
      await app.settle();
      final field = find.byKey(const Key('register.birthDate'));
      expect(tester.getRect(field).top, lessThan(0), reason: 'the field is above the screen before the tap');
      await tester.tap(find.byKey(const Key('register.submit')));
      await tester.pump();
      await tester.pump();
      expect(register.submits, 1, reason: 'the notifier decides, not the screen');
      expect(tester.getRect(field).top, greaterThanOrEqualTo(0));
      expect(find.text(_tooYoung), findsNothing, reason: 'the field says it only for a date it holds');
      expect(app.h.backend.calls(P.register), 0);
    });
  });
}
