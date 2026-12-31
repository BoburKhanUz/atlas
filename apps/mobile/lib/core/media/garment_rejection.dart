import '../l10n/l10n.dart';
import '../network/api_failure.dart';
import '../network/user_messages.dart';
import 'garment_photo.dart';
import 'photo_picker.dart';

/// Why a photo was refused; [failure] is the server's refusal, when there
/// was one (WARDROBE_LIMIT_REACHED carries the free limit).
String garmentRejection(RejectReason r, {PhotoSource? source, ApiFailure? failure}) => switch (r) {
  RejectReason.tooSmall => AppStrings.current.rejectTooSmall,
  RejectReason.dimensions => AppStrings.current.rejectDimensions,
  RejectReason.tooLarge => AppStrings.current.rejectTooLarge,
  RejectReason.unsupported => AppStrings.current.rejectUnsupported,
  RejectReason.unreadable => AppStrings.current.rejectUnreadable,
  RejectReason.orientation => AppStrings.current.rejectOrientation,
  RejectReason.keyMismatch => AppStrings.current.rejectKeyMismatch,
  RejectReason.notAGarment => AppStrings.current.rejectNotAGarment,
  RejectReason.multipleGarments => AppStrings.current.rejectMultiple,
  RejectReason.unclearPhoto => AppStrings.current.rejectUnclear,
  RejectReason.imageRejected => AppStrings.current.rejectImage,
  RejectReason.aiQuota => AppStrings.current.rejectQuota,
  RejectReason.removed => AppStrings.current.rejectRemoved,
  RejectReason.wardrobeFull => UserMessages.wardrobeLimitReached(failure is ApiHttpFailure ? failure : null),
  RejectReason.accessDenied =>
    source == PhotoSource.camera ? AppStrings.current.rejectCameraDenied : AppStrings.current.rejectPhotosDenied,
};
