import 'package:atlas_api/atlas_api.dart'
    show ProfileTelegram, ProfileTelegramLinkVerifyRequest, TelegramCity, TelegramNotifications;

import '../../../core/links/telegram_url.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/telegram_link.dart';
import 'telegram_link_attempt.dart';

/// The Telegram account linked to the signed-in account
/// (`/api/v1/profile/telegram`, TG3). Each call is ONE request, never retried
/// automatically. Throws `ApiFailure`.
class TelegramLinkRepository {
  TelegramLinkRepository(this._client);
  final AtlasApiClient _client;

  Future<TelegramLink> get() async => _mapped(await _client.call((api) => api.getProfileApi().getProfileTelegram()));

  /// Begins a linking; [now] is when the answer's time starts to run.
  Future<TelegramLinkAttempt> start({required DateTime Function() now}) async {
    final answer = await _client.call((api) => api.getProfileApi().startProfileTelegramLink());
    final url = TelegramLinkAttempt.linkUrl(answer.url);
    if (url == null) throw const UnexpectedResponseFailure(reason: 'the link is not a linking in Telegram');
    return TelegramLinkAttempt(
      url: url,
      deadline: now().add(Duration(seconds: answer.expiresInSeconds)),
    );
  }

  /// The bot's [code] ends the linking this session began.
  Future<TelegramLink> verify(String code) async => _mapped(
    await _client.call(
      (api) => api.getProfileApi().verifyProfileTelegramLink(
        profileTelegramLinkVerifyRequest: ProfileTelegramLinkVerifyRequest((b) => b..code = code),
      ),
    ),
  );

  Future<TelegramLink> unlink() async =>
      _mapped(await _client.call((api) => api.getProfileApi().unlinkProfileTelegram()));

  /// Replaces all the settings. The city goes along only for the morning
  /// outfit.
  Future<TelegramLink> save(TelegramNoticeSettings settings) async {
    final city = settings.isOn(TelegramNotice.morningOutfit) ? settings.morningCity : null;
    return _mapped(
      await _client.call(
        (api) => api.getProfileApi().putProfileTelegramNotifications(
          telegramNotifications: TelegramNotifications(
            (b) => b
              ..newSignIn = settings.isOn(TelegramNotice.newSignIn)
              ..premium = settings.isOn(TelegramNotice.premium)
              ..garmentAnalysis = settings.isOn(TelegramNotice.garmentAnalysis)
              ..morningOutfit = settings.isOn(TelegramNotice.morningOutfit)
              ..morningTime = settings.morningTime
              ..morningCity = city == null ? null : TelegramCity.valueOf(city),
          ),
        ),
      ),
    );
  }

  static TelegramLink _mapped(ProfileTelegram t) {
    final offered = t.offered;
    final n = t.notifications;
    return TelegramLink(
      linked: t.linked,
      since: t.linkedAt?.toUtc(),
      blocked: t.blocked,
      bot: t.botUrl == null ? null : telegramUrl(t.botUrl!),
      canUnlink: t.canUnlink,
      offered: {
        if (offered.newSignIn) TelegramNotice.newSignIn,
        if (offered.premium) TelegramNotice.premium,
        if (offered.garmentAnalysis) TelegramNotice.garmentAnalysis,
        if (offered.morningOutfit) TelegramNotice.morningOutfit,
      },
      settings: n == null
          ? null
          : TelegramNoticeSettings(
              on: {
                if (n.newSignIn) TelegramNotice.newSignIn,
                if (n.premium) TelegramNotice.premium,
                if (n.garmentAnalysis) TelegramNotice.garmentAnalysis,
                if (n.morningOutfit) TelegramNotice.morningOutfit,
              },
              morningTime: n.morningTime,
              morningCity: n.morningCity?.name,
            ),
    );
  }
}
