import '../l10n/l10n.dart';
import '../session/signed_out_reason.dart';
import 'api_error_code.dart';
import 'api_failure.dart';

/// User-facing texts for failures, in the app's language. Never contains
/// exception text, URLs or tokens.
abstract final class UserMessages {
  static AppLocalizations get _l => AppStrings.current;

  static String get noNetwork => _l.errorNoNetwork;
  static String get apiUnreachable => _l.errorApiUnreachable;
  static String get timeout => _l.errorTimeout;
  static String get insecure => _l.errorInsecure;
  static String get cancelled => _l.errorCancelled;
  static String get unexpected => _l.errorUnexpected;
  static String get unexpectedError => _l.errorUnexpectedError;
  static String get generic => _l.errorGeneric;
  static String get signInRequired => _l.errorSignInRequired;

  static String get maintenance => _l.errorMaintenance;

  /// The owner switched the section off (FEATURE_DISABLED); the section's
  /// screen shows it in place of its action.
  static String get featureDisabled => _l.errorFeatureDisabled;

  /// A Premium-only section refused to a free user (PREMIUM_REQUIRED, B11).
  static String get premiumRequired => _l.errorPremiumRequired;

  /// The free wardrobe is full (WARDROBE_LIMIT_REACHED, B11), with the
  /// limit of its `limit` detail when the answer carries one.
  static String wardrobeLimitReached(ApiHttpFailure? f) {
    final limit = int.tryParse(f?.fieldErrors.where((e) => e.path == 'limit').firstOrNull?.message ?? '');
    return limit != null && limit > 0 ? _l.errorWardrobeLimitReached(limit) : _l.errorWardrobeLimitReachedPlain;
  }

  /// An admin blocked the account (docs/plan/B8.md, D5); the sign-in screen
  /// shows the support contacts with it.
  static String get accountBlocked => _l.errorAccountBlocked;
  static String get secureStorage => _l.errorSecureStorage;

  /// Explanation shown on the sign-in screen, or null when none is needed.
  static String? forSignedOut(SignedOutReason reason) => switch (reason) {
    SignedOutReason.none || SignedOutReason.loggedOut => null,
    SignedOutReason.expired => _l.signedOutExpired,
    SignedOutReason.revoked => _l.signedOutRevoked,
    SignedOutReason.reused => _l.signedOutReused,
    SignedOutReason.clientMismatch || SignedOutReason.raced || SignedOutReason.rejected => _l.signedOutEnded,
    SignedOutReason.storageUnavailable => _l.signedOutStorage,
    SignedOutReason.accountDeleted => _l.signedOutAccountDeleted,
    SignedOutReason.blocked => accountBlocked,
  };

