import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:atlas_mobile/app/reminder/reminder_controller.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/feature_switches.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/language/app_language_controller.dart';
import 'package:atlas_mobile/core/language/providers.dart';
import 'package:atlas_mobile/core/legal/consent_gate.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/network/api_client.dart';
import 'package:atlas_mobile/core/network/connectivity.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:atlas_mobile/core/session/session_controller.dart';
import 'package:atlas_mobile/core/session/session_interceptor.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/core/session/token_store.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/intro/intro_gate.dart';
import 'package:atlas_mobile/features/intro/providers.dart';
import 'package:atlas_mobile/features/onboarding/data/onboarding_marker_store.dart';
import 'package:atlas_mobile/features/premium/providers.dart';
import 'package:atlas_mobile/features/update/app_update_gate.dart';
import 'package:atlas_mobile/features/update/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/misc.dart' show Override;

import 'fake_http.dart';
import 'fake_location.dart';
import 'fake_reminders.dart';
import 'premium_fixtures.dart';

/// Test tokens, assembled at runtime (no realistic token literals in the
/// sources). Each is unique and easy to grep for in captured logs.
String testToken(String kind, int n) => ['tst', kind, 'value', '$n'].join('-');
String access(int n) => testToken('acc', n);
String refresh(int n) => testToken('ref', n);

final t0 = DateTime.utc(2026, 10, 5, 10);

Map<String, Object?> sessionUserJson() => {'id': 'u1', 'email': 'a@test.local', 'phone': null, 'name': null};

/// A mobile auth body (a sign-in or refresh) for pair [n].
Map<String, Object?> pairJson(
  int n, {
  DateTime? issuedAt,
  Duration accessTtl = const Duration(minutes: 15),
  Duration refreshTtl = const Duration(days: 30),
  DateTime? sessionExpiresAt,
}) {
  final at = issuedAt ?? t0;
  return {
    'user': sessionUserJson(),
    'accessToken': access(n),
    'accessTokenExpiresAt': at.add(accessTtl).toIso8601String(),
    'refreshToken': refresh(n),
    'refreshTokenExpiresAt': at.add(refreshTtl).toIso8601String(),
    'sessionExpiresAt': (sessionExpiresAt ?? t0.add(const Duration(days: 90))).toIso8601String(),
  };
}

SessionTokens pair(
  int n, {
  DateTime? issuedAt,
  Duration accessTtl = const Duration(minutes: 15),
  Duration refreshTtl = const Duration(days: 30),
  DateTime? sessionExpiresAt,
  String? name,
}) {
  final at = issuedAt ?? t0;
  return SessionTokens(
    user: SessionUser(id: 'u1', email: 'a@test.local', name: name),
    accessToken: access(n),
    accessTokenExpiresAt: at.add(accessTtl),
    refreshToken: refresh(n),
    refreshTokenExpiresAt: at.add(refreshTtl),
    sessionExpiresAt: sessionExpiresAt ?? t0.add(const Duration(days: 90)),
  );
}

/// A pair that is valid right now on the real clock (widget tests that use
/// the production providers).
SessionTokens livePair(int n) {
  final now = DateTime.now().toUtc();
  return pair(n, issuedAt: now, sessionExpiresAt: now.add(const Duration(days: 90)));
}

/// In-memory stand-in for the Keystore/Keychain with switchable failures.
class MemorySecureStore implements SecureKeyValueStore {
  final values = <String, String>{};
  final ops = <String>[];
  bool failReads = false;
  bool failWrites = false;
  bool failDeletes = false;

  /// Simulates a platform that "succeeds" but stores nothing.
  bool dropWrites = false;

  /// Reads of these keys wait until the test releases them (a slow store).
  final readGates = <String, Gate>{};

  /// The same for writes: the value is there once released.
  final writeGates = <String, Gate>{};

  @override
  Future<String?> read(String key) async {
    ops.add('read');
    if (readGates[key] case final gate?) await gate.future;
    if (failReads) throw StateError('keystore unavailable');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    ops.add('write');
    if (writeGates[key] case final gate?) await gate.future;
    if (failWrites) throw StateError('keystore unavailable');
    if (!dropWrites) values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    ops.add('delete');
    if (failDeletes) throw StateError('keystore unavailable');
    values.remove(key);
  }

