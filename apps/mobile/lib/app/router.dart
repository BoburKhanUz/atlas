import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_policy/app_policy.dart';
import '../core/app_policy/feature_recheck.dart';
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
import '../features/auth/presentation/forgot_password_screen.dart';
import '../features/auth/presentation/login_screen.dart';
import '../features/auth/presentation/password_reset_code_screen.dart';
import '../features/auth/presentation/phone_code_screen.dart';
import '../features/auth/presentation/phone_sign_in_screen.dart';
import '../features/auth/presentation/register_code_screen.dart';
import '../features/auth/presentation/register_screen.dart';
import '../features/auth/presentation/splash_screen.dart';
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
import '../features/premium/presentation/paywall_screen.dart';
import '../features/premium/presentation/premium_profile_entry.dart';
import '../features/profile/presentation/color_profile_screen.dart';
import '../features/profile/presentation/delete_account_screen.dart';
import '../features/profile/presentation/password_change_screen.dart';
import '../features/profile/presentation/phone_link_screens.dart';
import '../features/profile/presentation/profile_edit_screen.dart';
import '../features/profile/presentation/profile_screen.dart';
import '../features/profile/presentation/selfie_analysis_screen.dart';
import '../features/profile/providers.dart';
import '../features/stylist/presentation/chat_screen.dart';
import '../features/stylist/presentation/stylist_screen.dart';
import '../features/stylist/providers.dart' show newChatKey;
import '../features/update/app_update_gate.dart';
import '../features/update/presentation/update_screen.dart';
import '../features/update/providers.dart';
import '../features/wardrobe/presentation/add_item_screen.dart';
import '../features/wardrobe/presentation/edit_item_screen.dart';
import '../features/wardrobe/presentation/item_detail_screen.dart';
import '../features/wardrobe/presentation/wardrobe_screen.dart';
import '../features/wardrobe/presentation/wardrobe_stats_screen.dart';
import 'home/presentation/home_screen.dart';
import 'not_found_screen.dart';
import 'premium_keeper.dart';
import 'profile_stats.dart';
import 'reminder/presentation/reminder_widgets.dart';
import 'shell.dart';
import 'sign_in_entry_gate.dart';

