import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../logging/app_log.dart';

/// The phone's own share sheet (Telegram, Instagram, WhatsApp, saving to the
/// gallery: whatever the phone offers).
abstract interface class ShareSheet {
  /// Opens the sheet with [png] (written as [fileName] in the app's
  /// temporary directory for as long as the sheet is open) and [text],
  /// which apps that take text send with it. Returns when the sheet closes,
  /// whether or not the user chose an app.
  Future<void> sharePng(Uint8List png, {required String fileName, required String text});
}

/// Where a shared picture waits while the sheet is open, under the app's
/// temporary directory.
const shareFolder = 'lookly-share';

/// The copy `share_plus` makes on Android (the app's cache directory, which
/// is the temporary directory there); it keeps it until the next share.
const sharePlusFolder = 'share_plus';

/// The share sheet of `share_plus` (R2, `docs/plan/R2.md`). The picture shows
/// the user's own clothes, so it is deleted once the sheet closes (Android's
/// sheet has its own copy by then; iOS hands the file over before it
/// closes).
class PlatformShareSheet implements ShareSheet {
  const PlatformShareSheet({this.share = _share, this.temporaryDirectory = getTemporaryDirectory});

  final Future<void> Function(ShareParams params) share;
  final Future<Directory> Function() temporaryDirectory;

  @override
  Future<void> sharePng(Uint8List png, {required String fileName, required String text}) async {
    final dir = Directory('${(await temporaryDirectory()).path}/$shareFolder');
    // A picture of an earlier share whose end the app never saw (the phone
    // closed the app while the sheet was open) goes now.
    await _delete(dir);
    await dir.create(recursive: true);
    final file = File('${dir.path}/$fileName');
    try {
      // Inside: a write that fails halfway leaves no partial file either.
      await file.writeAsBytes(png, flush: true);
      await share(
        ShareParams(
          files: [XFile(file.path, mimeType: 'image/png')],
          text: text,
        ),
      );
    } finally {
      await _delete(file);
    }
  }
}

Future<void> _share(ShareParams params) async {
  await SharePlus.instance.share(params);
}

Future<void> _delete(FileSystemEntity entity) async {
  try {
    if (await entity.exists()) await entity.delete(recursive: true);
  } on Object catch (e) {
    AppLog.warn('share: a shared picture could not be deleted (${e.runtimeType})');
  }
}

/// Deletes every shared picture still on the phone: one left by a share the
/// app did not see end (it was closed meanwhile) and `share_plus`'s own copy.
/// Run when the session ends, so the next person on this phone finds none.
/// Never throws.
Future<void> clearSharedPictures({Future<Directory> Function() temporaryDirectory = getTemporaryDirectory}) async {
  final Directory tmp;
  try {
    tmp = await temporaryDirectory();
  } on Object catch (e) {
    AppLog.warn('share: no temporary directory to clear (${e.runtimeType})');
    return;
  }
  await _delete(Directory('${tmp.path}/$shareFolder'));
  await _delete(Directory('${tmp.path}/$sharePlusFolder'));
}

final shareSheetProvider = Provider<ShareSheet>((ref) => const PlatformShareSheet());

/// How the shared pictures are deleted when the session ends. Tests override
/// it.
final clearSharedPicturesProvider = Provider<Future<void> Function()>((ref) => clearSharedPictures);
