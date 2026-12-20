import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// The phone's own share sheet (Telegram, Instagram, WhatsApp, saving to the
/// gallery: whatever the phone offers).
abstract interface class ShareSheet {
  /// Opens the sheet with [png] (written as [fileName] in the app's
  /// temporary directory, replacing an earlier one of that name) and [text],
  /// which apps that take text send with it. Returns when the sheet closes,
  /// whether or not the user chose an app.
  Future<void> sharePng(Uint8List png, {required String fileName, required String text});
}

/// The share sheet of `share_plus` (R2, `docs/plan/R2.md`).
class PlatformShareSheet implements ShareSheet {
  const PlatformShareSheet();

  @override
  Future<void> sharePng(Uint8List png, {required String fileName, required String text}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(png, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        text: text,
      ),
    );
  }
}

final shareSheetProvider = Provider<ShareSheet>((ref) => const PlatformShareSheet());