  SessionTokens? get stored {
    final raw = values[TokenStore.key];
    return raw == null ? null : SessionTokens.decode(raw);
  }

  void put(SessionTokens tokens) => values[TokenStore.key] = tokens.encode();
}

/// A server reply that can be held back until the test releases it.
class Gate {
  final _completer = Completer<void>();
  void open() => _completer.complete();
  Future<void> get future => _completer.future;
}

/// A fake backend routed by path. Each path has a reply script (one reply
/// per call, the last one repeats) or a handler.
class FakeBackend implements HttpClientAdapter {
  final sent = <SentRequest>[];
  final scripts = <String, List<FakeReply>>{};
  final handlers = <String, FutureOr<FakeReply> Function(SentRequest request)>{};
  final _calls = <String, int>{};

  /// The items the server's background analysis made of accepted uploads
  /// ([AcceptedReply]), by id: GET /wardrobe/items/{id} answers them when
  /// that path has no script or handler of its own.
  final analysed = <String, Map<String, Object?>>{};

  /// Held replies for a path (completed by the test).
  final gates = <String, Gate>{};

  /// Held request bodies for a path: only the first part of the body is
  /// taken until the test opens the gate. A request cancelled meanwhile never
  /// arrives (it is not in [sent]).
  final bodyGates = <String, Gate>{};

  /// Runs before a reply for a path is returned (e.g. "another isolate
  /// stored a newer pair while this refresh was in flight").
  final sideEffects = <String, void Function(int call)>{};

  /// Sets the reply script of [path] (restarting at its first reply).
  void script(String path, List<FakeReply> replies) {
    scripts[path] = replies;
    _calls[path] = 0;
  }

  List<SentRequest> to(String path) => sent.where((r) => r.uri.path == path).toList();
  int calls(String path) => to(path).length;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final bytes = <int>[];
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        bytes.addAll(chunk);
        if (bodyGates[options.uri.path] case final gate?) {
          await Future.any([gate.future, ?cancelFuture]);
        }
      }
    }
    final request = SentRequest(options, Uint8List.fromList(bytes));
    sent.add(request);
    final path = options.uri.path;
    final call = _calls[path] = (_calls[path] ?? 0) + 1;
    final gate = gates[path];
    if (gate != null) {
      if (cancelFuture != null) {
        await Future.any([gate.future, cancelFuture]);
      } else {
        await gate.future;
      }
    }
    sideEffects[path]?.call(call);
    final FakeReply reply;
    final handler = handlers[path];
    if (handler != null) {
      reply = await handler(request);
    } else {
      final list = scripts[path];
      final item = path.startsWith('${P.wardrobe}/') ? analysed[path.substring(P.wardrobe.length + 1)] : null;
      if ((list == null || list.isEmpty) && item != null && options.method == 'GET') {
        reply = JsonReply(200, {'item': item});
      } else {
        if (list == null || list.isEmpty) throw StateError('no reply scripted for $path');
        reply = list[(call - 1).clamp(0, list.length - 1)];
      }
    }
    if (reply is AcceptedReply) analysed[reply.id] = reply.item;
    switch (reply) {
      case TransportFailure(:final type, :final error):
        throw DioException(requestOptions: options, type: type, error: error);
      case JsonReply(:final status, :final body, :final headers):
        return ResponseBody.fromString(
          body == null ? '' : jsonEncode(body),
          status,
          headers: {
            Headers.contentTypeHeader: ['application/json; charset=utf-8'],
            for (final h in headers.entries) h.key.toLowerCase(): [h.value],
          },
        );
      case BytesReply(:final status, :final bytes, :final contentType):
        return ResponseBody.fromBytes(
          bytes,
          status,
          headers: {
            Headers.contentTypeHeader: [contentType],
          },
        );
      case RawReply(:final status, :final text, :final contentType):
        return ResponseBody.fromString(
          text,
          status,
          headers: {
            Headers.contentTypeHeader: [contentType],
          },
        );
    }
  }

  @override
  void close({bool force = false}) {}
}