  static String forHttp(ApiHttpFailure f) {
    final specific = switch (f.code) {
      ApiErrorCode.badRequest || ApiErrorCode.validationError => null,
      ApiErrorCode.unauthorized => _l.signedOutExpired,
      ApiErrorCode.forbidden => _l.errorForbidden,
      ApiErrorCode.notFound => _l.errorNotFound,
      ApiErrorCode.conflict => null,
      ApiErrorCode.payloadTooLarge => _l.errorPayloadTooLarge,
      ApiErrorCode.unsupportedMediaType || ApiErrorCode.unsupportedImageFormat => _l.errorUnsupportedImage,
      ApiErrorCode.invalidImage => _l.errorInvalidImage,
      ApiErrorCode.imageDimensions => _l.errorImageDimensions,
      ApiErrorCode.idempotencyKeyMismatch => _l.errorIdempotencyMismatch,
      ApiErrorCode.idempotencyInProgress => _l.errorIdempotencyInProgress,
      ApiErrorCode.rateLimited => _l.errorRateLimited,
      ApiErrorCode.internal => _l.errorInternal,
      ApiErrorCode.invalidToken ||
      ApiErrorCode.sessionExpired ||
      ApiErrorCode.sessionRevoked ||
      ApiErrorCode.refreshReused ||
      ApiErrorCode.clientMismatch => _l.signedOutEnded,
      ApiErrorCode.sessionRace => _l.errorSessionRace,
      ApiErrorCode.sessionBusy => _l.errorSessionBusy,
      ApiErrorCode.notAGarment => _l.errorNotAGarment,
      ApiErrorCode.aiQuotaExceeded => _l.errorAiQuota,
      ApiErrorCode.aiUnavailable => _l.errorAiUnavailable,
      ApiErrorCode.photoQualityTooLow => _l.errorPhotoQuality,
      ApiErrorCode.skinNotVisible => _l.errorSkinNotVisible,
      ApiErrorCode.analysisUnavailable => _l.errorAnalysisUnavailable,
      ApiErrorCode.resetTokenInvalid => _l.errorResetTokenInvalid,
      ApiErrorCode.passwordResetUnavailable => _l.errorPasswordResetUnavailable,
      ApiErrorCode.consentRequired => _l.errorConsentRequired,
      ApiErrorCode.appUpdateRequired => _l.errorAppUpdateRequired,
      ApiErrorCode.accountBlocked => accountBlocked,
      ApiErrorCode.maintenance => maintenance,
      ApiErrorCode.featureDisabled => featureDisabled,
      ApiErrorCode.phoneCodeInvalid => _l.errorPhoneCodeInvalid,
      ApiErrorCode.phoneCodeExpired => _l.errorPhoneCodeExpired,
      ApiErrorCode.phoneInUse => _l.errorPhoneInUse,
      ApiErrorCode.smsUnavailable => _l.errorSmsUnavailable,
      ApiErrorCode.emailCodeInvalid => _l.errorPhoneCodeInvalid,
      ApiErrorCode.emailCodeExpired => _l.errorEmailCodeExpired,
      ApiErrorCode.premiumRequired => premiumRequired,
      ApiErrorCode.wardrobeLimitReached => wardrobeLimitReached(f),
      ApiErrorCode.trialAlreadyUsed => _l.errorTrialAlreadyUsed,
      ApiErrorCode.subscriptionActive => _l.errorSubscriptionActive,
      ApiErrorCode.purchaseInvalid => _l.errorPurchaseInvalid,
      ApiErrorCode.purchaseInUse => _l.errorPurchaseInUse,
      ApiErrorCode.paymentUnavailable => _l.errorPaymentUnavailable,
      // The server's own text names the minimum (BA2's purchase check).
      ApiErrorCode.wardrobeTooSmall => null,
      // The admin panel's: the app has no call that answers it.
      ApiErrorCode.telegramUnavailable => null,
      ApiErrorCode.telegramSignInExpired => _l.errorTelegramSignInExpired,
      ApiErrorCode.telegramProofRequired => _l.errorTelegramProofRequired,
      ApiErrorCode.telegramNotLinked => _l.errorTelegramNotLinked,
      ApiErrorCode.telegramLinkExpired => _l.errorTelegramLinkExpired,
      ApiErrorCode.telegramAlreadyLinked => _l.errorTelegramAlreadyLinked,
      ApiErrorCode.telegramInUse => _l.errorTelegramInUse,
      ApiErrorCode.telegramLastSignIn => _l.errorTelegramLastSignIn,
      ApiErrorCode.methodProofRequired => _l.errorMethodProofRequired,
      ApiErrorCode.aiConsentRequired => _l.errorAiConsentRequired,
      ApiErrorCode.unknown => null,
    };
    if (specific != null) return specific;
    // Validation and conflict errors: the backend's own message is the most
    // specific (it is written for users), as long as it looks like one.
    final server = f.serverMessage?.trim();
    if (server != null && server.isNotEmpty && server.length <= 200 && !_looksTechnical(server)) return server;
    return generic;
  }

  static bool _looksTechnical(String s) =>
      RegExp(r'Exception|Error:|stack|\bat \S+\.\w+\(|https?://|[{}<>]').hasMatch(s);
}
