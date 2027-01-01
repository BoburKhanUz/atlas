import 'package:atlas_api/atlas_api.dart' show PurchaseCheckPatchRequest, standardSerializers;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show listEquals;

import '../../../core/media/upload_job.dart';
import '../../../core/network/api_client.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/purchase_check.dart';
import 'purchase_check_mapping.dart';

/// The purchase checks of docs/api/openapi.json (docs/plan/BA2.md) through
/// the generated client, answered in this feature's domain models. Every
/// method throws `ApiFailure` on failure.
class PurchaseCheckRepository {
  PurchaseCheckRepository(this._client);
  final AtlasApiClient _client;

  /// The user's checks of the last 7 days, newest first (at most 20).
  Future<RecentChecks> list() async =>
      recentChecksOf(await _client.call((api) => api.getWardrobeApi().listPurchaseChecks()));

  /// Sends the job's photo with its Idempotency-Key; the analysis then runs
  /// on the server. Takes a unit of the day's checks. Never retried here.
  Future<PurchaseCheck> create(UploadJob job, {ProgressCallback? onSendProgress, CancelToken? cancelToken}) async {
    final r = await _client.call(
      (api) => api.getWardrobeApi().createPurchaseCheck(
        file: MultipartFile.fromBytes(
          job.image.bytes,
          filename: job.image.filename,
          contentType: DioMediaType('image', 'jpeg'),
        ),
        idempotencyKey: job.idempotencyKey,
        cancelToken: cancelToken,
        onSendProgress: onSendProgress,
      ),
    );
    return purchaseCheckOf(r.check);
  }

  /// One check, its result worked out from the wardrobe as it is now.
  Future<PurchaseCheck> get(String id) async =>
      purchaseCheckOf((await _client.call((api) => api.getWardrobeApi().getPurchaseCheck(id: id))).check);

  Future<void> delete(String id) => _client.call((api) => api.getWardrobeApi().deletePurchaseCheck(id: id));

  /// Corrects the checked garment with exactly [changes] (contract JSON);
  /// takes no unit. Answers the check with its new result.
  Future<PurchaseCheck> correct(String id, Map<String, Object?> changes) async {
    final request = patchOf(changes);
    final r = await _client.call(
      (api) => api.getWardrobeApi().correctPurchaseCheck(id: id, purchaseCheckPatchRequest: request),
    );
    return purchaseCheckOf(r.check);
  }

  /// Analyses a failed check again (takes a new unit of the day's checks).
  Future<PurchaseCheck> retry(String id) async =>
      purchaseCheckOf((await _client.call((api) => api.getWardrobeApi().retryPurchaseCheck(id: id))).check);

  /// "Sotib oldim": the checked garment becomes a wardrobe item; a repeat
  /// answers the same item. Returns the item's id.
  Future<String> addToWardrobe(String id) async =>
      (await _client.call((api) => api.getWardrobeApi().addPurchaseCheckToWardrobe(id: id))).item.id;

  /// The picture of the newest owned item of [kind]; null when there is none
  /// or it has no photo.
  Future<SignedImageRef?> ownedPicture(KeyKind kind) async {
    final r = await _client.call((api) => api.getWardrobeApi().listWardrobeItems(category: kind.category, limit: 1));
    final item = r.items.firstOrNull;
    final image = item?.primaryImage ?? item?.images.firstOrNull;
    return image == null ? null : thumbnailOf(image);
  }

  /// The generated request for [changes]; every value must survive the
  /// generated enum types unchanged (no unknown value is ever sent).
  static PurchaseCheckPatchRequest patchOf(Map<String, Object?> changes) {
    final PurchaseCheckPatchRequest request;
    try {
      request = standardSerializers.deserializeWith(PurchaseCheckPatchRequest.serializer, changes)!;
    } on Object {
      throw ArgumentError('value outside the contract');
    }
    final back = standardSerializers.serializeWith(PurchaseCheckPatchRequest.serializer, request)! as Map;
    final same =
        back.length == changes.length &&
        changes.entries.every((e) {
          final (sent, meant) = (back[e.key], e.value);
          return sent is List && meant is List ? listEquals(sent, meant) : sent == meant;
        });
    if (!same) throw ArgumentError('value outside the contract');
    return request;
  }
}
