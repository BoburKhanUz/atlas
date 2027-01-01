import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter_test/flutter_test.dart';

import '../features/buying/buying_fixtures.dart';
import 'fake_session.dart';
import 'screens_app.dart';

/// A main screen of the app: its name, whether it is seen signed in, and
/// how to open it.
typedef MainScreen = ({String name, bool signedIn, Future<void> Function(ScreensApp app) open});

/// The main screens (M4): the ones the golden tests keep a picture of and
/// the large-text test lays out on a small phone.
final mainScreens = <MainScreen>[
  (name: 'home', signedIn: true, open: (a) => a.go(AtlasRoutes.home)),
  (name: 'wardrobe', signedIn: true, open: (a) => a.go(AtlasRoutes.wardrobe)),
  (name: 'item', signedIn: true, open: (a) => a.go(AtlasRoutes.wardrobeItem('top1'))),
  (name: 'outfits', signedIn: true, open: (a) => a.go(AtlasRoutes.outfits)),
  (name: 'outfit', signedIn: true, open: (a) => a.go(AtlasRoutes.outfitDetail('o1'))),
  (name: 'chat', signedIn: true, open: (a) => a.go(AtlasRoutes.stylist)),
  (
    name: 'calendar',
    signedIn: true,
    open: (a) async {
      await a.go(AtlasRoutes.outfits);
      await a.tap(find.text('Kalendar'));
    },
  ),
  (name: 'profile', signedIn: true, open: (a) => a.go(AtlasRoutes.profile)),
  (name: 'color_profile', signedIn: true, open: (a) => a.go(AtlasRoutes.profileColor)),
  // The colour profile switched off, as the app ships.
  (name: 'profile_color_off', signedIn: true, open: (a) => _colorOff(a, AtlasRoutes.profile)),
  (name: 'color_profile_off', signedIn: true, open: (a) => _colorOff(a, AtlasRoutes.profileColor)),
  // B11: the Premium offer to a free user, the payments switch on.
  (
    name: 'paywall',
    signedIn: true,
    open: (a) async {
      await a.enablePayments();
      await a.go(AtlasRoutes.premium);
    },
  ),
  (name: 'consents', signedIn: true, open: (a) => a.go(AtlasRoutes.profileConsents)),
  (name: 'sign_in_methods', signedIn: true, open: (a) => a.openSignInMethods()),
  (name: 'sign_in_methods_unconfirmed', signedIn: true, open: (a) => a.openSignInMethods(confirmed: false)),
  (name: 'sign_out_others', signedIn: true, open: (a) => a.openSignOutOthers()),
  (name: 'sign_out_others_done', signedIn: true, open: (a) => a.openSignOutOthers(answered: true)),
  (
    name: 'method_proof',
    signedIn: true,
    open: (a) => a.openMethodProof(methodProofJson(phone: '+998901234567', email: 'aziza@example.com')),
  ),
  (name: 'method_proof_code', signedIn: true, open: (a) => a.openMethodProofCode()),
  (
    name: 'method_proof_telegram',
    signedIn: true,
    open: (a) => a.openMethodProof(methodProofJson(phone: null, email: null, telegram: true)),
  ),
  (name: 'sign_in_phone', signedIn: false, open: (a) => a.openSignIn(ContactChannel.phone)),
  (name: 'sign_in_email', signedIn: false, open: (a) => a.openSignIn(ContactChannel.email)),
  (name: 'sign_in_code', signedIn: false, open: (a) => a.openEmailCode()),
  // RV: the store reviewers' line on the first screen, and their sign-in.
  (name: 'demo_entry', signedIn: false, open: (a) => a.openDemoEntry()),
  (name: 'demo_sign_in', signedIn: false, open: (a) => a.openDemoSignIn()),
  // TG2: the sign-in through the Telegram bot.
  (name: 'telegram_phone', signedIn: false, open: (a) => a.openTelegramEntry()),
  (name: 'telegram_only', signedIn: false, open: (a) => a.openTelegramEntry(smsOn: false, emailOn: false)),
  (name: 'telegram_code', signedIn: false, open: (a) => a.openTelegramCode()),
  (name: 'telegram_proof', signedIn: false, open: (a) => a.openTelegramRefused('TELEGRAM_PROOF_REQUIRED')),
  (name: 'telegram_sms_code', signedIn: false, open: (a) => a.openTelegramSmsCode()),
  (
    name: 'telegram_not_linked',
    signedIn: false,
    open: (a) => a.openTelegramRefused('TELEGRAM_NOT_LINKED', smsOn: false),
  ),
  // TG3: the profile's Telegram.
  (name: 'telegram_none', signedIn: true, open: (a) => a.openTelegram(profileTelegramJson())),
  (name: 'telegram_link_code', signedIn: true, open: (a) => a.openTelegramLinking()),
  (name: 'telegram_link_in_use', signedIn: true, open: (a) => a.openTelegramLinking('TELEGRAM_IN_USE')),
  (
    name: 'telegram_linked',
    signedIn: true,
    open: (a) => a.openTelegram(
      profileTelegramJson(settings: telegramNoticesJson(morningOutfit: true, morningCity: 'tashkent')),
    ),
  ),
  (
    name: 'telegram_blocked',
    signedIn: true,
    open: (a) => a.openTelegram(profileTelegramJson(settings: telegramNoticesJson(), blocked: true)),
  ),
  (
    name: 'telegram_only_way_in',
    signedIn: true,
    open: (a) => a.openTelegram(profileTelegramJson(settings: telegramNoticesJson(), canUnlink: false)),
  ),
  (name: 'telegram_unlink', signedIn: true, open: (a) => a.openTelegramUnlink()),
  // BA2: "Olishga arziydimi?" switched on.
  (name: 'home_buying', signedIn: true, open: (a) => a.openBuying(AtlasRoutes.home)),
  (name: 'add_sheet', signedIn: true, open: (a) => a.openAddSheet()),
  (name: 'buying', signedIn: true, open: (a) => a.openBuying(AtlasRoutes.check)),
  (name: 'buying_waiting', signedIn: true, open: (a) => _check(a, checkJson(state: 'analysing'))),
  (name: 'buying_worth_it', signedIn: true, open: (a) => _check(a, checkJson())),
  (name: 'buying_think', signedIn: true, open: (a) => _check(a, thinkJson())),
  (name: 'buying_skip', signedIn: true, open: (a) => _check(a, skipJson())),
  (name: 'buying_edit', signedIn: true, open: (a) => a.openBuying(AtlasRoutes.checkEdit(checkId), check: checkJson())),
  (name: 'buying_not_clear', signedIn: true, open: (a) => _check(a, checkJson(state: 'rejected'))),
  (name: 'buying_failed', signedIn: true, open: (a) => _check(a, checkJson(state: 'failed'))),
  (name: 'telegram_over', signedIn: false, open: (a) => a.openTelegramRefused('TELEGRAM_SIGN_IN_EXPIRED')),
];

Future<void> _colorOff(ScreensApp app, String location) async {
  app.container.read(featureSwitchesProvider.notifier).apply(AppFeatures.defaults);
  await app.go(location);
}

Future<void> _check(ScreensApp app, Map<String, Object?> check) =>
    app.openBuying(AtlasRoutes.checkItem(checkId), check: check);
