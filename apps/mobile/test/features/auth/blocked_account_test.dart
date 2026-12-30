import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/core/widgets/form_scaffold.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_code_screen.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/sign_in_app.dart' show settle, tap;

const _support = '/api/v1/app/support';
const _wrong = 'Kod noto‘g‘ri. Yana 4 marta urinib ko‘rishingiz mumkin.';
const _blockedText = 'Hisobingiz bloklangan. Savollar bo‘lsa, qo‘llab-quvvatlash xizmatiga yozing.';

Map<String, Object?> _contacts({String? email, String? telegram, String? faqUrl}) => {
  'email': email,
  'telegram': telegram,
  'faqUrl': faqUrl,
};

final _allContacts = _contacts(
  email: 'support@lookly.uz',
  telegram: 'lookly_uz',
  faqUrl: 'https://lookly.uz/#savollar',
);

/// A blocked account (docs/plan/B8.md, D5): the sign-in screen says so and
/// shows how to reach support, both when sign-in is refused and when the
/// session is ended.
void main() {
  setUpAll(loadAppFonts);

  /// The real app on a fake backend, on the sign-in screen unless
  /// [signedIn]. [before] scripts the backend before the stored session is
  /// restored; links "open" into the returned list.
  Future<(SessionHarness, List<Uri>)> pumpSignIn(
    WidgetTester tester, {
    SessionTokens? stored,
    void Function(SessionHarness h)? before,
    FutureOr<FakeReply> Function()? support,
    bool signedIn = false,
  }) async {
    final h = SessionHarness(stored: stored);
    h.backend.script(P.emailCode, [JsonReply(200, emailCodeJson('ali@test.local'))]);
    before?.call(h);
    h.backend.handlers[_support] = (_) => (support ?? () => JsonReply(200, _allContacts))();
    final opened = <Uri>[];
    final container = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          return true;
        }),
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle(tester);
    if (!signedIn) {
      expect(container.read(routerProvider).routerDelegate.currentConfiguration.uri.path, AtlasRoutes.emailSignIn);
    }
    return (h, opened);
  }

  Future<void> signIn(WidgetTester tester) async {
    await tester.enterText(find.byKey(const Key('email.address')), 'ali@test.local');
    await tap(tester, find.byKey(const Key('email.submit')));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.byType(SignInCodeScreen), findsOneWidget);
    await tester.enterText(find.byKey(const Key('code.field')), '275093');
    await settle(tester);
  }

  Color noticeColor(WidgetTester tester) {
    final notice = find.ancestor(of: find.text(_blockedText), matching: find.byType(AuthNotice));
    final box = find.descendant(of: notice, matching: find.byType(Container)).first;
    return (tester.widget<Container>(box).decoration! as BoxDecoration).color!;
  }

  testWidgets('sign-in refused as blocked: the text and every contact; a contact opens', (tester) async {
    final (h, opened) = await pumpSignIn(tester);
    expect(h.backend.calls(_support), 0, reason: 'nobody asked for support yet');
    h.backend.script(P.emailVerify, [JsonReply(403, errorBody('ACCOUNT_BLOCKED', error: 'Hisobingiz bloklangan'))]);

    final semantics = tester.ensureSemantics();
    await signIn(tester);

    expect(find.text(_blockedText), findsOneWidget);
    expect(noticeColor(tester), AtlasColors.errorSoft, reason: 'the sign-in failed');
    // The message is announced; the contacts are buttons with their names.
    expect(tester.getSemantics(find.text(_blockedText)), isSemantics(isLiveRegion: true));
    expect(
      tester.getSemantics(find.byKey(const Key('code.support.telegram'))),
      isSemantics(isLiveRegion: false, isButton: true, label: 'Telegram orqali yozish'),
    );
    semantics.dispose();
    expect(h.backend.calls(_support), 1);
    expect(find.text('Telegram orqali yozish'), findsOneWidget);
    expect(find.text('Email orqali yozish'), findsOneWidget);
    expect(find.text('Ko‘p so‘raladigan savollar'), findsOneWidget);
    expect(h.kv.stored, isNull, reason: 'no session left on the phone');

    await tap(tester, find.byKey(const Key('code.support.telegram')));
    await tap(tester, find.byKey(const Key('code.support.email')));
    await tap(tester, find.byKey(const Key('code.support.faq')));
    expect(opened, [
      Uri.parse('https://t.me/lookly_uz'),
      Uri.parse('mailto:support@lookly.uz'),
      Uri.parse('https://lookly.uz/#savollar'),
    ]);
  });

  testWidgets('a block found at startup: sign-in with the text and the contacts set', (tester) async {
    final (h, _) = await pumpSignIn(
      tester,
      stored: pair(1, accessTtl: Duration.zero),
      before: (h) => h.backend.script(P.refresh, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]),
      support: () => JsonReply(200, _contacts(telegram: 'lookly_uz')),
    );
    expect(find.text(_blockedText), findsOneWidget);
    expect(noticeColor(tester), AtlasColors.warningSoft, reason: 'information: the session ended');
    expect(find.byKey(const Key('email.support.telegram')), findsOneWidget);
    expect(find.byKey(const Key('email.support.email')), findsNothing, reason: 'a way not set is not shown');
    expect(find.byKey(const Key('email.support.faq')), findsNothing);
    expect(h.kv.stored, isNull, reason: 'no session left on the phone');
    expect(h.backend.calls(P.logout), 0);
    // The splash's startup wait runs out (its timer outlives a quick answer).
    await tester.pump(h.startupWait);
  });

  testWidgets('a block found by a request of the session: back on sign-in with the text and the contacts', (
    tester,
  ) async {
    final (h, _) = await pumpSignIn(
      tester,
      stored: pair(1),
      before: (h) => h.backend.script(P.me, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]),
      signedIn: true,
    );
    // The Home screen opened with the session; the next request finds the block.
    final result = await tester.runAsync(h.tryMe);
    expect(result, isA<SessionEndedFailure>());
    await settle(tester);
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text(_blockedText), findsOneWidget);
    expect(find.byKey(const Key('email.support.telegram')), findsOneWidget);
    expect(h.kv.stored, isNull, reason: 'no session left on the phone');
  });

  testWidgets('contacts that cannot be read: the text and a retry that brings them', (tester) async {
    var failing = true;
    final (h, _) = await pumpSignIn(
      tester,
      support: () => failing ? JsonReply(404, errorBody('NOT_FOUND')) : JsonReply(200, _allContacts),
    );
    h.backend.script(P.emailVerify, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
    await signIn(tester);
    expect(find.text(_blockedText), findsOneWidget);
    expect(find.byKey(const Key('code.support.telegram')), findsNothing);
    expect(find.text('Aloqa ma’lumotlarini yuklab bo‘lmadi. Qayta urinish'), findsOneWidget);

    failing = false;
    await tap(tester, find.byKey(const Key('code.support.retry')));
    expect(find.byKey(const Key('code.support.retry')), findsNothing);
    expect(find.byKey(const Key('code.support.telegram')), findsOneWidget);
    expect(find.text(_blockedText), findsOneWidget);
  });

  testWidgets('no contact set: the text alone, no empty links', (tester) async {
    final (h, _) = await pumpSignIn(tester, support: () => JsonReply(200, _contacts()));
    h.backend.script(P.emailVerify, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
    await signIn(tester);
    expect(find.text(_blockedText), findsOneWidget);
    expect(h.backend.calls(_support), 1);
    for (final name in ['telegram', 'email', 'faq', 'retry']) {
      expect(find.byKey(Key('code.support.$name')), findsNothing, reason: name);
    }
  });

  testWidgets('another sign-in failure: no contacts, nothing asked for', (tester) async {
    final (h, _) = await pumpSignIn(tester);
    h.backend.script(P.emailVerify, [JsonReply(400, errorBody('EMAIL_CODE_INVALID', error: _wrong))]);
    await signIn(tester);
    expect(find.text(_wrong), findsOneWidget);
    expect(find.byKey(const Key('code.support.telegram')), findsNothing);
    expect(h.backend.calls(_support), 0);
  });

  testWidgets('a wrong code after the block: the new failure, the contacts go', (tester) async {
    final (h, _) = await pumpSignIn(tester);
    h.backend.script(P.emailVerify, [
      JsonReply(403, errorBody('ACCOUNT_BLOCKED')),
      JsonReply(400, errorBody('EMAIL_CODE_INVALID', error: _wrong)),
    ]);
    await signIn(tester);
    expect(find.byKey(const Key('code.support.telegram')), findsOneWidget);
    await tester.enterText(find.byKey(const Key('code.field')), '275094');
    await settle(tester);
    expect(find.text(_wrong), findsOneWidget);
    expect(find.text(_blockedText), findsNothing);
    expect(find.byKey(const Key('code.support.telegram')), findsNothing);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the notice and its links fit, targets ≥ 48 pt, sign-in reachable', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = const FakeViewPadding(top: 20 * 3);
      tester.view.viewPadding = const FakeViewPadding(top: 20 * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final (h, _) = await pumpSignIn(tester);
      h.backend.script(P.emailVerify, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
      await signIn(tester);
      expect(tester.takeException(), isNull);
      expect(find.text(_blockedText), findsOneWidget);
      for (final key in ['code.support.telegram', 'code.support.email', 'code.support.faq', 'code.field']) {
        final f = find.byKey(Key(key));
        await tester.ensureVisible(f);
        await tester.pump();
        final size = tester.getSize(f);
        expect(size.height, greaterThanOrEqualTo(48), reason: key);
        expect(size.width, greaterThanOrEqualTo(48), reason: key);
        final r = tester.getRect(f);
        expect(r.right, lessThanOrEqualTo(320), reason: '$key inside the screen');
        expect(r.bottom, lessThanOrEqualTo(568), reason: '$key above the bottom edge');
      }
    });
  }
}
