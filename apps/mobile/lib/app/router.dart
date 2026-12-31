import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_policy/app_policy.dart';
import '../core/app_policy/feature_recheck.dart';
import '../core/app_policy/sign_in_ways_recheck.dart';
import '../core/contact_code/contact_channel.dart';
import '../core/language/app_language_controller.dart';
import '../core/language/providers.dart';
import '../core/legal/consent_gate.dart';
import '../core/legal/legal_document_kind.dart';
import '../core/legal/providers.dart';
import '../core/logging/crash_reporter.dart';
import '../core/navigation/routes.dart';
import '../core/session/auth_state.dart';
import '../core/session/providers.dart';
import '../core/session/session_controller.dart';
import '../features/about/presentation/about_screen.dart';
import '../features/auth/presentation/demo_sign_in_screen.dart';
import '../features/auth/presentation/sign_in_closed_screen.dart';
import '../features/auth/presentation/sign_in_code_screen.dart';
import '../features/auth/presentation/sign_in_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
import '../features/auth/presentation/telegram_sign_in_screen.dart';
import '../features/auth/presentation/telegram_steps_screen.dart';
import '../features/buying/presentation/buying_screen.dart';
import '../features/buying/presentation/check_edit_screen.dart';
import '../features/buying/presentation/check_screen.dart';
import '../features/intro/intro_gate.dart';
import '../features/intro/presentation/intro_screen.dart';
import '../features/intro/providers.dart';
import '../features/language/presentation/language_screen.dart';
import '../features/language/presentation/language_settings_screen.dart';
import '../features/legal/presentation/consent_screen.dart';
import '../features/legal/presentation/consents_screen.dart';
import '../features/legal/presentation/legal_document_screen.dart';
import '../features/maintenance/maintenance_gate.dart';
import '../features/maintenance/presentation/maintenance_screen.dart';
import '../features/maintenance/providers.dart';
import '../features/onboarding/onboarding_gate.dart';
import '../features/onboarding/presentation/onboarding_screen.dart';
import '../features/onboarding/providers.dart';
import '../features/outfits/presentation/outfit_detail_screen.dart';
import '../features/outfits/presentation/outfits_screen.dart';
import '../features/outfits/providers.dart' show OutfitsTab, generateControllerProvider, outfitsTabProvider;
import '../features/premium/presentation/paywall_screen.dart';
import '../features/premium/presentation/premium_profile_entry.dart';
import '../features/profile/presentation/color_profile_screen.dart';
import '../features/profile/presentation/contact_link_screens.dart';
import '../features/profile/presentation/delete_account_screen.dart';
import '../features/profile/presentation/method_proof_screen.dart';
import '../features/profile/presentation/profile_edit_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/profile/presentation/selfie_analysis_screen.dart';
import '../features/profile/presentation/sign_in_methods_screen.dart';
import '../features/profile/presentation/telegram_screen.dart';
import '../features/stylist/presentation/conversations_screen.dart';
import '../features/stylist/presentation/stylist_screen.dart';
import '../features/update/app_update_gate.dart';
import '../features/update/presentation/update_screen.dart';
import '../features/update/providers.dart';
import '../features/wardrobe/presentation/add_item_screen.dart';
import '../features/wardrobe/presentation/edit_item_screen.dart';
import '../features/wardrobe/presentation/item_detail_screen.dart';
import '../features/wardrobe/presentation/wardrobe_screen.dart';
import '../features/wardrobe/presentation/wardrobe_stats_screen.dart';
import '../features/wardrobe/providers.dart' show uploadsProvider, wardrobeListProvider;
import 'home/presentation/home_screen.dart';
import 'not_found_screen.dart';
import 'premium_keeper.dart';
import 'profile_stats.dart';
import 'reminder/presentation/reminder_widgets.dart';
import 'shell.dart';
import 'sign_in_entry_gate.dart';
import 'telegram_link_resumer.dart';

