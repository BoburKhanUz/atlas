/// Every `ErrorResponse.code` of docs/api/openapi.json, plus [unknown] for
/// codes a newer backend may add. Wire names are the contract values.
enum ApiErrorCode {
  badRequest('BAD_REQUEST', ApiErrorKind.invalidRequest),
  validationError('VALIDATION_ERROR', ApiErrorKind.invalidRequest),
  unauthorized('UNAUTHORIZED', ApiErrorKind.unauthorized),
  forbidden('FORBIDDEN', ApiErrorKind.forbidden),
  notFound('NOT_FOUND', ApiErrorKind.notFound),
  conflict('CONFLICT', ApiErrorKind.conflict),
  payloadTooLarge('PAYLOAD_TOO_LARGE', ApiErrorKind.invalidImage),
  unsupportedMediaType('UNSUPPORTED_MEDIA_TYPE', ApiErrorKind.invalidImage),
  invalidImage('INVALID_IMAGE', ApiErrorKind.invalidImage),
  unsupportedImageFormat('UNSUPPORTED_IMAGE_FORMAT', ApiErrorKind.invalidImage),
  imageDimensions('IMAGE_DIMENSIONS', ApiErrorKind.invalidImage),
  idempotencyKeyMismatch('IDEMPOTENCY_KEY_MISMATCH', ApiErrorKind.idempotencyMismatch),
  idempotencyInProgress('IDEMPOTENCY_IN_PROGRESS', ApiErrorKind.inProgress),
  rateLimited('RATE_LIMITED', ApiErrorKind.rateLimited),
  internal('INTERNAL', ApiErrorKind.server),
  invalidToken('INVALID_TOKEN', ApiErrorKind.sessionTerminal),
  sessionExpired('SESSION_EXPIRED', ApiErrorKind.sessionTerminal),
  sessionRevoked('SESSION_REVOKED', ApiErrorKind.sessionTerminal),
  refreshReused('REFRESH_REUSED', ApiErrorKind.sessionTerminal),
  sessionRace('SESSION_RACE', ApiErrorKind.sessionRace),
  clientMismatch('CLIENT_MISMATCH', ApiErrorKind.sessionTerminal),
  sessionBusy('SESSION_BUSY', ApiErrorKind.sessionBusy),
  notAGarment('NOT_A_GARMENT', ApiErrorKind.invalidImage),
  aiQuotaExceeded('AI_QUOTA_EXCEEDED', ApiErrorKind.rateLimited),
  aiUnavailable('AI_UNAVAILABLE', ApiErrorKind.server),
  photoQualityTooLow('PHOTO_QUALITY_TOO_LOW', ApiErrorKind.invalidImage),
  skinNotVisible('SKIN_NOT_VISIBLE', ApiErrorKind.invalidImage),
  analysisUnavailable('ANALYSIS_UNAVAILABLE', ApiErrorKind.server),
  resetTokenInvalid('RESET_TOKEN_INVALID', ApiErrorKind.invalidRequest),
  passwordResetUnavailable('PASSWORD_RESET_UNAVAILABLE', ApiErrorKind.server),
  consentRequired('CONSENT_REQUIRED', ApiErrorKind.consentRequired),
  appUpdateRequired('APP_UPDATE_REQUIRED', ApiErrorKind.updateRequired),
  accountBlocked('ACCOUNT_BLOCKED', ApiErrorKind.accountBlocked),
  maintenance('MAINTENANCE', ApiErrorKind.maintenance),
  featureDisabled('FEATURE_DISABLED', ApiErrorKind.featureDisabled),
  phoneCodeInvalid('PHONE_CODE_INVALID', ApiErrorKind.invalidRequest),
  phoneCodeExpired('PHONE_CODE_EXPIRED', ApiErrorKind.invalidRequest),
  phoneInUse('PHONE_IN_USE', ApiErrorKind.conflict),
  smsUnavailable('SMS_UNAVAILABLE', ApiErrorKind.server),
  emailCodeInvalid('EMAIL_CODE_INVALID', ApiErrorKind.invalidRequest),
  emailCodeExpired('EMAIL_CODE_EXPIRED', ApiErrorKind.invalidRequest),
  premiumRequired('PREMIUM_REQUIRED', ApiErrorKind.premiumRequired),
  wardrobeLimitReached('WARDROBE_LIMIT_REACHED', ApiErrorKind.premiumRequired),
  trialAlreadyUsed('TRIAL_ALREADY_USED', ApiErrorKind.conflict),
  subscriptionActive('SUBSCRIPTION_ACTIVE', ApiErrorKind.conflict),
  purchaseInvalid('PURCHASE_INVALID', ApiErrorKind.invalidRequest),
  purchaseInUse('PURCHASE_IN_USE', ApiErrorKind.conflict),
  paymentUnavailable('PAYMENT_UNAVAILABLE', ApiErrorKind.server),
  wardrobeTooSmall('WARDROBE_TOO_SMALL', ApiErrorKind.conflict),
  telegramUnavailable('TELEGRAM_UNAVAILABLE', ApiErrorKind.server),
  telegramSignInExpired('TELEGRAM_SIGN_IN_EXPIRED', ApiErrorKind.invalidRequest),
  telegramProofRequired('TELEGRAM_PROOF_REQUIRED', ApiErrorKind.conflict),
  telegramNotLinked('TELEGRAM_NOT_LINKED', ApiErrorKind.conflict),
  telegramLinkExpired('TELEGRAM_LINK_EXPIRED', ApiErrorKind.invalidRequest),
  telegramAlreadyLinked('TELEGRAM_ALREADY_LINKED', ApiErrorKind.conflict),
  telegramInUse('TELEGRAM_IN_USE', ApiErrorKind.conflict),
  telegramLastSignIn('TELEGRAM_LAST_SIGN_IN', ApiErrorKind.conflict),
  methodProofRequired('METHOD_PROOF_REQUIRED', ApiErrorKind.forbidden),
  aiConsentRequired('AI_CONSENT_REQUIRED', ApiErrorKind.aiConsentRequired),
  unknown('', ApiErrorKind.unknown);

