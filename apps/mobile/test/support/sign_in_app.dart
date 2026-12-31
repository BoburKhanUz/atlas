import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/contact_code/contact_code_flow.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:flutter/services.dart' show SystemChannels;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fake_http.dart';
import 'fake_session.dart';

/// GET /api/v1/app/version.
const versionPath = '/api/v1/app/version';

/// GET /api/v1/app/support.
const supportPath = '/api/v1/app/support';

/// Lets the requests and rebuilds that are under way finish.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 20));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
  }
}

/// Brings [f] on screen, taps it and lets what it started finish.
Future<void> tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

Finder _key(String k) => find.byKey(Key(k));

/// A `PhoneCodeResponse`: a code on its way to +998 90 123 45 67.
Map<String, Object?> phoneCodeJson({int resendAfterSeconds = 60}) => {
  'phone': '+998901234567',
  'expiresInSeconds': 300,
  'resendAfterSeconds': resendAfterSeconds,
};

/// A `TelegramSignInStart`: attempt [n], its link in the bot.
Map<String, Object?> telegramStartJson([int n = 1]) => {
  'attemptId': 'attempt-id-$n',
  'secret': 'attempt-secret-$n',
  'url': 'https://t.me/lookly_bot?start=attempt-id-$n',
  'expiresInSeconds': 900,
};

/// The version answer with these ways to sign in.
Map<String, Object?> versionJson({
  bool smsOn = true,
  bool? emailOn = true,
  bool? telegramOn,
  bool? noticesOn,
  bool? demoOn,
}) => {
  'minimumVersion': null,
  'features': {
    'stylist': true,
    'colorProfile': true,
    'smsSignIn': smsOn,
    'emailSignIn': ?emailOn,
    'telegramSignIn': ?telegramOn,
    'telegramNotifications': ?noticesOn,
    'demoSignIn': ?demoOn,
  },
};

/// The real app on a fake backend, with the real start check (GET
/// /api/v1/app/version). Signed out, it opens on the number while SMS sign-in
/// is on, otherwise on the address (docs/plan/AU-one-sign-in.md).
class SignInApp {
  SignInApp(this.tester, {SessionTokens? stored}) : h = SessionHarness(stored: stored);

  final WidgetTester tester;
  final SessionHarness h;
  late final ProviderContainer container;
  DateTime clock = DateTime.utc(2026, 12, 8, 10);
  final opened = <Uri>[];

  /// Whether the phone can open a link (Telegram or a browser).
  bool linksOpen = true;

  /// Starts the app. [version] replaces the version answer; [expectAt] is
  /// where the app should land (by default the first screen of the ways
  /// that are on).
  Future<void> start({
    bool smsOn = true,
    bool? emailOn = true,
    bool? telegramOn,
    bool? demoOn,
    bool? consentRequired = false,
    FakeReply? version,
    String? expectAt,
  }) async {
    h.backend.script(versionPath, [
      version ?? JsonReply(200, versionJson(smsOn: smsOn, emailOn: emailOn, telegramOn: telegramOn, demoOn: demoOn)),
    ]);
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h, realUpdateCheck: true, consentRequired: consentRequired),
        contactCodeClockProvider.overrideWithValue(() => clock),
        featureSwitchesClockProvider.overrideWithValue(() => clock),
        linkLauncherProvider.overrideWithValue((link) async {
          opened.add(link);
          return linksOpen;
        }),
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle(tester);
    expect(path, expectAt ?? (smsOn ? AtlasRoutes.phoneSignIn : AtlasRoutes.emailSignIn));
  }

  String get path => container.read(routerProvider).routerDelegate.currentConfiguration.uri.path;

  /// Taps [f] and lets the page transition finish.
  Future<void> tapAndGo(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await transition();
  }

  /// Lets a page transition (and the requests around it) finish.
  Future<void> transition() async {
    await settle(tester);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
  }

  /// The first step of [channel], from wherever the sign-in is.
  Future<void> open(ContactChannel channel) async {
    final (route, link) = switch (channel) {
      ContactChannel.phone => (AtlasRoutes.phoneSignIn, 'email.toPhone'),
      ContactChannel.email => (AtlasRoutes.emailSignIn, 'phone.toEmail'),
    };
    if (path != route) await tapAndGo(_key(link));
    expect(path, route);
  }

  /// Records the app asking the system to close it (system back on the
  /// first screen).
  List<String> recordSystemCalls() {
    final calls = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call.method);
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    return calls;
  }

  /// Asks for a code to +998 90 123 45 67 or ali@test.local, answered with
  /// [reply] (sent, by default).
  Future<void> askCode(ContactChannel channel, {FakeReply? reply}) async {
    await open(channel);
    switch (channel) {
      case ContactChannel.phone:
        h.backend.script(P.phoneCode, [reply ?? JsonReply(200, phoneCodeJson())]);
        await tester.enterText(_key('phone.number'), '90 123 45 67');
      case ContactChannel.email:
        h.backend.script(P.emailCode, [reply ?? JsonReply(200, emailCodeJson('ali@test.local'))]);
        await tester.enterText(_key('email.address'), 'ali@test.local');
    }
    await tapAndGo(_key('${channel.name}.submit'));
  }

  /// Types [code] on the code step, which sends it, answered with [reply];
  /// still typed after a failure, it is sent again with the button.
  Future<void> submitCode(ContactChannel channel, String code, FakeReply reply) async {
    h.backend.script(
      switch (channel) {
        ContactChannel.phone => P.phoneVerify,
        ContactChannel.email => P.emailVerify,
      },
      [reply],
    );
    await enterCode(code);
  }

  Future<void> enterCode(String code) async {
    final typed = tester.widget<TextField>(_key('code.field')).controller!.text;
    if (typed == code) return tapAndGo(_key('code.submit'));
    await tester.enterText(_key('code.field'), code);
    await transition();
  }
}
