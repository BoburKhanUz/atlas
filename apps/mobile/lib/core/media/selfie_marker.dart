import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Remembers, across a restart of the app, that the photo being taken is a
/// selfie: Android may stop the app while the camera is open and hand the
/// photo to the next run, which could not tell it from a garment's.
abstract interface class SelfieMarker {
  Future<bool> isSet();
  Future<void> set();
  Future<void> clear();
}

/// An empty file in the app's own folder; it says nothing about the photo.
class FileSelfieMarker implements SelfieMarker {
  const FileSelfieMarker();

  static const fileName = 'lookly.selfie';

  Future<File> _file() async => File('${(await getApplicationSupportDirectory()).path}/$fileName');

  @override
  Future<bool> isSet() async => (await _file()).exists();

  @override
  Future<void> set() async {
    final file = await _file();
    await file.parent.create(recursive: true);
    await file.writeAsBytes(const [], flush: true);
  }

  @override
  Future<void> clear() async {
    final file = await _file();
    if (await file.exists()) await file.delete();
  }
}
