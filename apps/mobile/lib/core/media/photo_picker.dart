import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';

import '../logging/app_log.dart';
import 'selfie_marker.dart';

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
  /// [selfie]: a photo of the user's face (the colour analysis). It opens
  /// the front camera where the device supports it, and [recoverLost] never
  /// returns it.
  Future<PickedPhoto?> pick(PhotoSource source, {bool selfie = false});

  /// Several photos from the gallery, at most [limit] (2 or more). Empty when
  /// the user cancelled. Photos past the limit are discarded and counted.
  Future<GalleryChoice> pickGallery({required int limit});

  /// Android: a photo taken while the system killed the app (camera
  /// activity) is delivered after the restart. Null when there is none, or
  /// when it was a selfie: that one is deleted unread.
  Future<PickedPhoto?> recoverLost();
}

/// The system camera / photo picker (image_picker). No size or quality
/// options: preparation happens in our own pipeline. `requestFullMetadata:
/// false` avoids the iOS photo-library permission and the metadata copy.
class PlatformPhotoPicker implements PhotoPicker {
  /// [android]: whether lost photos can be retrieved (tests; default: the
  /// platform's).
  PlatformPhotoPicker([ImagePicker? picker, bool? android, this._selfie = const FileSelfieMarker()])
    : _picker = picker ?? ImagePicker(),
      _android = android ?? Platform.isAndroid;
  final ImagePicker _picker;
  final bool _android;
  final SelfieMarker _selfie;

  @override
  Future<PickedPhoto?> pick(PhotoSource source, {bool selfie = false}) async {
    await _mark(selfie: selfie);
    final XFile? file;
    try {
      if (selfie) _takingSelfie = true;
      file = await _picker.pickImage(
        source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
        preferredCameraDevice: selfie ? CameraDevice.front : CameraDevice.rear,
        requestFullMetadata: false,
      );
    } on PlatformException catch (e) {
      if (e.code.contains('access_denied')) throw PhotoAccessDenied(source);
      rethrow;
    } finally {
      // Answered in this run: nothing is left to recover.
      if (selfie) {
        _takingSelfie = false;
        await _unmark();
      }
    }
    if (file == null) return null;
    return _read(file);
  }

  /// Whether a selfie is being taken in this run (its page has its own
  /// [PlatformPhotoPicker]): that one is not lost.
  static bool _takingSelfie = false;

  /// [discardLostSelfie] at the start of the app, and once more [again]
  /// later: Android hands a camera photo over only after it has looked it
  /// through, which may be after the first try.
  Future<void> discardLostSelfieAtStart({Duration again = const Duration(seconds: 5)}) async {
    await discardLostSelfie();
    await Future<void>.delayed(again);
    if (!_takingSelfie) await discardLostSelfie();
  }

  /// Deletes, unread, a selfie Android kept from an earlier run: at the
  /// start of the app, and before each new photo, after which the system
  /// picker no longer knows of it. Nothing delivered yet: the mark stays, so
  /// that it is known when it comes.
  Future<void> discardLostSelfie() async {
    if (!_android || !await _lostIsSelfie()) return;
    try {
      final lost = await _picker.retrieveLostData();
      final files = lost.files ?? [?lost.file];
      if (files.isEmpty) return;
      var deleted = true;
      for (final file in files) {
        deleted = await _delete(file) && deleted;
      }
      if (deleted) AppLog.info('a lost selfie was deleted');
      await _unmark();
    } on Object catch (e) {
      AppLog.warn('no lost selfie looked for (${e.runtimeType})');
    }
  }

  /// Written before the camera or gallery opens. A selfie that cannot be
  /// marked is not taken; a mark that cannot be cleared only means that a
  /// lost garment photo is not recovered.
  Future<void> _mark({required bool selfie}) async {
    if (!_android) return;
    await discardLostSelfie();
    if (selfie) return _selfie.set();
    await _unmark();
  }

  Future<void> _unmark() async {
    if (!_android) return;
    try {
      await _selfie.clear();
    } on Object catch (e) {
      AppLog.warn('the selfie mark was not cleared (${e.runtimeType})');
    }
  }

  @override
  Future<GalleryChoice> pickGallery({required int limit}) async {
    await _mark(selfie: false);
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
    if (await _lostIsSelfie()) {
      await discardLostSelfie();
      return null;
    }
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

  /// A mark that cannot be read counts as set: a garment photo can be taken
  /// again, a selfie must not be sent as one.
  Future<bool> _lostIsSelfie() async {
    try {
      return await _selfie.isSet();
    } on Object catch (e) {
      AppLog.warn('the selfie mark could not be read (${e.runtimeType})');
      return true;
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

/// False when the file could not be deleted (logged).
Future<bool> _delete(XFile file) async {
  try {
    await File(file.path).delete();
    return true;
  } on Object catch (e) {
    AppLog.warn('picker temp file not deleted (${e.runtimeType})');
    return false;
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
