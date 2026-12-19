import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../logging/app_log.dart';

enum PhotoSource { camera, gallery }

/// A photo as the system picker returned it (still unprepared).
class PickedPhoto {
  const PickedPhoto(this.bytes, this.name);
  final Uint8List bytes;
  final String name;

  @override
  String toString() => 'PickedPhoto(${bytes.length} bytes)';
}

/// One photo of several the gallery returned, read only when its turn
/// comes: ten photos are never held in memory at once.
abstract interface class GalleryPhoto {
  String get name;

  /// The photo's bytes. The picker's temporary copy is deleted.
  Future<PickedPhoto> read();

  /// Drops the photo unread (its temporary copy is deleted).
  Future<void> discard();
}

/// What the gallery returned: at most the limit asked for, and how many more
/// the user chose (a system picker that cannot enforce the limit).
class GalleryChoice {
  const GalleryChoice(this.photos, {this.dropped = 0});
  final List<GalleryPhoto> photos;
  final int dropped;
}

/// Camera/gallery permission was refused.
class PhotoAccessDenied implements Exception {
  const PhotoAccessDenied(this.source);
  final PhotoSource source;
}

abstract interface class PhotoPicker {
  /// Null when the user cancelled. Permission is asked by the system only
  /// now, when the user chose [source].
  ///
  /// [preferFront]: open the front camera where the device supports it
  /// (the colour-analysis selfie).
  Future<PickedPhoto?> pick(PhotoSource source, {bool preferFront = false});

  /// Several photos from the gallery, at most [limit] (2 or more). Empty when
  /// the user cancelled. Photos past the limit are discarded and counted.
  Future<GalleryChoice> pickGallery({required int limit});

  /// Android: a photo taken while the system killed the app (camera
  /// activity) is delivered after the restart. Null when there is none.
  Future<PickedPhoto?> recoverLost();
}

/// The system camera / photo picker (image_picker). No size or quality
/// options: preparation happens in our own pipeline. `requestFullMetadata:
/// false` avoids the iOS photo-library permission and the metadata copy.
class PlatformPhotoPicker implements PhotoPicker {
  /// [android]: whether lost photos can be retrieved (tests; default: the
  /// platform's).
  PlatformPhotoPicker([ImagePicker? picker, bool? android])
    : _picker = picker ?? ImagePicker(),
      _android = android ?? Platform.isAndroid;
  final ImagePicker _picker;
  final bool _android;

  @override
  Future<PickedPhoto?> pick(PhotoSource source, {bool preferFront = false}) async {
    final XFile? file;
    try {
      file = await _picker.pickImage(
        source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
        preferredCameraDevice: preferFront ? CameraDevice.front : CameraDevice.rear,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied')) throw PhotoAccessDenied(source);
      rethrow;
    }
    if (file == null) return null;
    return _read(file);
  }

  @override
  Future<GalleryChoice> pickGallery({required int limit}) async {
    final List<XFile> files;
    try {
      files = await _picker.pickMultiImage(limit: limit, requestFullMetadata: false);
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied')) throw const PhotoAccessDenied(PhotoSource.gallery);
      rethrow;
    }
    final kept = files.take(limit).map(_GalleryFile.new).toList();
    final extra = files.skip(limit).map(_GalleryFile.new).toList();
    for (final f in extra) {
      await f.discard();
    }
    return GalleryChoice(kept, dropped: extra.length);
  }

  @override
  Future<PickedPhoto?> recoverLost() async {
    if (!_android) return null;
    try {
      final lost = await _picker.retrieveLostData();
      if (lost.isEmpty) return null;
      final files = lost.files ?? [?lost.file];
      if (files.isEmpty) return null;
      // A gallery choice of several photos is not resumed (docs/plan/R1.md):
      // the first one opens in the single flow, the other copies are deleted.
      if (files.length > 1) AppLog.info('lost gallery choice: ${files.length - 1} more photos dropped');
      for (final extra in files.skip(1)) {
        await _delete(extra);
      }
      return await _read(files.first);
    } on Object catch (e) {
      AppLog.info('no lost photo recovered (${e.runtimeType})');
      return null;
    }
  }

  Future<PickedPhoto> _read(XFile file) => _readAndDelete(file);
}

Future<PickedPhoto> _readAndDelete(XFile file) async {
  // The picker's temporary copy is not kept, read or not: the photo lives
  // in memory only until it is uploaded or discarded.
  try {
    return PickedPhoto(await file.readAsBytes(), file.name);
  } finally {
    await _delete(file);
  }
}

Future<void> _delete(XFile file) async {
  try {
    await File(file.path).delete();
  } on Object catch (e) {
    AppLog.info('picker temp file not deleted (${e.runtimeType})');
  }
}

class _GalleryFile implements GalleryPhoto {
  _GalleryFile(this._file);
  final XFile _file;

  @override
  String get name => _file.name;

  @override
  Future<PickedPhoto> read() => _readAndDelete(_file);

  @override
  Future<void> discard() => _delete(_file);
}
