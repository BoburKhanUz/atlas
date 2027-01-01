import '../legal/legal_document_kind.dart';

/// Route paths: one per tab, the signed-out screens and onboarding.
/// Full-screen flows of later phases use [atlasFullScreenRoute]
/// (docs/architecture/mobile-app.md).
abstract final class AtlasRoutes {
  static const splash = '/splash';
  static const onboarding = '/onboarding';

  /// Signing in with a code (docs/plan/AU-one-sign-in.md): the phone number
  /// (M8; the first screen while SMS sign-in is on, R3) or the e-mail
  /// address, then the code above it.
  static const phoneSignIn = '/phone';
  static const phoneSignInCode = '/phone/code';
  static const emailSignIn = '/email';
  static const emailSignInCode = '/email/code';

  /// Signing in through the Lookly Telegram bot (TG2): the first screen while
  /// it is the only way in, and the steps of a sign-in under way (the bot's
  /// code, then once the SMS code).
  static const telegramSignIn = '/telegram';
  static const telegramSignInCode = '/telegram/code';

  /// No way to sign in is known, or the server has none for now.
  static const signInClosed = '/sign-in/closed';

  /// The store reviewers' sign-in to a demo account (RV).
  static const demoSignIn = '/sign-in/demo';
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

  /// "Olishga arziydimi?" (BA2): a new check and the recent ones, one check,
  /// its correction.
  static const check = '/check';
  static String checkItem(String id) => '/check/item/$id';
  static String checkEdit(String id) => '/check/item/$id/edit';
  static const stylistChats = '/stylist/chats';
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

  /// "Kirish usullari" (AU): the account's phone number and e-mail address.
  static const profileSignInMethods = '/profile/sign-in';

  /// The proof before one of them changes (AP).
  static const profileMethodProof = '/profile/proof';

  /// The linked Telegram account and what the Lookly bot sends to it (TG3).
  static const profileTelegram = '/profile/telegram';

  /// Linking or changing the phone number (M8) or the e-mail address, then
  /// the code.
  static const profilePhone = '/profile/phone';
  static const profilePhoneCode = '/profile/phone/code';
  static const profileEmail = '/profile/email';
  static const profileEmailCode = '/profile/email/code';

  /// [profileEmail] with the account's own address, never confirmed, filled in.
  static const profileEmailConfirm = '$profileEmail?confirm=true';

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

  /// The legal documents: readable signed out too (the sign-in links them).
  static const privacy = '/legal/privacy';
  static const terms = '/legal/terms';
  static String legal(LegalDocumentKind kind) => switch (kind) {
    LegalDocumentKind.privacy => privacy,
    LegalDocumentKind.terms => terms,
  };
}
