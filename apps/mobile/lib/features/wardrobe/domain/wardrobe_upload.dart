import 'wardrobe_item.dart';

/// Where an upload's garment analysis is (docs/plan/B12.md).
enum UploadState {
  /// The analysis runs on the server, or waits to be tried again.
  analysing,

  /// The AI failed after the server's retries; the user can retry it.
  failed,

  /// The photo is not one garment, or could not be analysed.
  rejected,

  /// The upload is the item with the same id now (only in a replay).
  done,
}

/// Why a failed or rejected upload ended without an item.
enum UploadReason { aiUnavailable, multipleGarments, noGarment, unclear, imageRejected }

/// A photo the server accepted for the wardrobe that is not an item yet.
/// Its id is the id of the item it becomes.
final class WardrobeUpload {
  const WardrobeUpload({
    required this.id,
    required this.state,
    required this.reason,
    required this.message,
    required this.image,
    required this.createdAt,
  });

  final String id;
  final UploadState state;

  /// Null unless [state] is failed or rejected (or a newer server sent a
  /// reason this app does not know).
  final UploadReason? reason;

  /// The server's Uzbek text for a failed or rejected upload.
  final String? message;
  final ItemImage image;
  final DateTime createdAt;
}

/// The server's answer to an upload: the upload as it is now.
final class AcceptedUpload {
  const AcceptedUpload({required this.upload, required this.replayed});
  final WardrobeUpload upload;

  /// `Idempotent-Replayed: true`: the server had already accepted this key.
  final bool replayed;
}