/// A 202 answer to an upload: the upload, analysing. The server's
/// background analysis then makes [item] of it: the uploads list (empty by
/// default) no longer has it and GET /wardrobe/items/{id} answers [item]
/// ([FakeBackend.analysed]).
class AcceptedReply extends JsonReply {
  AcceptedReply(this.id, this.item, {super.headers}) : super(202, {'upload': acceptedUploadJson(id)});
  final String id;
  final Map<String, Object?> item;
}

/// A contract upload ([state] analysing unless given).
Map<String, Object?> acceptedUploadJson(String id, {String state = 'analysing', String? reason, String? message}) => {
  'id': id,
  'state': state,
  'reason': reason,
  'message': message,
  'image': {
    'id': 'img-$id',
    'url': 'http://api.test/api/v1/media/$id/display.webp?exp=1&sig=a',
    'thumbnailUrl': 'http://api.test/api/v1/media/$id/thumb.webp?exp=1&sig=a',
    'urlExpiresAt': '2099-01-01T00:00:00.000Z',
    'isPrimary': true,
    'width': 800,
    'height': 1000,
  },
  'createdAt': '2026-10-05T10:00:00.000Z',
  'updatedAt': '2026-10-05T10:00:00.000Z',
};

/// Paths of the contract.
abstract final class P {
  static const refresh = '/api/v1/auth/refresh';
  static const logout = '/api/v1/auth/logout';
  static const me = '/api/v1/auth/me';
  static const wardrobe = '/api/v1/wardrobe/items';
  static const wardrobeStats = '/api/v1/wardrobe/stats';
  static const uploads = '/api/v1/wardrobe/uploads';
  static String retryUpload(String id) => '/api/v1/wardrobe/uploads/$id/retry';
  static const checks = '/api/v1/purchase-checks';
  static String check(String id) => '$checks/$id';
  static String checkRetry(String id) => '$checks/$id/retry';
  static String checkAdd(String id) => '$checks/$id/wardrobe';
  static const weather = '/api/v1/weather/current';
  static const outfits = '/api/v1/outfits';
  static const generate = '/api/v1/outfits/generate';
  static String pick(String id) => '/api/v1/outfits/picks/$id';
  static const calendar = '/api/v1/calendar';
  static String calendarDay(String date) => '/api/v1/calendar/$date';
  static const chat = '/api/v1/stylist/chat';
  static const conversations = '/api/v1/stylist/conversations';
  static String answerOutfit(String messageId) => '/api/v1/stylist/messages/$messageId/outfit';
  static String retry(String messageId) => '/api/v1/stylist/messages/$messageId/retry';
  static const profile = '/api/v1/profile';
  static const colorProfile = '/api/v1/color-profile';
  static const aiReports = '/api/v1/ai-reports';
  static const analyze = '/api/v1/color-profile/analyze';
  static const account = '/api/v1/account';
  static const legal = '/api/v1/legal';
  static const legalConsent = '/api/v1/legal/consent';
  static const consents = '/api/v1/consents';
  static String consent(String kind) => '/api/v1/consents/$kind';
  static const emailCode = '/api/v1/auth/email/code';
  static const emailVerify = '/api/v1/auth/email/verify';
  static const emailLinkCode = '/api/v1/profile/email/code';
  static const emailLinkVerify = '/api/v1/profile/email/verify';
  static const demoLogin = '/api/v1/auth/demo/login';
  static const phoneCode = '/api/v1/auth/phone/code';
  static const phoneVerify = '/api/v1/auth/phone/verify';
  static const phoneLinkCode = '/api/v1/profile/phone/code';
  static const phoneLinkVerify = '/api/v1/profile/phone/verify';
  static const telegramStart = '/api/v1/auth/telegram/start';
  static const telegramVerify = '/api/v1/auth/telegram/verify';
  static const telegramSmsCode = '/api/v1/auth/telegram/sms-code';
  static const telegramSmsVerify = '/api/v1/auth/telegram/sms-verify';
  static const methodProof = '/api/v1/profile/method-proof';
  static const methodProofCode = '/api/v1/profile/method-proof/code';
  static const methodProofVerify = '/api/v1/profile/method-proof/verify';
  static const signOutOthers = '/api/v1/profile/sign-out-others';
  static const profileTelegram = '/api/v1/profile/telegram';
  static const telegramLink = '/api/v1/profile/telegram/link';
  static const telegramLinkVerify = '/api/v1/profile/telegram/link/verify';
  static const telegramNotifications = '/api/v1/profile/telegram/notifications';
  static const subscription = '/api/v1/subscription';
  static const trial = '/api/v1/subscription/trial';
  static const googlePurchase = '/api/v1/subscription/google';
  static const applePurchase = '/api/v1/subscription/apple';
  static const restorePurchases = '/api/v1/subscription/restore';
}

