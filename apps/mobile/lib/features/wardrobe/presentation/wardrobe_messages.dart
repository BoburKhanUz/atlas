import '../../../core/l10n/l10n.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import 'add_item_controller.dart';
import 'batch_add_controller.dart';

/// Texts of the add-item flow and of the wardrobe's uploads, in the app's
/// language.
abstract final class WardrobeMessages {
  static AppLocalizations get _l => AppStrings.current;

  /// Several gallery photos (docs/plan/R1.md): the title while they are sent.
  static String batchTitle(int total) => _l.batchTitle(total);

  /// The photo being sent ([position] of [total]).
  static String batchSending(int position, int total) => _l.batchSending(position, total);

  /// RATE_LIMITED with a short wait: the server is still analysing earlier photos.
  static String get batchWaiting => _l.batchWaiting;

  /// The summary's title once the batch has ended.
  static String batchSummary(int added, int total) => _l.batchSummary(total, added);

  /// After "Bekor qilish", until the step under way ends.
  static String get batchStopping => _l.batchStopping;

  /// Under the summary when some photos were added.
  static String get batchAddedNote => _l.batchAddedNote;

  /// How a photo is named in the summary (its place in the choice).
  static String batchPhoto(int index) => _l.batchPhoto(index + 1);

  /// Why a photo of the batch is not in the wardrobe.
  static String batchItem(BatchItem item) => switch (item.status) {
    BatchItemStatus.refused => reject(item.reject ?? RejectReason.unreadable, failure: item.failure),
    BatchItemStatus.failed => uploadFailed(item.failure),
    BatchItemStatus.cancelled => _l.batchCancelled,
    BatchItemStatus.notSent when item.reject == RejectReason.aiQuota => _l.batchNotSentQuota,
    BatchItemStatus.notSent when item.reject == RejectReason.wardrobeFull => _l.batchNotSentWardrobeFull,
    BatchItemStatus.notSent => _l.batchNotSentCancelled,
    BatchItemStatus.queued => _l.batchQueued,
    BatchItemStatus.sending || BatchItemStatus.added => '',
  };

  /// Photos chosen past the limit.
  static String batchDropped(int count) => _l.batchDropped(count, BatchAddController.maxPhotos);

  /// A cancelled upload: the photo may already have reached the server.
  static String get uploadCancelled => _l.uploadCancelled;

  /// The server could not take or process the picture now (it is busy, or
  /// the analysis is down): the same upload can be sent again.
  static String get uploadBusy => _l.uploadBusy;

  /// The photo was accepted, but its analysis failed after the server's
  /// retries (when the server sent no text of its own).
  static String get analysisFailed => _l.analysisFailed;

  /// The user already has ten photos being analysed (RATE_LIMITED is
  /// answered to an upload or a retry only then).
  static String get tooManyAnalysing => _l.tooManyAnalysing;

  /// The text for an upload that failed and can be tried again.
  static String uploadFailed(ApiFailure? failure) => switch (failure) {
    CancelledFailure() => uploadCancelled,
    // Not the shared text for this code ("the AI service is down"): for an
    // upload it also means a busy server.
    ApiHttpFailure(code: ApiErrorCode.aiUnavailable) => uploadBusy,
    // "Qayta urinish" on a failed analysis at the day's limit.
    ApiHttpFailure(code: ApiErrorCode.aiQuotaExceeded) => reject(RejectReason.aiQuota),
    ApiHttpFailure(code: ApiErrorCode.rateLimited) => tooManyAnalysing,
    final f? => f.userMessage,
    null => _l.commonLoadFailed,
  };

  /// Why a photo was refused; [failure] is the server's refusal, when there
  /// was one (WARDROBE_LIMIT_REACHED carries the free limit).
  static String reject(RejectReason r, {PhotoSource? source, ApiFailure? failure}) => switch (r) {
    RejectReason.tooSmall => _l.rejectTooSmall,
    RejectReason.dimensions => _l.rejectDimensions,
    RejectReason.tooLarge => _l.rejectTooLarge,
    RejectReason.unsupported => _l.rejectUnsupported,
    RejectReason.unreadable => _l.rejectUnreadable,
    RejectReason.orientation => _l.rejectOrientation,
    RejectReason.keyMismatch => _l.rejectKeyMismatch,
    RejectReason.notAGarment => _l.rejectNotAGarment,
    RejectReason.multipleGarments => _l.rejectMultiple,
    RejectReason.unclearPhoto => _l.rejectUnclear,
    RejectReason.imageRejected => _l.rejectImage,
    RejectReason.aiQuota => _l.rejectQuota,
    RejectReason.removed => _l.rejectRemoved,
    RejectReason.wardrobeFull => UserMessages.wardrobeLimitReached(failure is ApiHttpFailure ? failure : null),
    RejectReason.accessDenied => source == PhotoSource.camera ? _l.rejectCameraDenied : _l.rejectPhotosDenied,
  };
}
