import '../../../core/media/photo_picker.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import 'add_item_controller.dart';
import 'batch_add_controller.dart';

/// Uzbek texts of the add-item flow and of the wardrobe's uploads.
abstract final class WardrobeMessages {
  /// Several gallery photos (docs/plan/R1.md): the title while they are sent.
  static String batchTitle(int total) => '$total ta rasm qo‘shilmoqda';

  /// The photo being sent ([position] of [total]).
  static String batchSending(int position, int total) => 'Rasm $position / $total yuborilmoqda…';

  /// RATE_LIMITED with a short wait: the server is still analysing earlier photos.
  static const batchWaiting = 'Oldingi rasmlar tahlil qilinmoqda. Navbat kutilmoqda…';

  /// The summary's title once the batch has ended.
  static String batchSummary(int added, int total) => '$total tadan $added tasi qo‘shildi';

  /// After "Bekor qilish", until the step under way ends.
  static const batchStopping = 'To‘xtatilmoqda…';

  /// Under the summary when some photos were added.
  static const batchAddedNote = 'Qo‘shilganlari garderobda tahlil qilinmoqda.';

  /// How a photo is named in the summary (its place in the choice).
  static String batchPhoto(int index) => '${index + 1}-rasm';

  /// Why a photo of the batch is not in the wardrobe.
  static String batchItem(BatchItem item) => switch (item.status) {
    BatchItemStatus.refused => reject(item.reject ?? RejectReason.unreadable),
    BatchItemStatus.failed => uploadFailed(item.failure),
    BatchItemStatus.cancelled => 'To‘xtatildi. Rasm serverga yetib borgan bo‘lsa, garderobda ko‘rinadi.',
    BatchItemStatus.notSent when item.reject == RejectReason.aiQuota => 'Yuborilmadi: bugungi limit tugadi.',
    BatchItemStatus.notSent => 'Yuborilmadi: bekor qildingiz.',
    BatchItemStatus.queued => 'Yuborilmadi: “Qayta urinish” bosilsa yuboriladi.',
    BatchItemStatus.sending || BatchItemStatus.added => '',
  };

  /// Photos chosen past the limit.
  static String batchDropped(int count) =>
      'Yana $count ta rasm tanlangan edi: bir martada ko‘pi bilan ${BatchAddController.maxPhotos} ta qo‘shiladi.';

  /// A cancelled upload: the photo may already have reached the server.
  static const uploadCancelled =
      'Yuklash to‘xtatildi. Rasm serverga yetib borgan bo‘lishi mumkin — “Qayta urinish” kiyimni ikki marta qo‘shmaydi.';

  /// The server could not take or process the picture now (it is busy, or
  /// the analysis is down): the same upload can be sent again.
  static const uploadBusy = 'Xizmat hozir band. Birozdan so‘ng qayta urinib ko‘ring.';

  /// The photo was accepted, but its analysis failed after the server's
  /// retries (when the server sent no text of its own).
  static const analysisFailed = 'Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.';

  /// The user already has ten photos being analysed (RATE_LIMITED is
  /// answered to an upload or a retry only then).
  static const tooManyAnalysing =
      'Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.';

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
    null => 'Yuklab bo‘lmadi.',
  };

  static String reject(RejectReason r, {PhotoSource? source}) => switch (r) {
    RejectReason.tooSmall => 'Rasm juda kichik: qisqa tomoni kamida 256 px bo‘lishi kerak. Boshqa rasm tanlang.',
    RejectReason.dimensions =>
      'Rasm o‘lchami mos emas: qisqa tomoni kamida 256 px, tomonlari 8000 px dan oshmasin. Boshqa rasm tanlang.',
    RejectReason.tooLarge => 'Rasm juda katta (8 MB dan oshdi). Boshqa rasm tanlang.',
    RejectReason.unsupported => 'Bu rasm formati qo‘llab-quvvatlanmaydi. Boshqa rasm tanlang.',
    RejectReason.unreadable => 'Rasmni o‘qib bo‘lmadi. Boshqa rasm tanlang.',
    RejectReason.orientation => 'Rasmni to‘g‘ri burib bo‘lmadi. Boshqa rasm tanlang.',
    RejectReason.keyMismatch => 'Yuklashni qaytadan boshlash kerak. Rasmni yana bir bor tanlang.',
    RejectReason.notAGarment => 'Rasmda kiyim topilmadi. Kiyim, poyabzal, sumka yoki aksessuarni suratga oling.',
    RejectReason.multipleGarments => 'Rasmda bir nechta kiyim bor. Har bir kiyimni alohida suratga oling.',
    RejectReason.unclearPhoto => 'Rasm aniq emas. Kiyimni yorug‘ joyda, aniq qilib suratga oling.',
    RejectReason.imageRejected => 'Bu rasmni tahlil qilib bo‘lmadi. Boshqa rasm tanlang.',
    RejectReason.aiQuota => 'Bugungi limit tugadi. Limit Toshkent vaqti bilan yarim tunda yangilanadi.',
    RejectReason.removed => 'Bu rasm o‘chirilgan. Uni qo‘shish uchun rasmni yana bir bor tanlang.',
    RejectReason.accessDenied =>
      source == PhotoSource.camera
          ? 'Kameraga ruxsat berilmagan. Sozlamalardan Lookly uchun kamerani yoqing.'
          : 'Rasmlarga ruxsat berilmagan. Sozlamalardan Lookly uchun rasmlarga ruxsat bering.',
  };
}