/// GET /api/v1/legal: both documents, one section each (a paragraph and a
/// list item).
Map<String, Object?> legalJson({String version = '2026-10-17-draft', bool draft = true}) => {
  'version': version,
  'effectiveDate': '2026-10-17',
  'draft': draft,
  'documents': [
    for (final (id, title) in [('privacy', 'Maxfiylik siyosati'), ('terms', 'Foydalanish shartlari')])
      {
        'id': id,
        'title': title,
        'sections': [
          {
            'heading': '$title: asosiy qoida',
            'paragraphs': ['$title matni.', '• $title bandi'],
          },
        ],
      },
  ],
};

/// GET /api/v1/profile/telegram; linked when [settings] are given.
/// `GET /profile/method-proof` (AP): what can prove a way to sign in.
Map<String, Object?> methodProofJson({
  bool required = true,
  String? phone = '+998935550011',
  String? email = 'eski@test.local',
  bool telegram = false,
}) => {'required': required, 'phone': phone, 'email': email, 'telegram': telegram};

Map<String, Object?> methodProofCodeJson(String channel, String sentTo) => {
  'channel': channel,
  'sentTo': sentTo,
  'expiresInSeconds': 300,
  'resendAfterSeconds': 60,
};

Map<String, Object?> profileTelegramJson({
  Map<String, Object?>? settings,
  bool blocked = false,
  bool canUnlink = true,
  String? botUrl = 'https://t.me/lookly_bot',
  bool newSignIn = true,
  bool premium = true,
  bool garmentAnalysis = true,
  bool morningOutfit = true,
}) => {
  'linked': settings != null,
  'linkedAt': settings == null ? null : '2026-10-02T06:30:00.000Z',
  'blocked': blocked,
  'botUrl': botUrl,
  'canUnlink': settings != null && canUnlink,
  'offered': {
    'newSignIn': newSignIn,
    'premium': premium,
    'morningOutfit': morningOutfit,
    'garmentAnalysis': garmentAnalysis,
  },
  'notifications': settings,
};

/// POST /api/v1/profile/telegram/link.
Map<String, Object?> telegramLinkStartJson([int n = 1]) => {
  'url': 'https://t.me/lookly_bot?start=ln_secret-$n',
  'expiresInSeconds': 900,
};

/// What the bot sends: the server's own start, unless said otherwise.
Map<String, Object?> telegramNoticesJson({
  bool newSignIn = true,
  bool premium = true,
  bool garmentAnalysis = false,
  bool morningOutfit = false,
  String morningTime = '08:00',
  String? morningCity,
}) => {
  'newSignIn': newSignIn,
  'premium': premium,
  'garmentAnalysis': garmentAnalysis,
  'morningOutfit': morningOutfit,
  'morningTime': morningTime,
  'morningCity': morningCity,
};

/// GET /api/v1/profile of user u1 (no name, no preferences).
Map<String, Object?> defaultProfileJson() => {
  'user': {
    'id': 'u1',
    'email': 'a@test.local',
    'phone': null,
    'name': null,
    'createdAt': '2026-10-01T00:00:00.000Z',
    'profile': null,
    'preferences': null,
  },
  'profile': null,
  'preferences': null,
};

