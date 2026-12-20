import '../legal/legal_document_kind.dart';

/// Route paths: one per tab, the signed-out screens and onboarding.
/// Full-screen flows of later phases use [atlasFullScreenRoute]
/// (docs/architecture/mobile-app.md).
abstract final class AtlasRoutes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';
  static const login = '/login';
  static const register = '/register';

  /// Requests the e-mailed reset link (the link opens the web page that sets
  /// the new password; the app then signs in with it).
  static const forgotPassword = '/forgot-password';

  /// Sign-in with a phone number and an SMS code (M8): the number, then the
  /// code. Under [login], so back from either leads there.
  static const phoneSignIn = '/login/phone';
  static const phoneSignInCode = '/login/phone/code';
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

  /// The size passport (BA1): the people, adding one, changing one.
  static const profileSizes = '/profile/sizes';
  static const profileSizesNew = '/profile/sizes/new';
  static String profileSizesEdit(String id) => '/profile/sizes/person/$id';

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

  /// The legal documents: readable signed out too (the register screen links them).
  static const privacy = '/legal/privacy';
  static const terms = '/legal/terms';
  static String legal(LegalDocumentKind kind) => switch (kind) {
    LegalDocumentKind.privacy => privacy,
    LegalDocumentKind.terms => terms,
  };
}
