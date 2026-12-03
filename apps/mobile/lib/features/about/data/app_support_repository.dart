import '../../../core/network/api_client.dart';
import 'app_support.dart';

/// Reads how to reach Lookly (`GET /api/v1/app/support`, public).
class AppSupportRepository {
  AppSupportRepository(this._client);
  final AtlasApiClient _client;

  Future<AppSupport> get() async {
    final r = await _client.call((api) => api.getServiceApi().getAppSupport());
    return AppSupport(email: r.email, telegram: r.telegram, faqUrl: r.faqUrl);
  }
}
