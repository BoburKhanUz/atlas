import '../network/api_client.dart';
import 'app_policy.dart';

/// Reads what the server says about this app (`GET /api/v1/app/version`,
/// public, answered to every app and during maintenance).
class AppPolicyRepository {
  AppPolicyRepository(this._client, {this._onAnswer});
  final AtlasApiClient _client;

  /// Told every answer, whoever asked (the start check, the maintenance
  /// checks): the feature switches follow it without a request of their own.
  final void Function(AppPolicy policy)? _onAnswer;

  Future<AppPolicy> get() async {
    final r = await _client.call((api) => api.getServiceApi().getAppVersion());
    final m = r.maintenance;
    final f = r.features;
    final policy = AppPolicy(
      minimumVersion: r.minimumVersion,
      latestVersion: r.latestVersion,
      releaseNotes: _text(r.releaseNotes),
      storeUrl: r.storeUrl == null ? null : Uri.tryParse(r.storeUrl!),
      maintenance: m == null
          ? AppMaintenanceState.off
          : AppMaintenanceState(active: m.active, message: _text(m.message), endsAt: m.endsAt?.toUtc()),
      features: f == null
          ? AppFeatures.defaults
          // A way to sign in, Telegram's notifications or the buying check that is absent (an older server): off.
          : AppFeatures(
              stylist: f.stylist,
              colorProfile: f.colorProfile,
              smsSignIn: f.smsSignIn ?? false,
              emailSignIn: f.emailSignIn ?? false,
              telegramSignIn: f.telegramSignIn ?? false,
              telegramNotifications: f.telegramNotifications ?? false,
              buyingAdvisor: f.buyingAdvisor ?? false,
              demoSignIn: f.demoSignIn ?? false,
            ),
    );
    _onAnswer?.call(policy);
    return policy;
  }

  static String? _text(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
