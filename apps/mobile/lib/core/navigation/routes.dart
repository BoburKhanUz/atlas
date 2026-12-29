import '../legal/legal_document_kind.dart';

/// Route paths: one per tab, the signed-out screens and onboarding.
/// Full-screen flows of later phases use [atlasFullScreenRoute]
/// (docs/architecture/mobile-app.md).
abstract final class AtlasRoutes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const register = '/register';

  /// Registration's code step while the owner's e-mail code is on (B9),
  /// above the form.
  static const registerCode = '/register/code';

  /// The password reset by an e-mailed code (B9): the address, then the
  /// code and the new password above it.
  static const forgotPassword = '/forgot-password';
  static const forgotPasswordCode = '/forgot-password/code';

  /// Sign-in with a phone number and an SMS code (M8): the number, then the
  /// code above it. The first screen while SMS sign-in is on (R3).
  static const phoneSignIn = '/phone';
  static const phoneSignInCode = '/phone/code';
  static const home = '/home';
  static const wardrobe = '/wardrobe';
  static const outfits = '/outfits';
  static const stylist = '/stylist';
  static const profile = '/profile';

  /// Full-screen flows (above the tab shell).
  static const wardrobeAdd = '/wardrobe/add';
  static String wardrobeItem(String id) => '/wardrobe/item/$id';
  static String wardrobeItemEdit(String id) => '/wardrobe/item/$id/edit';
  static String outfitDetail(String id) => '/outfits/item/$id';
  static const stylistNew = '/stylist/new';
  static const profileEdit = '/profile/edit';
  static const profileColor = '/profile/color';
  static const profileColorAnalyze = '/profile/color/analyze';
  static const profileDelete = '/profile/delete';
  static const profileAbout = '/profile/about';
  static const profileStats = '/profile/stats';

  /// The consents to AI processing and the transfer abroad (A1).
  static const profileConsents = '/profile/consents';

  /// The Premium offer (B11): what Premium gives, the store's prices, the
  /// trial and the restore. Reached only while the owner's payments switch
  /// is on.
  static const premium = '/premium';

  /// Changing the password (the present one asked), and from there the
  /// reset by code for a user who forgot it (B9).
  static const profilePassword = '/profile/password';
  static const profilePasswordReset = '/profile/password/reset';
  static const profilePasswordResetCode = '/profile/password/reset/code';

  /// Linking a phone number to the account (M8): the number, then the code.
  static const profilePhone = '/profile/phone';
  static const profilePhoneCode = '/profile/phone/code';
  static String stylistChat(String id) => '/stylist/chat/$id';

  /// The changed legal texts to accept before anything else (ConsentGate).
  static const consent = '/consent';

  /// This app is older than the server serves: update it (AppUpdateGate).
  static const update = '/update';

  /// The owner's maintenance mode is on: wait (MaintenanceGate).
  static const maintenance = '/maintenance';

  /// The intro slides on an install's first launch (IntroGate).
  static const intro = '/intro';

  /// The language screen on an install's first launch, before the intro
  /// slides (AppLanguageController, M3).
  static const language = '/language';

  /// The app's language in the profile (M3).
  static const profileLanguage = '/profile/language';

  /// The legal documents: readable signed out too (the register screen links them).
  static const privacy = '/legal/privacy';
  static const terms = '/legal/terms';
  static String legal(LegalDocumentKind kind) => switch (kind) {
    LegalDocumentKind.privacy => privacy,
    LegalDocumentKind.terms => terms,
  };
}