/// The only place that decides where the user may be, from the auth state,
/// the consent decision and the onboarding decision. Pure, so it is tested for every
/// state × status × location; applying it twice never moves again (no
/// Login → refresh → Login loops: refreshing keeps the user where they are,
/// only a session that ended leads to sign-in).
///
/// A signed-out user who is not on a sign-in page or a document goes to
/// [signedOutHome]: the sign-in screen that comes first (R3).
String? authRedirect(
  AuthState state,
  ConsentStatus consent,
  OnboardingStatus onboarding,
  String location, {
  String signedOutHome = AtlasRoutes.phoneSignIn,
}) {
  final onAuthPage = const {
    AtlasRoutes.phoneSignIn,
    AtlasRoutes.phoneSignInCode,
    AtlasRoutes.emailSignIn,
    AtlasRoutes.emailSignInCode,
    AtlasRoutes.telegramSignIn,
    AtlasRoutes.telegramSignInCode,
    AtlasRoutes.signInClosed,
    AtlasRoutes.demoSignIn,
  }.contains(location);
  final onLegalPage = location == AtlasRoutes.privacy || location == AtlasRoutes.terms;
  String? stay(String target) => location == target ? null : target;
  return switch (state) {
    AuthRestoring() => stay(AtlasRoutes.splash),
    Unauthenticated() || SessionExpired() || Authenticating() => onAuthPage || onLegalPage ? null : signedOutHome,
    Authenticated() || Refreshing() || LoggingOut() => switch (consent) {
      // Signed in, decisions pending (a moment at most): keep the splash.
      ConsentStatus.none || ConsentStatus.checking => stay(AtlasRoutes.splash),
      // The texts to accept, readable from there; declining = deleting the account.
      ConsentStatus.required => onLegalPage || location == AtlasRoutes.profileDelete ? null : stay(AtlasRoutes.consent),
      ConsentStatus.notRequired => switch (onboarding) {
        OnboardingStatus.none || OnboardingStatus.checking => stay(AtlasRoutes.splash),
        OnboardingStatus.required => stay(AtlasRoutes.onboarding),
        OnboardingStatus.notRequired =>
          onAuthPage ||
                  location == AtlasRoutes.splash ||
                  location == AtlasRoutes.onboarding ||
                  location == AtlasRoutes.consent
              ? AtlasRoutes.home
              : null,
      },
    },
  };
}

/// Where the user may be: the update screen when this app is older than the
/// server serves ([updateRequired]; it wins over everything and cannot be
/// left); then the maintenance screen while the owner's maintenance mode is
/// on ([maintenance]; nothing else can be used, signed in or not); for a
/// signed-out user on an install without a chosen language, the language
/// screen ([language]; the splash while the proposal is worked out); then,
/// on an install that has not shown them, the intro slides ([intro]; the
/// splash while that is read); otherwise [authRedirect], with
/// the first sign-in screen [signIn] names (the splash while it is pending,
/// for a signed-out user who is not on a sign-in page or a document). The
/// update and maintenance screens, the language screen, the slides and the
/// closed sign-in, when not due, are left as the splash is.
String? appRedirect(
  bool updateRequired,
  IntroStatus intro,
  AuthState state,
  ConsentStatus consent,
  OnboardingStatus onboarding,
  String location, {
  bool maintenance = false,
  SignInEntry signIn = SignInEntry.phone,
  LanguageStatus language = LanguageStatus.chosen,
}) {
  String? stay(String target) => location == target ? null : target;
  if (updateRequired) return stay(AtlasRoutes.update);
  if (maintenance) return stay(AtlasRoutes.maintenance);
  if (state is Unauthenticated) {
    switch (language) {
      case LanguageStatus.required:
        return stay(AtlasRoutes.language);
      case LanguageStatus.checking:
        return stay(AtlasRoutes.splash);
      case LanguageStatus.chosen:
        break;
    }
    switch (intro) {
      case IntroStatus.required:
        return stay(AtlasRoutes.intro);
      case IntroStatus.checking:
        return stay(AtlasRoutes.splash);
      case IntroStatus.seen:
        break;
    }
  }
  final from =
      location == AtlasRoutes.update ||
          location == AtlasRoutes.maintenance ||
          location == AtlasRoutes.intro ||
          location == AtlasRoutes.language ||
          (location == AtlasRoutes.signInClosed && signIn != SignInEntry.none)
      ? AtlasRoutes.splash
      : location;
  final String home;
  switch (signIn) {
    case SignInEntry.pending:
      final signedOut = state is Unauthenticated || state is SessionExpired;
      // Not yet known which sign-in screen comes first: wait on the splash.
      if (signedOut && authRedirect(state, consent, onboarding, from) != null) return stay(AtlasRoutes.splash);
      home = AtlasRoutes.phoneSignIn;
    case SignInEntry.phone:
      home = AtlasRoutes.phoneSignIn;
    case SignInEntry.email:
      home = AtlasRoutes.emailSignIn;
    case SignInEntry.telegram:
      home = AtlasRoutes.telegramSignIn;
    case SignInEntry.telegramAttempt:
      home = AtlasRoutes.telegramSignInCode;
    case SignInEntry.none:
      home = AtlasRoutes.signInClosed;
  }
  final target = authRedirect(state, consent, onboarding, from, signedOutHome: home);
  return from == location ? target : target ?? from;
}

