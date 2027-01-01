// What the user sees of Premium (B11): the paywall, the profile's entry and
// the refusals that offer the paywall, with the owner's payments switch off
// (nothing new) and on.
import 'dart:async';

import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/subscription/providers.dart';
import 'package:atlas_mobile/core/subscription/subscription_controller.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/premium/data/store_billing.dart';
import 'package:atlas_mobile/features/premium/presentation/paywall_screen.dart';
import 'package:atlas_mobile/features/premium/presentation/premium_purchase_controller.dart';
import 'package:atlas_mobile/features/premium/providers.dart';
import 'package:atlas_mobile/features/profile/presentation/color_profile_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/premium_fixtures.dart';
import '../outfits/outfit_detail_screen_test.dart' show DetailApp;
import '../profile/profile_screens_test.dart' show ProfileApp;
import '../wardrobe/app_harness.dart';
import '../wardrobe/wardrobe_fixtures.dart' show accepted, pageJson, photo;
import '../wardrobe/wardrobe_stats_test.dart' show statsJson;

Finder _key(String k) => find.byKey(Key(k));

/// The app on the profile with Premium as [subscription] (by default the
/// payments switch off).
Future<ProfileApp> _open(
  WidgetTester tester, {
  Map<String, Object?>? subscription,
  String at = AtlasRoutes.profile,
  StorePlatform? platform = StorePlatform.googlePlay,
  bool colorProfile = true,
}) async {
  final app = ProfileApp(tester, colorProfile: colorProfile);
  app.h.backend.script(P.subscription, [JsonReply(200, subscription ?? subscriptionJson())]);
  app.h.billing.platform = platform;
  await app.start(at: at, overrides: [premiumClockProvider.overrideWithValue(() => DateTime.utc(2026, 10, 5, 10))]);
  await tester.pump(const Duration(seconds: 1));
  await app.settle();
  return app;
}

Future<ProfileApp> _paywall(WidgetTester tester, {Map<String, Object?>? subscription, StorePlatform? platform}) =>
    _open(
      tester,
      subscription: subscription ?? subscriptionJson(payments: true),
      at: AtlasRoutes.premium,
      platform: platform ?? StorePlatform.googlePlay,
    );

/// Scrolls the paywall until [f] shows, down or back up.
Future<void> _scrollTo(WidgetTester tester, Finder f) async {
  final list = find.descendant(of: find.byType(PaywallScreen), matching: find.byType(Scrollable)).first;
  if (f.evaluate().isEmpty) {
    await tester.drag(list, const Offset(0, 3000));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.scrollUntilVisible(f, 150, scrollable: list);
  }
  await tester.ensureVisible(f);
  await tester.pump(const Duration(milliseconds: 500));
}

Future<void> _tap(ProfileApp app, Finder f) async {
  await _scrollTo(app.tester, f);
  await app.tap(f);
}

String _outcome(WidgetTester tester) => tester
    .widgetList<Text>(find.descendant(of: _key('paywall.outcome'), matching: find.byType(Text)))
    .map((t) => t.data)
    .join(' ');

