import 'package:flutter/foundation.dart';

/// What the server says about this app (`GET /api/v1/app/version`,
/// docs/plan/P0-app-policy.md): the oldest version it serves, the released
/// version it offers, the store link, the maintenance mode and the sections
/// the owner switched off.
///
/// A server without the P0 policy answers only the minimum; every other
/// field is then absent and reads as "nothing to offer, no maintenance".
class AppPolicy {
  const AppPolicy({
    this.minimumVersion,
    this.latestVersion,
    this.releaseNotes,
    this.storeUrl,
    this.maintenance = AppMaintenanceState.off,
    this.features = AppFeatures.defaults,
  });

  /// The oldest version served to this app (x.y.z), or null: none refused.
  final String? minimumVersion;

  /// The released version (x.y.z), set only when this platform's release is
  /// out; an older app may offer the optional update.
  final String? latestVersion;

  /// The released version's notes, as the owner wrote them.
  final String? releaseNotes;

  /// This platform's store page, as the owner set it in the admin panel.
  final Uri? storeUrl;

  final AppMaintenanceState maintenance;

  /// The sections switched on; a server without the switches has all on.
  final AppFeatures features;
}

/// The maintenance mode as the server reports it.
class AppMaintenanceState {
  const AppMaintenanceState({required this.active, this.message, this.endsAt});

  static const off = AppMaintenanceState(active: false);

  /// In force now: mobile requests are answered 503 MAINTENANCE.
  final bool active;

  /// The owner's message for the maintenance screen.
  final String? message;

  /// The expected end (UTC); null: it lasts until it is turned off.
  final DateTime? endsAt;
}

/// A section the owner can switch off in the admin panel (P1.4). Off, it
/// stays in place with its notice and its action disabled; the conversations
/// already made can still be read.
enum AppFeature {
  /// New messages to the stylist.
  stylist,

  /// The colour profile: its page, the selfie and what is read of it. Off
  /// until the server says it is on; while off nothing of it is read, only
  /// deleting an earlier profile is offered.
  colorProfile,

  /// Sign-in with a phone number and an SMS code, and linking a number in
  /// the profile (M8). Unlike the others it is off until the server says it
  /// is on: hidden, not shown with a notice.
  smsSignIn,

  /// Sign-in with an e-mail address and an e-mailed code, and linking an
  /// address in the profile (AU). Off until the server says it can send mail,
  /// and hidden while off, like [smsSignIn].
  emailSignIn,

  /// Sign-in with a code from the Lookly Telegram bot (TG2). Off until the
  /// server says the bot is connected and switched on for this platform, and
  /// hidden while off, like [smsSignIn].
  telegramSignIn,

  /// Linking a Telegram account in the profile, and what the bot sends to it
  /// (TG3). Apart from [telegramSignIn]. Off until the server says the bot is
  /// connected and the notifications are switched on; while off nothing can be
  /// linked, but a linked account is still shown and can be unlinked.
  telegramNotifications,

  /// Checking a garment before buying it (BA2). Off until the server says it
  /// is on; while off its entry points are hidden, and the checks already
  /// made can still be read and deleted.
  buyingAdvisor,

  /// The store reviewers' sign-in to a demo account (RV): its line on the
  /// sign-in screens. Off until the server says it is on, and hidden while
  /// off, like [smsSignIn].
  demoSignIn,
}

/// Which [AppFeature]s are on.
@immutable
class AppFeatures {
  const AppFeatures({
    this.stylist = true,
    this.colorProfile = false,
    this.smsSignIn = false,
    this.emailSignIn = false,
    this.telegramSignIn = false,
    this.telegramNotifications = false,
    this.buyingAdvisor = false,
    this.demoSignIn = false,
  });

  /// What the app assumes until the server answers, and what an answer
  /// without `features` means: the stylist on; the colour profile and
  /// every way to sign in off, and Telegram's notifications and the buying
  /// check too.
  static const defaults = AppFeatures();

  final bool stylist;
  final bool colorProfile;
  final bool smsSignIn;
  final bool emailSignIn;
  final bool telegramSignIn;
  final bool telegramNotifications;
  final bool buyingAdvisor;
  final bool demoSignIn;

  bool isOn(AppFeature feature) => switch (feature) {
    AppFeature.stylist => stylist,
    AppFeature.colorProfile => colorProfile,
    AppFeature.smsSignIn => smsSignIn,
    AppFeature.emailSignIn => emailSignIn,
    AppFeature.telegramSignIn => telegramSignIn,
    AppFeature.telegramNotifications => telegramNotifications,
    AppFeature.buyingAdvisor => buyingAdvisor,
    AppFeature.demoSignIn => demoSignIn,
  };

  /// The same with [feature] off.
  AppFeatures without(AppFeature feature) => AppFeatures(
    stylist: stylist && feature != AppFeature.stylist,
    colorProfile: colorProfile && feature != AppFeature.colorProfile,
    smsSignIn: smsSignIn && feature != AppFeature.smsSignIn,
    emailSignIn: emailSignIn && feature != AppFeature.emailSignIn,
    telegramSignIn: telegramSignIn && feature != AppFeature.telegramSignIn,
    telegramNotifications: telegramNotifications && feature != AppFeature.telegramNotifications,
    buyingAdvisor: buyingAdvisor && feature != AppFeature.buyingAdvisor,
    demoSignIn: demoSignIn && feature != AppFeature.demoSignIn,
  );

  @override
  bool operator ==(Object other) =>
      other is AppFeatures &&
      other.stylist == stylist &&
      other.colorProfile == colorProfile &&
      other.smsSignIn == smsSignIn &&
      other.emailSignIn == emailSignIn &&
      other.telegramSignIn == telegramSignIn &&
      other.telegramNotifications == telegramNotifications &&
      other.buyingAdvisor == buyingAdvisor &&
      other.demoSignIn == demoSignIn;

  @override
  int get hashCode => Object.hash(
    stylist,
    colorProfile,
    smsSignIn,
    emailSignIn,
    telegramSignIn,
    telegramNotifications,
    buyingAdvisor,
    demoSignIn,
  );

  @override
  String toString() =>
      'AppFeatures(stylist: $stylist, colorProfile: $colorProfile, smsSignIn: $smsSignIn, '
      'emailSignIn: $emailSignIn, telegramSignIn: $telegramSignIn, telegramNotifications: $telegramNotifications, '
      'buyingAdvisor: $buyingAdvisor, demoSignIn: $demoSignIn)';
}