/// The only place that decides where the user may be, from the auth state,
/// the consent decision and the onboarding decision. Pure, so it is tested for every
/// state × status × location; applying it twice never moves again (no
/// Login → refresh → Login loops: refreshing keeps the user where they are,
/// only a session that ended leads to sign-in).
///
/// A signed-out user who is not on a sign-in page or a document goes to
/// [signedOutHome]: the e-mail sign-in, or the phone screen while SMS sign-in
/// is on (R3).
String? authRedirect(
  AuthState state,
  ConsentStatus consent,
  OnboardingStatus onboarding,
  String location, {
  String signedOutHome = AtlasRoutes.login,
}) {
  final onAuthPage = const {
    AtlasRoutes.login,
    AtlasRoutes.register,
    AtlasRoutes.registerCode,
    AtlasRoutes.forgotPassword,
    AtlasRoutes.forgotPasswordCode,
    AtlasRoutes.phoneSignIn,
    AtlasRoutes.phoneSignInCode,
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
/// update and maintenance screens, the language screen and the slides, when
/// not due, are left as the splash is.
String? appRedirect(
  bool updateRequired,
  IntroStatus intro,
  AuthState state,
  ConsentStatus consent,
  OnboardingStatus onboarding,
  String location, {
  bool maintenance = false,
  SignInEntry signIn = SignInEntry.email,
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
          location == AtlasRoutes.language
      ? AtlasRoutes.splash
      : location;
  final String home;
  switch (signIn) {
    case SignInEntry.pending:
      final signedOut = state is Unauthenticated || state is SessionExpired;
      // Not yet known which sign-in screen comes first: wait on the splash.
      if (signedOut && authRedirect(state, consent, onboarding, from) != null) return stay(AtlasRoutes.splash);
      home = AtlasRoutes.login;
    case SignInEntry.email:
      home = AtlasRoutes.login;
    case SignInEntry.phone:
      // After a password reset the new password is what the user signs in
      // with: the e-mail sign-in, which says the password changed.
      home = state == const Unauthenticated(SignedOutReason.passwordReset)
          ? AtlasRoutes.login
          : AtlasRoutes.phoneSignIn;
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
    GoRoute(path: AtlasRoutes.login, builder: (_, _) => const LoginScreen()),
    // The phone sign-in stands on its own: while SMS sign-in is on it is the
    // first screen (R3), so back there leaves the app. The code screen is
    // above it, so back (and "Raqamni o‘zgartirish") pops to the number.
    GoRoute(
      path: AtlasRoutes.phoneSignIn,
      builder: (_, _) => const PhoneSignInScreen(),
      routes: [GoRoute(path: 'code', builder: (_, _) => const PhoneCodeScreen())],
    ),
    // The code steps above their forms (B9): back, "Emailni o‘zgartirish"
    // and the reset's back chevron pop to the form, where everything is
    // still typed.
    GoRoute(
      path: AtlasRoutes.register,
      builder: (_, _) => const RegisterScreen(),
      routes: [GoRoute(path: 'code', builder: (_, _) => const RegisterCodeScreen())],
    ),
    GoRoute(
      path: AtlasRoutes.forgotPassword,
      builder: (_, _) => const ForgotPasswordScreen(),
      routes: [GoRoute(path: 'code', builder: (_, _) => const PasswordResetCodeScreen())],
    ),
    GoRoute(path: AtlasRoutes.onboarding, builder: (_, _) => const OnboardingScreen()),
    GoRoute(path: AtlasRoutes.consent, builder: (_, _) => const ConsentScreen()),
    GoRoute(path: AtlasRoutes.update, builder: (_, _) => const UpdateScreen()),
    GoRoute(path: AtlasRoutes.maintenance, builder: (_, _) => const MaintenanceScreen()),
    GoRoute(path: AtlasRoutes.intro, builder: (_, _) => const IntroScreen()),
    GoRoute(path: AtlasRoutes.language, builder: (_, _) => const LanguageScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileLanguage, builder: (_, _) => const LanguageSettingsScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.wardrobeAdd, builder: (_, _) => const AddItemScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileEdit, builder: (_, _) => const ProfileEditScreen()),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileColor,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.colorProfile, child: ColorProfileScreen()),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.profileColorAnalyze,
      builder: (_, _) => const FeatureRecheck(feature: AppFeature.colorProfile, child: SelfieAnalysisScreen()),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.profileDelete, builder: (_, _) => const DeleteAccountScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileAbout, builder: (_, _) => const AboutScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileConsents, builder: (_, _) => const ConsentsScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profileStats, builder: (_, _) => const WardrobeStatsScreen()),
    // The Premium offer (B11): opened from a Premium-only refusal or the
    // profile, a modal page over the tab it came from.
    atlasFullScreenRoute(path: AtlasRoutes.premium, modal: true, builder: (_, _) => const PaywallScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profilePassword, builder: (_, _) => const PasswordChangeScreen()),
    // "Parolni unutdingizmi?" on the password change: the reset by code with
    // the account's address (B9).
    atlasFullScreenRoute(
      path: AtlasRoutes.profilePasswordReset,
      // The address is the profile's, the one that shows the row.
      builder: (_, _) => Consumer(
        builder: (_, ref, _) => ForgotPasswordScreen(
          codeRoute: AtlasRoutes.profilePasswordResetCode,
          signedIn: true,
          accountEmail: ref.read(profileProvider).profile?.email,
        ),
      ),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.profilePasswordResetCode,
      builder: (_, _) => const PasswordResetCodeScreen(signedIn: true),
    ),
    atlasFullScreenRoute(path: AtlasRoutes.profilePhone, builder: (_, _) => const PhoneLinkScreen()),
    atlasFullScreenRoute(path: AtlasRoutes.profilePhoneCode, builder: (_, _) => const PhoneLinkCodeScreen()),
    for (final kind in LegalDocumentKind.values)
      atlasFullScreenRoute(
        path: AtlasRoutes.legal(kind),
        builder: (_, _) => LegalDocumentScreen(kind: kind),
      ),
    atlasFullScreenRoute(
      path: '/wardrobe/item/:id',
      builder: (_, state) => ItemDetailScreen(id: state.pathParameters['id']!),
    ),
    atlasFullScreenRoute(
      path: '/wardrobe/item/:id/edit',
      builder: (_, state) => EditItemScreen(id: state.pathParameters['id']!),
    ),
    atlasFullScreenRoute(
      path: AtlasRoutes.stylistNew,
      builder: (_, _) => const FeatureRecheck(
        feature: AppFeature.stylist,
        child: ChatScreen(chatKey: newChatKey),
      ),
    ),
    atlasFullScreenRoute(
      path: '/stylist/chat/:id',
      builder: (_, state) => FeatureRecheck(
        feature: AppFeature.stylist,
        child: ChatScreen(chatKey: state.pathParameters['id']!),
      ),
    ),
    atlasFullScreenRoute(
      path: '/outfits/item/:id',
      builder: (_, state) => OutfitDetailScreen(id: state.pathParameters['id']!),
    ),
    ...fullScreenRoutes,
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => PremiumKeeper(child: AtlasShell(navigationShell: navigationShell)),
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
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AtlasRoutes.profile,
              // Profile shows numbers from three other features; the app reads them.
              builder: (_, _) => Consumer(
                builder: (_, ref, _) => ProfileScreen(
                  counts: ref.watch(profileCountsProvider),
                  refreshCounts: ref.read(refreshProfileCountsProvider),
                  reminder: const ReminderSetting(),
                  premium: const PremiumProfileEntry(),
                ),
              ),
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