void main() {
  group('the payments switch off: nothing new', () {
    testWidgets('no Premium on the profile; the paywall says it is not on sale', (tester) async {
      final app = await _open(tester);
      expect(_key('profile.premium'), findsNothing);
      expect(find.textContaining('Premium'), findsNothing);
      unawaited(app.router.push(AtlasRoutes.premium));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(_key('paywall.notOnSale'), findsOneWidget);
      expect(_key('paywall.buy'), findsNothing);
      expect(_key('paywall.trial'), findsNothing);
      expect(app.h.billing.calls, isEmpty);
    });

    testWidgets('a Premium-only section: the message alone, no way to the paywall', (tester) async {
      final app = ProfileApp(tester);
      app.h.backend.script(P.colorProfile, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
      await app.start(at: AtlasRoutes.profileColor);
      expect(find.byType(PremiumStateView), findsOneWidget);
      expect(_key('premium.offer.tap'), findsNothing);
      expect(find.byType(LooklyPillButton), findsNothing);
    });
  });

  group('the paywall to a free user', () {
    testWidgets('what Premium gives, from the server; the store\'s prices; the trial; restore', (tester) async {
      final app = await _paywall(tester);
      expect(find.text('7 kun bepul,\nkeyin o‘zingiz qaror qilasiz'), findsOneWidget);
      for (final k in ['colorProfile', 'wardrobeInsights', 'unlimitedWardrobe']) {
        expect(_key('paywall.feature.$k'), findsOneWidget, reason: k);
      }
      expect(_key('paywall.feature.calendar'), findsNothing, reason: 'not Premium-only on this server');
      expect(find.text('Bepulda 10 tagacha kiyim'), findsOneWidget);
      expect(find.text('Kuniga 50 ta stilist xabari'), findsOneWidget);
      expect(find.text('Bepulda 10 ta'), findsWidgets);
      expect(find.textContaining('tarif'), findsNothing, reason: 'GLOSSARY: Bepul, Obuna; never tarif');
      expect(_key('paywall.limit.colorAnalysis'), findsNothing, reason: 'the same on both plans');
      expect(_key('paywall.state'), findsNothing);

      await _scrollTo(tester, _key('paywall.plan.monthly'));
      expect(find.text('49 000 so‘m'), findsOneWidget);
      expect(find.text('har oy'), findsOneWidget);
      expect(find.text('399 000 so‘m'), findsOneWidget);
      expect(find.text('har yil'), findsOneWidget);
      expect(tester.getSemantics(_key('paywall.plan.yearly')), isSemantics(isSelected: true, isButton: true));
      expect(tester.getSemantics(_key('paywall.plan.monthly')), isSemantics(isSelected: false));

      await _scrollTo(tester, _key('paywall.trial'));
      expect(find.text('7 kun bepul sinab ko‘rish'), findsOneWidget);
      await _scrollTo(tester, _key('paywall.finePrint'));
      expect(find.textContaining('Google Play'), findsWidgets);
      expect(find.textContaining('App Store'), findsNothing);
      expect(find.textContaining('http'), findsNothing, reason: 'never a website link');
      expect(find.textContaining('Click'), findsNothing);
      expect(find.textContaining('Payme'), findsNothing);
      expect(_key('paywall.restore'), findsOneWidget);
      expect(_key('paywall.terms'), findsOneWidget);
      expect(app.h.billing.calls, containsAll(['available', 'offers']));
    });

    testWidgets('as the app ships, the colour profile off: Premium does not promise it', (tester) async {
      await _open(tester, subscription: subscriptionJson(payments: true), at: AtlasRoutes.premium, colorProfile: false);
      expect(_key('paywall.feature.wardrobeInsights'), findsOneWidget);
      expect(_key('paywall.feature.colorProfile'), findsNothing);
      expect(_key('paywall.limit.colorAnalysis'), findsNothing);
      expect(find.textContaining('rang profil'), findsNothing);
      expect(find.textContaining('Rang profil'), findsNothing);
    });

    testWidgets('buying the chosen plan: Premium on, said aloud, the state shown', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.googlePurchase, [JsonReply(200, premiumJson())]);
      await _tap(app, _key('paywall.plan.monthly'));
      await _tap(app, _key('paywall.buy'));
      expect(app.h.billing.calls, contains('buy:monthly:$storeToken'));
      app.h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await app.settle();
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'Premium yoqildi. Rahmat!');
      final live = find.ancestor(of: _key('paywall.outcome'), matching: find.byType(Semantics));
      expect(tester.widgetList<Semantics>(live).any((s) => s.properties.liveRegion ?? false), isTrue);
      expect(_key('paywall.buy'), findsNothing, reason: 'nothing left to buy');
      expect(_key('paywall.trial'), findsNothing);
      await _scrollTo(tester, _key('paywall.state'));
      expect(find.text('Premium 5-noyabrgacha faol'), findsOneWidget);
    });

    testWidgets('pending, cancelled: said, and the button works again', (tester) async {
      final app = await _paywall(tester);
      await _tap(app, _key('paywall.buy'));
      app.h.billing.send([storePurchase(StorePurchaseStatus.pending, token: null)]);
      await app.settle();
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'To‘lov kutilmoqda. U tasdiqlangach Premium yoqiladi.');
      await _tap(app, _key('paywall.buy'));
      expect(app.h.billing.calls.where((c) => c.startsWith('buy:')), hasLength(2));
      app.h.billing.send([storePurchase(StorePurchaseStatus.cancelled, token: null)]);
      await app.settle();
      expect(_outcome(tester), 'Xarid bekor qilindi.');
    });

    testWidgets('the server refuses: its reason in plain words', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.googlePurchase, [JsonReply(409, errorBody('PURCHASE_IN_USE', error: 'Backend matni'))]);
      await _tap(app, _key('paywall.buy'));
      app.h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await app.settle();
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), isNot(contains('Backend matni')));
      expect(_outcome(tester), isNotEmpty);
      expect(_key('paywall.resend'), findsNothing);
    });

    testWidgets('a purchase the server did not get: "Qayta yuborish" sends it again', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.googlePurchase, [
        JsonReply(503, errorBody('PAYMENT_UNAVAILABLE')),
        JsonReply(200, premiumJson()),
      ]);
      await _tap(app, _key('paywall.buy'));
      app.h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await app.settle();
      await _scrollTo(tester, _key('paywall.resend'));
      expect(_outcome(tester), startsWith('Xarid qilindi, lekin uni hali tasdiqlab bo‘lmadi'));
      await _tap(app, _key('paywall.resend'));
      expect(app.h.backend.calls(P.googlePurchase), 2);
      expect(_outcome(tester), 'Premium yoqildi. Rahmat!');
    });

    testWidgets('the trial: started; or refused as already used', (tester) async {
      final app = await _paywall(tester);
      app.h.backend
        ..script(P.trial, [JsonReply(409, errorBody('TRIAL_ALREADY_USED'))])
        ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true, trialAvailable: false))]);
      await _tap(app, _key('paywall.trial'));
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'Bepul sinov muddatidan avval foydalangansiz.');
      expect(_key('paywall.trial'), findsNothing, reason: 'the entitlement read again has no trial');
    });

    testWidgets('the trial started: the state with its end date', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.trial, [
        JsonReply(
          201,
          premiumJson(state: 'trial', source: 'trial', plan: 'trial', endsAt: '2026-10-12T10:00:00Z', autoRenew: false),
        ),
      ]);
      await _tap(app, _key('paywall.trial'));
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'Bepul sinov boshlandi.');
      await _scrollTo(tester, _key('paywall.state'));
      expect(find.text('Bepul sinov 12-oktabrgacha'), findsOneWidget);
      expect(find.text('Obuna har davr oxirida avtomatik yangilanadi.'), findsNothing);
      // During the trial a plan can still be bought.
      await _scrollTo(tester, _key('paywall.buy'));
      expect(_key('paywall.buy'), findsOneWidget);
    });

    testWidgets('restore with none in the store: said so', (tester) async {
      final app = await _paywall(tester);
      await _tap(app, _key('paywall.restore'));
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'Tiklanadigan obuna topilmadi.');
      expect(app.h.backend.calls(P.restorePurchases), 0);
    });

    testWidgets('no store on the phone: no plans, no buy; the trial still works', (tester) async {
      final app = ProfileApp(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      app.h.billing.available = false;
      await app.start(at: AtlasRoutes.premium);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await _scrollTo(tester, _key('paywall.storeUnavailable'));
      await _scrollTo(tester, _key('paywall.buy'));
      final buy = tester.widget<LooklyPillButton>(
        find.ancestor(of: _key('paywall.buy'), matching: find.byType(LooklyPillButton)).first,
      );
      expect(buy.onPressed, isNull, reason: 'disabled, nothing to buy here');
      await _scrollTo(tester, _key('paywall.trial'));
      expect(_key('paywall.trial'), findsOneWidget);
    });

    testWidgets('the store does not answer for the prices: a retry', (tester) async {
      final app = ProfileApp(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      app.h.billing.offersFailure = const StoreFailure(StoreFailureKind.timeout);
      await app.start(at: AtlasRoutes.premium);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await _scrollTo(tester, _key('paywall.pricesFailed'));
      app.h.billing.offersFailure = null;
      await _tap(app, _key('paywall.pricesRetry'));
      await _scrollTo(tester, _key('paywall.plan.monthly'));
      expect(find.text('49 000 so‘m'), findsOneWidget);
    });

    testWidgets('the iPhone: the App Store\'s terms', (tester) async {
      await _paywall(tester, platform: StorePlatform.appStore);
      await _scrollTo(tester, _key('paywall.finePrint'));
      expect(find.textContaining('Apple ID'), findsOneWidget);
      expect(find.textContaining('Google Play'), findsNothing);
    });

    testWidgets('every control is at least 48 pt and labelled', (tester) async {
      final handle = tester.ensureSemantics();
      await _paywall(tester);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await _scrollTo(tester, _key('paywall.restore'));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      handle.dispose();
    });
  });

  group('the paywall reads Premium again as it opens', () {
    testWidgets('Premium bought on the website meanwhile: the state, nothing to buy', (tester) async {
      final app = await _open(tester, subscription: subscriptionJson(payments: true));
      final before = app.h.backend.calls(P.subscription);
      app.h.backend.script(P.subscription, [JsonReply(200, premiumJson(source: 'website', autoRenew: false))]);
      unawaited(app.router.push(AtlasRoutes.premium));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(app.h.backend.calls(P.subscription), before + 1);
      expect(find.text('Premium 5-noyabrgacha faol'), findsOneWidget);
      expect(_key('paywall.plans'), findsNothing);
      expect(_key('paywall.buy'), findsNothing, reason: 'no second, store subscription');
    });

    testWidgets('nothing can be bought or started until that answer is in', (tester) async {
      final app = await _open(tester, subscription: subscriptionJson(payments: true));
      final reading = app.h.backend.gates[P.subscription] = Gate();
      unawaited(app.router.push(AtlasRoutes.premium));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      LooklyPillButton pill(String key) =>
          tester.widget<LooklyPillButton>(find.ancestor(of: _key(key), matching: find.byType(LooklyPillButton)).first);
      await _scrollTo(tester, _key('paywall.trial'));
      expect(pill('paywall.buy').onPressed, isNull);
      expect(pill('paywall.trial').onPressed, isNull);
      reading.open();
      await app.settle();
      expect(pill('paywall.buy').onPressed, isNotNull);
      expect(pill('paywall.trial').onPressed, isNotNull);
    });

    testWidgets('expired and refunded: free again, the plans and no state', (tester) async {
      for (final state in ['expired', 'refunded']) {
        await _paywall(
          tester,
          subscription: subscriptionJson(
            payments: true,
            state: state,
            source: 'google_play',
            plan: 'monthly',
            endsAt: '2026-09-05T10:00:00.000Z',
          ),
        );
        expect(_key('paywall.state'), findsNothing, reason: state);
        await _scrollTo(tester, _key('paywall.plan.monthly'));
        expect(_key('paywall.plan.yearly'), findsOneWidget, reason: state);
        await _scrollTo(tester, _key('paywall.buy'));
        expect(_key('paywall.buy'), findsOneWidget, reason: state);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('the paywall says what happened to a purchase', () {
    testWidgets('payments switched off after the store charged: said honestly, never "not on sale"; '
        'Premium on once the store\'s notification applied it', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.googlePurchase, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      await _tap(app, _key('paywall.buy'));
      // The entitlement read again says what is true: payments off, no
      // Premium yet.
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson())]);
      app.h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await app.settle();
      expect(_key('paywall.notOnSale'), findsNothing);
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(
        _outcome(tester),
        'Do‘kon xaridni qabul qildi. Do‘kon bizga xabar bergach, Premium o‘zi yoqiladi: hech narsa qilishingiz shart emas.',
      );
      expect(_key('paywall.resend'), findsNothing);
      expect(_key('paywall.buy'), findsNothing, reason: 'nothing is sold now');

      // Two minutes later the store's notification has applied it.
      app.h.backend.script(P.subscription, [JsonReply(200, _paidWhileOff())]);
      await tester.pump(PremiumPurchaseController.pausedRecheck);
      await app.settle();
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), 'Premium yoqildi. Rahmat!');
      expect(find.text('Premium 5-noyabrgacha faol'), findsOneWidget);
    });

    testWidgets('"Qayta yuborish" is still there when the paywall opens again', (tester) async {
      final app = await _paywall(tester);
      app.h.backend.script(P.googlePurchase, [JsonReply(503, errorBody('PAYMENT_UNAVAILABLE'))]);
      await _tap(app, _key('paywall.buy'));
      app.h.billing.send([storePurchase(StorePurchaseStatus.purchased)]);
      await app.settle();
      await _tap(app, _key('paywall.back'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsNothing);
      unawaited(app.router.push(AtlasRoutes.premium));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await _scrollTo(tester, _key('paywall.resend'));
      expect(_outcome(tester), startsWith('Xarid qilindi, lekin uni hali tasdiqlab bo‘lmadi'));
    });

    testWidgets('a trial length the app does not know: offered without a number', (tester) async {
      final json = subscriptionJson(payments: true);
      (json['subscription']! as Map<String, Object?>)['trialDays'] = 14;
      await _paywall(tester, subscription: json);
      await _scrollTo(tester, _key('paywall.trial'));
      expect(find.text('Bepul sinab ko‘rish'), findsOneWidget);
    });
  });

  group('payments switched off while the user holds Premium', () {
    testWidgets('the profile shows it with its end date', (tester) async {
      await _open(tester, subscription: _paidWhileOff());
      expect(_key('profile.premium'), findsOneWidget);
      expect(find.descendant(of: _key('profile.premium.open'), matching: find.text('5-noyabrgacha')), findsOneWidget);
    });

    testWidgets('the paywall shows it with its end date; nothing is sold', (tester) async {
      final app = await _paywall(tester, subscription: _paidWhileOff());
      expect(_key('paywall.notOnSale'), findsNothing);
      expect(find.text('Premium 5-noyabrgacha faol'), findsOneWidget);
      for (final k in ['paywall.plans', 'paywall.buy', 'paywall.trial', 'paywall.restore', 'paywall.benefits']) {
        expect(_key(k), findsNothing, reason: k);
      }
      expect(app.h.billing.calls, isEmpty, reason: 'the store is not touched');
    });
  });

  group('the app coming back to the screen', () {
    testWidgets('reads Premium again, unless it was read moments ago', (tester) async {
      var now = DateTime.utc(2026, 10, 5, 10);
      final app = ProfileApp(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      await app.start(
        overrides: [
          subscriptionClockProvider.overrideWithValue(() => now),
          // The end date is shown with its year when it is not this one's.
          premiumClockProvider.overrideWithValue(() => now),
        ],
      );
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      final first = app.h.backend.calls(P.subscription);
      Future<void> backAndForth() async {
        for (final state in const [
          AppLifecycleState.inactive,
          AppLifecycleState.hidden,
          AppLifecycleState.paused,
          AppLifecycleState.hidden,
          AppLifecycleState.inactive,
          AppLifecycleState.resumed,
        ]) {
          tester.binding.handleAppLifecycleStateChanged(state);
          await tester.pump();
        }
        await tester.pump(const Duration(seconds: 1));
        await app.settle();
      }

      await backAndForth();
      expect(app.h.backend.calls(P.subscription), first, reason: 'read moments ago');
      now = now.add(SubscriptionController.staleAfter);
      // The trial ran out while the phone was away.
      app.h.backend.script(P.subscription, [JsonReply(200, premiumJson())]);
      await backAndForth();
      expect(app.h.backend.calls(P.subscription), first + 1);
      expect(find.descendant(of: _key('profile.premium.open'), matching: find.text('5-noyabrgacha')), findsOneWidget);
    });
  });

  // The server says payments are on for the caller alone (a store's reviewer, ADR 0023): the app has no notion of a list.
  testWidgets('an account put on the test accounts\' list: Premium appears with the next reading and is sold', (
    tester,
  ) async {
    var now = DateTime.utc(2026, 10, 5, 10);
    final app = ProfileApp(tester);
    app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson())]);
    await app.start(overrides: [subscriptionClockProvider.overrideWithValue(() => now)]);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(_key('profile.premium'), findsNothing);

    now = now.add(SubscriptionController.staleAfter);
    app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
    for (final state in const [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.reveal(_key('profile.premium.open'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(PaywallScreen), findsOneWidget);
    expect(_key('paywall.notOnSale'), findsNothing);
    await _scrollTo(tester, _key('paywall.buy'));
    expect(_key('paywall.buy'), findsOneWidget);
  });

  group('the paywall to a Premium user', () {
    testWidgets('the state with its end date; nothing to buy; restore stays', (tester) async {
      await _paywall(tester, subscription: premiumJson());
      expect(find.text('Premium 5-noyabrgacha faol'), findsOneWidget);
      expect(find.text('Obuna har davr oxirida avtomatik yangilanadi.'), findsOneWidget);
      expect(_key('paywall.plans'), findsNothing);
      expect(_key('paywall.buy'), findsNothing);
      expect(_key('paywall.trial'), findsNothing);
      await _scrollTo(tester, _key('paywall.restore'));
      expect(_key('paywall.restore'), findsOneWidget);
    });
  });

  group('the profile', () {
    testWidgets('payments on: the trial it offers, the paywall, and the day it runs to after a restore', (
      tester,
    ) async {
      final app = await _open(tester, subscription: subscriptionJson(payments: true));
      await app.reveal(_key('profile.premium.open'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      app.router.pop();
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(
        find.descendant(of: _key('profile.premium.open'), matching: find.text('7 kun bepul sinab ko‘ring')),
        findsOneWidget,
      );
      app.h.billing.restoreResult = [storePurchase(StorePurchaseStatus.restored)];
      app.h.backend.script(P.restorePurchases, [
        JsonReply(200, {...premiumJson(), 'restored': 1, 'skipped': 0}),
      ]);
      await app.reveal(_key('profile.premium.open'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await _tap(app, _key('paywall.restore'));
      await _scrollTo(tester, _key('paywall.outcome'));
      expect(_outcome(tester), contains('Xaridlar tiklandi: Premium yoqildi.'));
      app.router.pop();
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.descendant(of: _key('profile.premium.open'), matching: find.text('5-noyabrgacha')), findsOneWidget);
    });

    testWidgets('no store on the phone: the row stays, the paywall has no restore', (tester) async {
      final app = await _open(tester, subscription: subscriptionJson(payments: true), platform: null);
      await app.reveal(_key('profile.premium.open'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      expect(_key('paywall.restore'), findsNothing);
    });
  });

  group('refusals offer the paywall while payments are on', () {
    testWidgets('a Premium-only section: "Premium’ni ko‘rish" opens it; Premium gained reads it again', (tester) async {
      final app = ProfileApp(tester);
      var premium = false;
      app.h.backend
        ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))])
        ..handlers[P.colorProfile] = (_) => premium
            ? JsonReply(200, {'status': 'not_analyzed', 'colorProfile': null, 'message': 'Selfie yuklang.'})
            : JsonReply(403, errorBody('PREMIUM_REQUIRED'));
      await app.start(at: AtlasRoutes.profileColor);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PremiumStateView), findsOneWidget);
      await app.tap(_key('premium.offer.tap'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);

      premium = true;
      app.h.backend.script(P.trial, [JsonReply(201, premiumJson(state: 'trial', source: 'trial', plan: 'trial'))]);
      await _tap(app, _key('paywall.trial'));
      app.router.pop();
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(ColorProfileScreen), findsOneWidget);
      expect(find.byType(PremiumStateView), findsNothing, reason: 'read again once Premium is on');
    });

    testWidgets('the wardrobe balance: the white pill opens the paywall', (tester) async {
      final body = statsJson(withBalance: false, itemCount: 40);
      (body['stats']! as Map<String, Object?>)['balanceLocked'] = true;
      final app = ProfileApp(tester);
      app.h.backend
        ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))])
        ..script(P.wardrobeStats, [JsonReply(200, body)]);
      await app.start(at: AtlasRoutes.profileStats);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.descendant(of: _key('stats.balance'), matching: _key('premium.offer.tap')), findsOneWidget);
      await app.tap(_key('premium.offer.tap'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('a full free wardrobe: the upload\'s refusal opens the paywall', (tester) async {
      final app = App(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      await app.start(
        wardrobe: (r) => r.method == 'POST'
            ? JsonReply(
                403,
                errorBody(
                  'WARDROBE_LIMIT_REACHED',
                  details: [
                    {'path': 'limit', 'message': '10'},
                  ],
                ),
              )
            : JsonReply(200, pageJson(const [])),
      );
      await app.tap(find.byKey(const Key('wardrobe.emptyAdd')));
      await app.tap(find.byKey(const Key('add.camera')));
      await app.tap(find.byKey(const Key('add.upload')));
      expect(_key('add.rejected'), findsOneWidget);
      expect(_key('add.pickAgain'), findsNothing);
      await app.tap(_key('premium.offer.tap'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('the selfie analysis refused: the paywall above "Yopish"', (tester) async {
      final app = ProfileApp(tester);
      app.h.backend
        ..script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))])
        ..script(P.analyze, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
      await app.start(at: AtlasRoutes.profileColor);
      await app.open(_key('color.analyze'));
      await app.reveal(_key('selfie.gallery'));
      expect(_key('selfie.failed'), findsOneWidget);
      expect(_key('selfie.close'), findsOneWidget);
      expect(tester.getTopLeft(_key('premium.offer')).dy, lessThan(tester.getTopLeft(_key('selfie.close')).dy));
      await app.tap(_key('premium.offer.tap'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('"Bugun kiydim" refused: the snackbar opens the paywall', (tester) async {
      final app = DetailApp(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      await app.open();
      app.h.backend.handlers[P.calendarDay('2026-12-10')] = (r) => JsonReply(403, errorBody('PREMIUM_REQUIRED'));
      await app.tap(_key('outfit.wearToday'));
      expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
      await tester.tap(_key('outfit.wearToday.premium'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
    });

    testWidgets('several photos, the free wardrobe full on the way: the summary opens the paywall', (tester) async {
      final app = App(tester);
      app.h.backend.script(P.subscription, [JsonReply(200, subscriptionJson(payments: true))]);
      var n = 0;
      await app.start(
        wardrobe: (r) => r.method != 'POST'
            ? JsonReply(200, pageJson(const ['a']))
            : n++ == 0
            ? accepted('new-1')
            : JsonReply(
                403,
                errorBody(
                  'WARDROBE_LIMIT_REACHED',
                  details: [
                    {'path': 'limit', 'message': '10'},
                  ],
                ),
              ),
      );
      app.picker.gallery = [photo('IMG_1.HEIC'), photo('IMG_2.HEIC'), photo('IMG_3.HEIC')];
      await app.tap(find.byKey(const Key('shell.addItem')));
      await app.tap(find.byKey(const Key('add.gallery')));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(_key('batch.summary'), findsOneWidget);
      expect(_key('batch.premium'), findsOneWidget);
      await tester.ensureVisible(_key('premium.offer.tap'));
      await app.tap(_key('premium.offer.tap'));
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PaywallScreen), findsOneWidget);
      await app.analysed();
    });

    testWidgets('a Premium user is offered nothing', (tester) async {
      final app = ProfileApp(tester);
      app.h.backend
        ..script(P.subscription, [JsonReply(200, premiumJson())])
        ..script(P.colorProfile, [JsonReply(403, errorBody('PREMIUM_REQUIRED'))]);
      await app.start(at: AtlasRoutes.profileColor);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      expect(find.byType(PremiumStateView), findsOneWidget);
      expect(_key('premium.offer.tap'), findsNothing);
    });
  });
}

/// A paid Premium that runs on after the owner switched payments off.
Map<String, Object?> _paidWhileOff() => {
  'subscription': entitlementJson(
    tier: 'premium',
    state: 'active',
    source: 'google_play',
    plan: 'monthly',
    endsAt: '2026-11-05T10:00:00.000Z',
    trialAvailable: false,
  ),
};