/// The pattern for full-screen flows above the tab shell (add item, item
/// detail, outfit detail, chat thread, …): a top-level route, so it lives on
/// the root navigator and covers the bottom bar. Open it with
/// `context.push(path)`; back returns to the tab exactly as it was. The
/// auth redirect applies to it like to every route.
GoRoute atlasFullScreenRoute({
  required String path,
  required Widget Function(BuildContext context, GoRouterState state) builder,
  bool modal = false,
}) => GoRoute(
  path: path,
  pageBuilder: (context, state) =>
      MaterialPage<void>(key: state.pageKey, fullscreenDialog: modal, child: builder(context, state)),
);

/// A page that comes in at once and leaves like any other (iOS: also by a
/// swipe from the edge).
class _StillPage extends Page<void> {
  const _StillPage({required super.key, required this.child});
  final Widget child;

  @override
  Route<void> createRoute(BuildContext context) => _StillRoute(this);
}

class _StillRoute extends PageRoute<void> with MaterialRouteTransitionMixin<void> {
  _StillRoute(_StillPage page) : super(settings: page);

  @override
  Widget buildContent(BuildContext context) => (settings as _StillPage).child;

  @override
  bool get maintainState => true;

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 300);
}

GoRouter buildRouter({
  required SessionController session,
  required ConsentGate consent,
  required OnboardingGate onboarding,
  required AppUpdateGate update,
  required MaintenanceGate maintenance,
  required IntroGate intro,
  required SignInEntryGate signIn,
  required AppLanguageController language,
  String initialLocation = AtlasRoutes.home,
  @visibleForTesting List<RouteBase> fullScreenRoutes = const [],
}) => GoRouter(
  initialLocation: initialLocation,
  refreshListenable: Listenable.merge([session, consent, onboarding, update, maintenance, intro, signIn, language]),
  errorBuilder: (context, state) => const NotFoundScreen(),
  redirect: (context, state) => appRedirect(
    update.updateRequired,
    intro.status,
    session.state,
    consent.status,
    onboarding.status,
    state.matchedLocation,
    maintenance: maintenance.active,
    signIn: signIn.entry,
    language: language.status,
  ),
  routes: [
    GoRoute(path: AtlasRoutes.splash, builder: (_, _) => const SplashScreen()),
    // The two ways to sign in stand on their own: the first of them has
    // nothing behind it, so back there leaves the app (R3). The code screen
    // is above its first step, so back ("Raqamni o‘zgartirish", "Emailni
    // o‘zgartirish") pops to it, where everything is still typed.
    for (final (path, channel) in const [
      (AtlasRoutes.phoneSignIn, ContactChannel.phone),
      (AtlasRoutes.emailSignIn, ContactChannel.email),
    ])
      GoRoute(
        path: path,
        builder: (_, _) => SignInWaysRecheck(child: SignInScreen(channel: channel)),
        routes: [
          GoRoute(
            path: 'code',
            builder: (_, _) => SignInCodeScreen(channel: channel),
          ),
        ],
      ),
    GoRoute(
      path: AtlasRoutes.telegramSignIn,
      builder: (_, _) => const SignInWaysRecheck(child: TelegramSignInScreen()),
    ),
    // Beside the first screens, not under one: back leads to whichever is
    // first then.
    GoRoute(path: AtlasRoutes.telegramSignInCode, builder: (_, _) => const TelegramStepsScreen()),
    GoRoute(path: AtlasRoutes.signInClosed, builder: (_, _) => const SignInClosedScreen()),
    GoRoute(path: AtlasRoutes.demoSignIn, builder: (_, _) => const DemoSignInScreen()),
    GoRoute(path: AtlasRoutes.onboarding, builder: (_, _) => const OnboardingScreen()),
    GoRoute(path: AtlasRoutes.consent, builder: (_, _) => const ConsentScreen()),
    GoRoute(path: AtlasRoutes.update, builder: (_, _) => const UpdateScreen()),
    GoRoute(path: AtlasRoutes.maintenance, builder: (_, _) => const MaintenanceScreen()),
    GoRoute(path: AtlasRoutes.intro, builder: (_, _) => const IntroScreen()),
    GoRoute(path: AtlasRoutes.language, builder: (_, _) => const LanguageScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileLanguage, builder: (_, _) => const LanguageSettingsScreen()),
    atlasFullScreenRoute(
      path: AtlasRoutes.wardrobeAdd,
      // A page that waits for the clothes passes true.
      builder: (_, state) => AddItemScreen(returns: state.extra == true),
    ),
    // Opened by the round button at the top of the tabs (owner, 2026-12-30).
    atlasFullScreenRoute(
      path: AtlasRoutes.profile,
      // Profile shows numbers from three other features; the app reads them.
      builder: (_, _) => Consumer(
        builder: (context, ref, _) => ProfileScreen(
          counts: ref.watch(profileCountsProvider),
          refreshCounts: ref.read(refreshProfileCountsProvider),
          onSavedOutfits: () {
            ref.read(outfitsTabProvider.notifier).show(OutfitsTab.saved);
            context.go(AtlasRoutes.outfits);
          },
          reminder: const ReminderSetting(),
          premium: const PremiumProfileEntry(),
        ),
      ),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.profileEdit, builder: (_, _) => const ProfileEditScreen()),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileColor,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.colorProfile, child: ColorProfileScreen()),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileColorAnalyze,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.colorProfile, child: SelfieAnalysisScreen()),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileTelegram,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.telegramNotifications, child: TelegramScreen()),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.profileDelete, builder: (_, _) => const DeleteAccountScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileAbout, builder: (_, _) => const AboutScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileConsents, builder: (_, _) => const ConsentsScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileStats, builder: (_, _) => const WardrobeStatsScreen()),
    // The Premium offer (B11): opened from a Premium-only refusal or the
    // profile, a modal page over the tab it came from.
    atlasFullScreenRoute(path: AtlasRoutes.premium, modal: true, builder: (_, _) => const PaywallScreen()),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileSignInMethods,
      builder: (_, _) => const SignInWaysRecheck(ways: SignInMethodsScreen.ways, child: SignInMethodsScreen()),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.profileMethodProof, builder: (_, _) => const MethodProofScreen()),
    for (final (link, code, channel) in const [
      (AtlasRoutes.profilePhone, AtlasRoutes.profilePhoneCode, ContactChannel.phone),
      (AtlasRoutes.profileEmail, AtlasRoutes.profileEmailCode, ContactChannel.email),
    ]) ...[
      atlasFullScreenRoute(
        path: link,
        builder: (_, state) =>
            ContactLinkScreen(channel: channel, confirming: state.uri.queryParameters['confirm'] == 'true'),
      ),
      atlasFullScreenRoute(
        path: code,
        builder: (_, _) => ContactLinkCodeScreen(channel: channel),
      ),
    ],
    for (final kind in LegalDocumentKind.values)
      atlasFullScreenRoute(
        path: AtlasRoutes.legal(kind),
        builder: (_, _) => LegalDocumentScreen(kind: kind),
      ),
    atlasFullScreenRoute(
      path: '/wardrobe/item/:id',
      builder: (context, state) {
        final id = state.pathParameters['id']!;
        return ItemDetailScreen(
          id: id,
          onMakeOutfit: () {
            final container = ProviderScope.containerOf(context, listen: false);
            container.read(outfitsTabProvider.notifier).show(OutfitsTab.suggest);
            unawaited(container.read(generateControllerProvider.notifier).generateWith(id));
            context.go(AtlasRoutes.outfits);
          },
        );
      },
    ),
    atlasFullScreenRoute(
      path: '/wardrobe/item/:id/edit',
      builder: (_, state) => EditItemScreen(id: state.pathParameters['id']!),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.check,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.buyingAdvisor, child: BuyingScreen()),
    ),
    GoRoute(
      path: '/check/item/:id',
      pageBuilder: (context, state) {
        final container = ProviderScope.containerOf(context, listen: false);
        final page = CheckScreen(
          id: state.pathParameters['id']!,
          onOpenItem: (itemId) => context.push(AtlasRoutes.wardrobeItem(itemId)),
          // The page may be gone by then.
          onBought: () => unawaited(container.read(wardrobeListProvider.notifier).refresh()),
          clothesAnalysing: () => container.read(uploadsProvider).analysing,
        );
        // A check just sent takes the place of the page that sent it, which
        // looks the same: it does not slide in.
        return state.extra == true
            ? _StillPage(key: state.pageKey, child: page)
            : MaterialPage<void>(key: state.pageKey, child: page);
      },
    ),
    atlasFullScreenRoute(
      path: '/check/item/:id/edit',
      builder: (_, state) => CheckEditScreen(id: state.pathParameters['id']!),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.stylistChats, builder: (_, _) => const ConversationsScreen()),
    atlasFullScreenRoute(
      path: '/outfits/item/:id',
      builder: (_, state) => OutfitDetailScreen(id: state.pathParameters['id']!),
    ),
    ...fullScreenRoutes,
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => PremiumKeeper(
        child: TelegramLinkResumer(child: AtlasShell(navigationShell: navigationShell)),
      ),
      branches: [
        StatefulShellBranch(
          routes: [GoRoute(path: AtlasRoutes.home, builder: (_, _) => const HomeScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: AtlasRoutes.wardrobe, builder: (_, _) => const WardrobeScreen())],
        ),
        StatefulShellBranch(
          routes: [GoRoute(path: AtlasRoutes.outfits, builder: (_, _) => const OutfitsScreen())],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AtlasRoutes.stylist,
              builder: (_, _) => const FeatureRecheck(feature: AppFeature.stylist, child: StylistScreen()),
            ),
          ],
        ),
      ],
    ),
  ],
);

final routerProvider = Provider<GoRouter>((ref) {
  final router = buildRouter(
    session: ref.watch(sessionControllerProvider),
    consent: ref.watch(consentGateProvider),
    onboarding: ref.watch(onboardingGateProvider),
    update: ref.watch(appUpdateGateProvider),
    maintenance: ref.watch(maintenanceGateProvider),
    intro: ref.watch(introGateProvider),
    signIn: ref.watch(signInEntryGateProvider),
    language: ref.watch(appLanguageControllerProvider),
  );
  ref.read(crashReporterProvider)?.currentRoute = () => router.routerDelegate.currentConfiguration.uri.path;
  ref.onDispose(router.dispose);
  return router;
});
