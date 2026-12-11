import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/wardrobe/data/upload_job.dart';
import 'package:atlas_mobile/features/wardrobe/data/wardrobe_repository.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_item.dart';

/// Uploads [job] and waits for the server's background analysis to make
/// the item (docs/plan/B12.md): reads it every half second, for at most a
/// minute.
Future<WardrobeItem> analysedUpload(WardrobeRepository repo, UploadJob job) async {
  final id = (await repo.upload(job)).upload.id;
  return analysedItem(repo, id);
}

/// The item upload [id] becomes, once its analysis is done.
Future<WardrobeItem> analysedItem(WardrobeRepository repo, String id) async {
  final until = DateTime.now().add(const Duration(minutes: 1));
  while (true) {
    try {
      return await repo.get(id);
    } on ApiHttpFailure catch (f) {
      if (f.code != ApiErrorCode.notFound || DateTime.now().isAfter(until)) rethrow;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}
