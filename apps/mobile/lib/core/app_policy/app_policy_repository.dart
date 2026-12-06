import '../network/api_client.dart';
import 'app_policy.dart';

/// Reads what the server says about this app (`GET /api/v1/app/version`,
/// public, answered to every app and during maintenance).
class AppPolicyRepository {
  AppPolicyRepository(this._client);
  final AtlasApiClient _client;

  Future<AppPolicy> get() async {
    final r = await _client.call((api) => api.getServiceApi().getAppVersion());
    final m = r.maintenance;
    return AppPolicy(
      minimumVersion: r.minimumVersion,
      latestVersion: r.latestVersion,
      releaseNotes: _text(r.releaseNotes),
      storeUrl: r.storeUrl == null ? null : Uri.tryParse(r.storeUrl!),
      maintenance: m == null
          ? AppMaintenanceState.off
          : AppMaintenanceState(active: m.active, message: _text(m.message), endsAt: m.endsAt?.toUtc()),
    );
  }

  static String? _text(String? value) {
    final trimmed = value?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
