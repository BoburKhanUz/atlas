import 'package:atlas_api/atlas_api.dart' as gen;

import '../../network/api_client.dart';
import '../domain/ai_report.dart';

/// Reporting AI content (`POST /api/v1/ai-reports`, docs/plan/R4.md). ONE
/// request per "Yuborish", never retried automatically; sending the same
/// report again is safe: the server answers with the report it already has
/// (200) instead of storing a second one. Throws `ApiFailure`.
class AiReportRepository {
  AiReportRepository(this._client);
  final AtlasApiClient _client;

  /// Reports [target] for [reason], with the optional [note] (already
  /// trimmed; null for none). The request names the object only: the server
  /// copies the reported text itself. A new report (201) and the one the
  /// server already had (200) end alike.
  Future<void> report(AiReportTarget target, {required AiReportReason reason, String? note}) async {
    final request = gen.AiReportRequest(
      (b) => b
        ..kind = _kindOf(target.kind)
        ..id = target.id
        ..analyzedAt = target.analyzedAt?.toUtc()
        ..reason = _reasonOf(reason)
        ..note = note,
    );
    await _client.call((api) => api.getAiReportsApi().reportAiContent(aiReportRequest: request));
  }

  static gen.AiReportKind _kindOf(AiReportKind kind) => switch (kind) {
    AiReportKind.stylistAnswer => gen.AiReportKind.stylistAnswer,
    AiReportKind.outfitChoice => gen.AiReportKind.outfitChoice,
    AiReportKind.savedOutfit => gen.AiReportKind.savedOutfit,
    AiReportKind.colorProfile => gen.AiReportKind.colorProfile,
  };

  static gen.AiReportReason _reasonOf(AiReportReason reason) => switch (reason) {
    AiReportReason.offensive => gen.AiReportReason.offensive,
    AiReportReason.dangerous => gen.AiReportReason.dangerous,
    AiReportReason.wrong => gen.AiReportReason.wrong,
    AiReportReason.other => gen.AiReportReason.other,
  };
}
