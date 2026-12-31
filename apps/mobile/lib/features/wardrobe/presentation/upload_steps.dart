import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/media/background_remover.dart';
import '../../../core/media/garment_photo.dart';
import '../../../core/media/image_preparer.dart';
import '../../../core/media/photo_picker.dart';
import '../../../core/media/providers.dart';
import '../../../core/media/upload_job.dart';
import '../../../core/session/providers.dart';
import '../data/pending_upload_store.dart';
import '../providers.dart';

/// The steps every garment upload shares, whether one photo (with a preview)
/// or several from the gallery: preparing, the recovery record, and what a
/// refusal means. Holds no state; never touches a provider after an await.
class UploadSteps {
  /// The steps with the app's preparer, remover, hasher and recovery store,
  /// for the user signed in now. Read once per photo, before its first await.
  factory UploadSteps.of(Ref ref) => UploadSteps(
    preparer: ref.read(imagePreparerProvider),
    remover: ref.read(backgroundRemoverProvider),
    hasher: ref.read(contentHasherProvider),
    store: ref.read(pendingUploadStoreProvider),
    userId: ref.read(authStateProvider).user?.id,
  );

  const UploadSteps({
    required this.preparer,
    required this.remover,
    required this.hasher,
    required this.store,
    required this.userId,
  });

  final ImagePreparer preparer;
  final BackgroundRemover remover;
  final Future<String> Function(Uint8List) hasher;
  final PendingUploadStore store;

  /// The signed-in user when the steps were made (null: none).
  final String? userId;

  /// Prepares [picked] on the phone and removes its background when
  /// possible. Throws [ImagePreparationException] for a photo that cannot be
  /// used.
  Future<PreparedPhoto> prepare(PickedPhoto picked) => prepareGarmentPhoto(preparer, remover, picked);

  /// A job for [image]: the key of an interrupted upload of exactly this
  /// payload (same bytes AND file name: duplicate-safe), otherwise a new one.
  /// Returns whether the key was reused, and the payload's hash for
  /// [remember].
  Future<(UploadJob, bool, String)> jobFor(PreparedImage image) async => jobAgainst(image, await pending());

  /// The user's recovery record now (null when there is none).
  Future<PendingUpload?> pending() async {
    final id = userId;
    return id == null ? null : store.read(id);
  }

  /// As [jobFor], against a record read earlier: several photos are sent
  /// one after another and each overwrites the single record, so a batch
  /// matches every photo against the record it found when it started.
  Future<(UploadJob, bool, String)> jobAgainst(PreparedImage image, PendingUpload? pending) async {
    final hash = await hasher(image.bytes);
    final reuse = pending != null && pending.userId == userId && pending.matches(hash, image.filename);
    return (reuse ? UploadJob.recovered(image, pending.idempotencyKey) : UploadJob.create(image), reuse, hash);
  }

  /// The recovery record for [job], written before its first attempt (an
  /// earlier record of the same key is kept as is, so its 24 h window still
  /// matches the server's). [recovered]: the record [job]'s key came from,
  /// written back unchanged when another photo has replaced it meanwhile.
  Future<void> remember(UploadJob job, String? hash, {PendingUpload? recovered}) async {
    final id = userId;
    if (id == null || hash == null) return;
    final existing = await store.read(id);
    if (existing != null && existing.idempotencyKey == job.idempotencyKey) return;
    if (recovered != null && recovered.userId == id && recovered.idempotencyKey == job.idempotencyKey) {
      await store.save(recovered);
      return;
    }
    await store.save(
      PendingUpload(
        userId: id,
        idempotencyKey: job.idempotencyKey,
        sha256: hash,
        filename: job.image.filename,
        createdAt: DateTime.now().toUtc(),
      ),
    );
  }

  /// Puts back [record] (read earlier with [pending]) when the slot is free:
  /// a batch that ended before the interrupted photo's turn must not lose
  /// its key. A record in the slot belongs to a photo sent since, which may
  /// be on the server too, and is kept.
  Future<void> restore(PendingUpload record) async {
    final id = userId;
    if (id == null || record.userId != id) return;
    if (await store.read(id) != null) return;
    await store.save(record);
  }

  /// The server has the photo, or refused it for good: no record needed.
  Future<void> forget() async {
    final id = userId;
    if (id != null) await store.clear(id);
  }
}