/// PATCH /api/v1/profile answered as B10's server does: user u1 with the
/// language [r] sent, or none when [r] sent none (as an older server, which
/// ignored the field, answered).
JsonReply profilePatchReply(SentRequest r) {
  final body = jsonDecode(r.bodyText) as Map<String, Object?>;
  return JsonReply(200, {
    'user': {
      ...defaultProfileJson()['user']! as Map<String, Object?>,
      if (body['language'] case final String language) 'language': language,
    },
  });
}

/// An `EmailCodeResponse`: a code on its way to [email].
Map<String, Object?> emailCodeJson(String email, {int resendAfterSeconds = 60, int expiresInSeconds = 600}) => {
  'email': email,
  'expiresInSeconds': expiresInSeconds,
  'resendAfterSeconds': resendAfterSeconds,
};

/// GET /api/v1/consents: each AI consent given on 1 December 2026, or never.
Map<String, Object?> consentsJson({bool ai = true, bool abroad = true, String? withdrawnAt}) => {
  'consents': [
    for (final (kind, granted) in [('ai_processing', ai), ('cross_border', abroad)])
      {
        'kind': kind,
        'granted': granted,
        'version': granted || withdrawnAt != null ? '2026-10-17-draft' : null,
        'grantedAt': granted || withdrawnAt != null ? '2026-12-01T07:00:00.000Z' : null,
        'withdrawnAt': granted ? null : withdrawnAt,
      },
  ],
};

Map<String, Object?> meJson({bool consentRequired = false, String? ageStatus = 'ok'}) => {
  'user': {'id': 'u1', 'email': 'a@test.local', 'phone': null, 'name': null, 'createdAt': '2026-10-01T00:00:00.000Z'},
  'consentRequired': consentRequired,
  'ageStatus': ?ageStatus,
};

/// The real session stack (controller + interceptors + generated client)
/// against [FakeBackend], with fake time.
class SessionHarness {
  /// The phone's notifications (the morning reminder).
  final reminders = FakeReminderNotifications();

