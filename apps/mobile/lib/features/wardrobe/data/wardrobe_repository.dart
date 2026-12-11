import 'package:dio/dio.dart';

import '../../../core/network/api_client.dart';
import '../domain/wardrobe_item.dart';
import '../domain/wardrobe_list.dart';
import '../domain/wardrobe_stats.dart';
import '../domain/wardrobe_upload.dart';
import 'item_edit.dart';
import 'upload_job.dart';
import 'wardrobe_mapping.dart';

/// Wardrobe categories of the list filter (contract enum, `all` = no filter).
const wardrobeCategories = ['all', 'outerwear', 'shirt', 'pants', 'dress', 'shoes', 'bag', 'accessory'];

/// Wardrobe operations of docs/api/openapi.json through the generated client,
/// answered in the wardrobe's domain models (the generated ones stay here).
/// Every method throws `ApiFailure` on failure.
class WardrobeRepository {
  WardrobeRepository(this._client);
  final AtlasApiClient _client;

  static const pageSize = 30;

  /// The contract's largest page (`limit` 1–200).
  static const maxPageSize = 200;

  Future<WardrobePage> list({String category = 'all', String? cursor, int limit = pageSize}) async {
    final r = await _client.call(
      (api) => api.getWardrobeApi().listWardrobeItems(
        category: category == 'all' ? null : category,
        limit: limit.clamp(1, maxPageSize),
        cursor: cursor,
      ),
    );
    return WardrobePage([for (final i in r.items) wardrobeItemOf(i)], r.nextCursor);
  }

  Future<WardrobeItem> get(String id, {CancelToken? cancelToken}) async => wardrobeItemOf(
    (await _client.call((api) => api.getWardrobeApi().getWardrobeItem(id: id, cancelToken: cancelToken))).item,
  );

  /// PATCH /api/v1/wardrobe/items/{id} with exactly [changes] (contract
  /// JSON, validated through the generated types). One request, never
  /// retried automatically. Returns the updated item.
  Future<WardrobeItem> update(String id, Map<String, Object?> changes) async {
    final request = ItemDraft.toRequest(changes);
    final r = await _client.call(
      (api) => api.getWardrobeApi().updateWardrobeItem(id: id, wardrobeItemPatchRequest: request),
    );
    return wardrobeItemOf(r.item);
  }

  /// GET /api/v1/wardrobe/stats: counts and the balance score of the
  /// caller's whole wardrobe.
  Future<WardrobeStatistics> stats() async =>
      wardrobeStatisticsOf((await _client.call((api) => api.getWardrobeApi().getWardrobeStats())).stats);

  /// DELETE /api/v1/wardrobe/items/{id}: an item, or an upload that is not
  /// an item yet.
  Future<void> delete(String id) => _client.call((api) => api.getWardrobeApi().deleteWardrobeItem(id: id));

  /// POST /api/v1/wardrobe/items: multipart `file` (the job's exact bytes and
  /// file name) with the job's Idempotency-Key. Answers the accepted upload;
  /// its analysis runs on the server ([uploads], [get]). Never retried here
  /// on network errors (the caller retries the same job).
  Future<AcceptedUpload> upload(UploadJob job, {ProgressCallback? onSendProgress, CancelToken? cancelToken}) async {
    final response = await _client.callResponse(
      (api) => api.getWardrobeApi().createWardrobeItem(
        file: MultipartFile.fromBytes(
          job.image.bytes,
          filename: job.image.filename,
          contentType: DioMediaType('image', 'jpeg'),
        ),
        idempotencyKey: job.idempotencyKey,
        onSendProgress: onSendProgress,
        cancelToken: cancelToken,
      ),
    );
    return AcceptedUpload(
      upload: wardrobeUploadOf(response.data!.upload),
      replayed: response.headers.value('idempotent-replayed') == 'true',
    );
  }

  /// GET /api/v1/wardrobe/uploads: the caller's uploads that are not items
  /// yet, newest first (the server lists at most 100).
  Future<List<WardrobeUpload>> uploads({CancelToken? cancelToken}) async {
    final r = await _client.call((api) => api.getWardrobeApi().listWardrobeUploads(cancelToken: cancelToken));
    return [for (final u in r.uploads) wardrobeUploadOf(u)];
  }

  /// POST /api/v1/wardrobe/uploads/{id}/retry: analyse a failed upload again
  /// (takes a unit of the day's analysis quota). Answers the upload, analysing.
  Future<WardrobeUpload> retryUpload(String id, {CancelToken? cancelToken}) async => wardrobeUploadOf(
    (await _client.call((api) => api.getWardrobeApi().retryWardrobeUpload(id: id, cancelToken: cancelToken))).upload,
  );
}