  const ApiErrorCode(this.wire, this.kind);

  /// The value in `ErrorResponse.code`.
  final String wire;
  final ApiErrorKind kind;

  static final _byWire = {for (final c in values) c.wire: c};

  static ApiErrorCode fromWire(String? value) => _byWire[value] ?? ApiErrorCode.unknown;

  /// Terminal session codes (client-recovery-vectors.json `terminalCodes`):
  /// delete the local tokens and show login; never retry, never call logout.
  bool get isTerminalSession => kind == ApiErrorKind.sessionTerminal;
}

/// How the app reacts to a backend error.
enum ApiErrorKind {
  /// 400 BAD_REQUEST / VALIDATION_ERROR — fix the input.
  invalidRequest(retryable: false),

  /// 401 UNAUTHORIZED — access token missing/expired: refresh (Phase 3.3).
  unauthorized(retryable: false),

  /// 403 — not allowed (e.g. cross-origin cookie request).
  forbidden(retryable: false),
  notFound(retryable: false),

  /// 409 CONFLICT, e.g. e-mail already registered.
  conflict(retryable: false),

  /// The image itself was rejected (format, size, dimensions, not decodable).
  invalidImage(retryable: false),

  /// Same Idempotency-Key, different payload: a client bug — start over with
  /// a new key.
  idempotencyMismatch(retryable: false),

  /// The same Idempotency-Key is still being processed — retry after
  /// Retry-After with the SAME key.
  inProgress(retryable: true),
  rateLimited(retryable: true),
  server(retryable: true),

  /// INVALID_TOKEN, SESSION_EXPIRED, SESSION_REVOKED, REFRESH_REUSED,
  /// CLIENT_MISMATCH.
  sessionTerminal(retryable: false),

  /// SESSION_RACE: retry per the recovery vectors (Phase 3.3).
  sessionRace(retryable: true),

  /// 503 SESSION_BUSY: retry after Retry-After.
  sessionBusy(retryable: true),

  /// 403 CONSENT_REQUIRED: the legal texts changed; nothing works until the
  /// user accepts them again (the consent screen).
  consentRequired(retryable: false),

  /// 426 APP_UPDATE_REQUIRED: this app is older than the server serves;
  /// nothing works until the user updates it (the update screen).
  updateRequired(retryable: false),

  /// 403 ACCOUNT_BLOCKED: an admin blocked the account. At sign-in it is the
  /// answer; at refresh or on a request of the session it ends the session
  /// like a terminal code ([SignedOutReason.blocked]: tokens deleted, no
  /// retry, no logout call). It is not one of the recovery vectors'
  /// `terminalCodes`, which are the 401 answers of the refresh.
  accountBlocked(retryable: false),

  /// 503 MAINTENANCE: the owner turned on the maintenance mode
  /// (docs/plan/P0-app-policy.md); every request but the exempt ones is
  /// refused until it ends (the maintenance screen, which checks again). Not
  /// retried automatically; the session is kept.
  maintenance(retryable: true),

  /// 503 FEATURE_DISABLED: the owner switched a section off in the admin
  /// panel (the stylist chat or the colour analysis; P1.4, see
  /// docs/architecture/mobile-app.md). Nothing was done or stored. Repeating it does not help until the
  /// owner switches the section on again: the section shows its notice.
  featureDisabled(retryable: false),

  /// 403 PREMIUM_REQUIRED or WARDROBE_LIMIT_REACHED (B11, docs/plan/B11.md):
  /// the section is Premium-only, or the free wardrobe is full. Repeating it
  /// cannot help: the section says so in place of its content or the upload
  /// is refused for good. While the owner's payments switch is on, the app
  /// offers its paywall (store purchases); it never points to the website's
  /// payment (store rules).
  premiumRequired(retryable: false),

  /// 403 AI_CONSENT_REQUIRED: the user has not given (or has withdrawn) one
  /// of the two AI consents (docs/plan/A1-adults-and-consents.md). Nothing
  /// was sent to the AI service or stored. The same request succeeds once
  /// both are given: what the user made is kept and tried again.
  aiConsentRequired(retryable: true),
  unknown(retryable: false);

  const ApiErrorKind({required this.retryable});

  /// Whether repeating the same request later can succeed.
  final bool retryable;
}