  SessionHarness({SessionTokens? stored, bool online = true, this.startupWait = const Duration(seconds: 8)})
    : network = FakeNetwork(online: online) {
    if (stored != null) kv.put(stored);
    // Opening the Wardrobe tab lists items: an empty wardrobe by default.
    backend.script(P.wardrobe, [
      JsonReply(200, {'items': <Object>[], 'nextCursor': null}),
    ]);
    // Accepted uploads are analysed at once: none is left in the list.
    backend.script(P.uploads, [
      JsonReply(200, {'uploads': <Object>[], 'hasMore': false}),
    ]);
    // No purchase checks yet (BA2).
    backend.script(P.checks, [
      JsonReply(200, {'checks': <Object>[], 'remainingToday': 5}),
    ]);
    // Opening the Stylist tab lists conversations: none by default.
    backend.script(P.conversations, [
      JsonReply(200, {'conversations': <Object>[]}),
    ]);
    // Opening the Profile tab reads the profile and the colour profile.
    backend.script(P.profile, [JsonReply(200, defaultProfileJson())]);
    backend.script(P.colorProfile, [
      JsonReply(200, {'status': 'not_analyzed', 'colorProfile': null, 'message': 'Selfie yuklang.'}),
    ]);
    // No Telegram account is linked, and the notifications are switched off.
    backend.script(P.profileTelegram, [
      JsonReply(
        200,
        profileTelegramJson(
          botUrl: null,
          newSignIn: false,
          premium: false,
          garmentAnalysis: false,
          morningOutfit: false,
        ),
      ),
    ]);
    // The consent screen and the legal pages read the documents.
    backend.script(P.legal, [JsonReply(200, legalJson())]);
    // Both AI consents given: the AI functions go straight ahead.
    backend.script(P.consents, [JsonReply(200, consentsJson())]);
    // The signed-in app reads the user's Premium (B11): the payments switch
    // is off by default, as at release.
    backend.script(P.subscription, [JsonReply(200, subscriptionJson())]);
    store = TokenStore(kv);
    final config = AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: 'http://api.test');
    session = SessionController(
      config: config,
      store: store,
      network: network,
      reachability: reachability,
      acceptLanguage: () => language.value.name,
      adapter: backend,
      sleep: _sleep,
      monotonicNow: () => now,
      clock: () => wall,
      random: Random(7),
      deviceName: 'Test device',
      startupWait: startupWait,
      updateRefusals: updateRefusals,
      maintenanceRefusals: maintenanceRefusals,
    );
    dio = buildAtlasDio(
      config: config,
      tokens: session,
      reachability: reachability,
      acceptLanguage: () => language.value.name,
      adapter: backend,
      sleep: _sleep,
      monotonicNow: () => now,
      session: (dio) => AtlasSessionInterceptor(session, dio),
    );
    client = AtlasApiClient(
      dio: dio,
      network: network,
      consentRefusals: consentRefusals,
      updateRefusals: updateRefusals,
      maintenanceRefusals: maintenanceRefusals,
      premiumRefusals: premiumRefusals,
      aiConsentRefusals: aiConsentRefusals,
    );
  }

  final backend = FakeBackend();
  final kv = MemorySecureStore();

  /// The phone's store (Google Play by default); never the plugin in tests.
  final billing = FakeStoreBilling();

  /// The app's language (Accept-Language of every request).
  final language = CurrentLanguage();

  /// Device location (never the platform plugin in tests): permission not
  /// asked yet, so nothing prompts unless a test says so.
  final locator = FakeLocator();
  final reachability = ApiReachability();
  final consentRefusals = RefusalSignal();
  final updateRefusals = RefusalSignal();
  final maintenanceRefusals = RefusalSignal();
  final premiumRefusals = RefusalSignal();
  final aiConsentRefusals = RefusalSignal();
  final FakeNetwork network;
  final Duration startupWait;
  late final TokenStore store;
  late final SessionController session;
  late final Dio dio;
  late final AtlasApiClient client;

  Duration now = Duration.zero;
  DateTime wall = t0;
  final sleeps = <Duration>[];

  Future<void> _sleep(Duration d) async {
    sleeps.add(d);
    now += d;
    wall = wall.add(d);
  }

  /// Moves both clocks forward.
  void advance(Duration d) {
    now += d;
    wall = wall.add(d);
  }

  Future<Object> getMe() => client.call((api) => api.getAuthApi().getMe());

  /// Runs [getMe] and returns the result or the thrown failure.
  Future<Object> tryMe() async {
    try {
      return await getMe();
    } on Object catch (e) {
      return e;
    }
  }

  /// Bearer values the backend saw on a path, in order.
  List<Object?> bearers(String path) => backend.to(path).map((r) => r.header('Authorization')).toList();

  /// `refreshToken` values presented to POST /auth/refresh, in order.
  List<String?> presentedRefreshTokens() => backend
      .to(P.refresh)
      .map((r) => (jsonDecode(r.bodyText) as Map<String, Object?>)['refreshToken'] as String?)
      .toList();
}

/// The colour profile switched on from the start: it ships off
/// ([AppFeatures.defaults]) and only the server's answer switches it on.
class ColorProfileOnSwitches extends FeatureSwitches {
  @override
  AppFeatures build() => const AppFeatures(colorProfile: true);
}

/// Provider overrides that run the whole app on [h]: its session, secure
/// storage, Dio and API client (all against [FakeBackend]). With
/// [onboarded], user u1 already has the "onboarding completed" marker. The
/// consent check answers [consentRequired] at once (no request); null asks
/// the backend (GET /api/v1/auth/me) like the app does.
/// The update check only turns e-mail sign-in on (SMS off), so a signed-out
/// app opens on the e-mail screen, unless [realUpdateCheck]: then it asks
/// the backend (GET /api/v1/app/version) like the app does. The intro slides
/// count as seen unless [showIntro]. The app's language is [language], chosen
/// on this install and already in u1's profile; null leaves it unchosen (the
/// language screen comes first), with [deviceLocale] as the phone's.
List<Override> appOverrides(
  SessionHarness h, {
  bool onboarded = true,
  bool? consentRequired = false,
  bool realUpdateCheck = false,
  bool showIntro = false,
  bool reminderCard = false,
  bool colorProfile = false,
  Future<void> Function(Duration)? uploadSleep,
  AppLanguage? language = AppLanguage.uz,
  Locale deviceLocale = const Locale('en', 'US'),
}) {
  if (onboarded) markOnboarded(h.kv);
  if (language != null) {
    h.kv.values.putIfAbsent(AppLanguageController.storageKey, () => language.name);
    h.kv.values.putIfAbsent(LocalUserData.languageSyncedKey('u1'), () => language.name);
  }
  // Home's one-off reminder card counts as answered (reminder off), as the
  // intro slides count as seen; the reminder's own tests ask for it.
  if (!reminderCard) {
    h.kv.values.putIfAbsent(
      LocalUserData.reminderKey('u1'),
      () => '{"v":1,"enabled":false,"minutes":480,"cardDone":true}',
    );
  }

  return [
    if (colorProfile) featureSwitchesProvider.overrideWith(ColorProfileOnSwitches.new),
    // The intro slides count as seen, in a store of their own: h.kv holds
    // only what the app under test writes.
    if (!showIntro)
      introGateProvider.overrideWith((ref) {
        final gate = IntroGate(store: MemorySecureStore()..values[IntroGate.storageKey] = 'seen', session: h.session);
        ref.onDispose(gate.dispose);
        return gate;
      }),
    if (!realUpdateCheck)
      appUpdateGateProvider.overrideWith((ref) {
        final gate = AppUpdateGate(
          check: () async {
            // As the real answer: never while the providers are being built.
            await Future<void>.value();
            final answer = AppFeatures(colorProfile: colorProfile, emailSignIn: true);
            if (ref.mounted) ref.read(featureSwitchesProvider.notifier).apply(answer);
            return const AppPolicy();
          },
          refusals: h.updateRefusals.stream,
        );
        ref.onDispose(gate.dispose);
        return gate;
      }),
    if (consentRequired != null)
      consentGateProvider.overrideWith((ref) {
        final gate = ConsentGate(
          session: h.session,
          standing: () async => AccountStanding(consentRequired: consentRequired),
          refusals: h.consentRefusals.stream,
        );
        ref.onDispose(gate.dispose);
        return gate;
      }),
    environmentConfigProvider.overrideWithValue(
      AtlasEnvironmentConfig.fromValues(environment: 'development', apiBaseUrl: 'http://api.test'),
    ),
    deviceNetworkProvider.overrideWithValue(h.network),
    currentLanguageProvider.overrideWithValue(h.language),
    deviceLocaleProvider.overrideWithValue(deviceLocale),
    sessionControllerProvider.overrideWithValue(h.session),
    // The morning reminder schedules on a fake: no plugin in tests.
    reminderNotificationsProvider.overrideWithValue(h.reminders),
    // The store sells through a fake: no platform channels in tests.
    storeBillingProvider.overrideWithValue(h.billing),
    secureKeyValueStoreProvider.overrideWithValue(h.kv),
    dioProvider.overrideWithValue(h.dio),
    consentRefusalsProvider.overrideWithValue(h.consentRefusals),
    updateRefusalsProvider.overrideWithValue(h.updateRefusals),
    maintenanceRefusalsProvider.overrideWithValue(h.maintenanceRefusals),
    premiumRefusalsProvider.overrideWithValue(h.premiumRefusals),
    aiConsentRefusalsProvider.overrideWithValue(h.aiConsentRefusals),
    atlasApiClientProvider.overrideWithValue(h.client),
    deviceLocatorProvider.overrideWithValue(h.locator),
    // The waits for a running duplicate upload (IDEMPOTENCY_IN_PROGRESS) end at once.
    uploadSleepProvider.overrideWithValue(uploadSleep ?? (_) async {}),
  ];
}

void markOnboarded(MemorySecureStore kv, [String userId = 'u1']) =>
    kv.values[OnboardingMarkerStore.keyFor(userId)] = OnboardingMarker.completed.name;
