import 'dart:async';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:flutter_image_compress/flutter_image_compress.dart';

import 'image_probe.dart';
import 'jpeg_sanitizer.dart';

/// The backend's limits (docs/api/openapi.json, POST /api/v1/wardrobe/items)
/// and this app's stricter preparation targets. The backend stays the final
/// authority; these never relax it.
abstract final class UploadLimits {
  static const minShortestSide = 256;
  static const maxLongestSide = 4096; // app target (backend allows 8000)
  static const maxBytes = 8 * 1024 * 1024;
  static const qualities = [90, 85, 80, 75];
}

/// Re-encodes an image to JPEG on the device (platform codec). Implemented
/// with flutter_image_compress; tests use fakes.
abstract interface class ImageCompressor {
  /// [targetShortestSide]: scale down (never up) so that the shorter side is
  /// at most this; null keeps the size. Must apply the EXIF orientation to
  /// the pixels and must not copy metadata.
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide});
}

class PlatformImageCompressor implements ImageCompressor {
  const PlatformImageCompressor();

  @override
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide}) {
    // flutter_image_compress scales so that the shorter side reaches
    // min(minWidth, minHeight) (never upscales); equal values make that
    // independent of orientation. Platform default is 1920.
    final side = targetShortestSide ?? 1 << 20;
    return FlutterImageCompress.compressWithList(
      source,
      minWidth: side,
      minHeight: side,
      quality: quality,
      format: CompressFormat.jpeg,
      autoCorrectionAngle: true, // bake the EXIF rotation into the pixels
      keepExif: false, // never copy EXIF/GPS (also stripped again below)
    );
  }
}

enum PreparationError {
  /// Not an image the device can read.
  unreadable,

  /// Shortest side under 256 px (backend IMAGE_DIMENSIONS).
  tooSmall,

  /// Still over 8 MB at the lowest quality.
  tooLarge,

  /// The encoder did not apply the orientation (fail closed).
  orientation,
}

class ImagePreparationException implements Exception {
  const ImagePreparationException(this.error);
  final PreparationError error;
  @override
  String toString() => 'ImagePreparationException(${error.name})';
}

/// The upload body: JPEG bytes (metadata-free), the file name sent with them
/// and the pixel size. Lives in memory only; never logged ([toString]).
@immutable
class PreparedImage {
  const PreparedImage({required this.bytes, required this.filename, required this.width, required this.height});
  final Uint8List bytes;
  final String filename;
  final int width;
  final int height;

  @override
  String toString() => 'PreparedImage(${width}x$height, ${bytes.length} bytes)';
}

/// Runs [work] somewhere and completes with its result ([Isolate.run]'s shape).
typedef BackgroundRun = Future<R> Function<R>(FutureOr<R> Function() work);

/// Turns whatever the camera or gallery returned (JPEG, PNG, WebP, HEIC/HEIF,
/// AVIF…) into an upload the backend accepts:
/// JPEG · orientation applied · longest side ≤ 4096 · shortest ≥ 256 ·
/// ≤ 8 MB · no EXIF/GPS/XMP/ICC/comments. Every output of the platform
/// encoder is re-checked here (fail closed).
class ImagePreparer {
  const ImagePreparer(this._compressor, {this.run = Isolate.run});
  final ImageCompressor _compressor;

  /// Runs the byte checks away from the screen's isolate; the app always
  /// uses the default, [Isolate.run]. Widget tests pass one that runs them
  /// in place, so a screen's flow does not wait on real time.
  final BackgroundRun run;

  /// [maxSide] caps the longest side (default: the wardrobe limit, 4096;
  /// the colour-analysis selfie uses 1024). It can only lower the cap.
  Future<PreparedImage> prepare(
    Uint8List source, {
    String? originalName,
    int maxSide = UploadLimits.maxLongestSide,
  }) async {
    assert(maxSide >= UploadLimits.minShortestSide && maxSide <= UploadLimits.maxLongestSide);
    final probe = await _probe(source);
    if (probe.format == ImageFormat.unknown) throw const ImagePreparationException(PreparationError.unreadable);
    final shortest = probe.shortestSide;
    if (shortest != null && shortest < UploadLimits.minShortestSide) {
      throw const ImagePreparationException(PreparationError.tooSmall);
    }

    for (final quality in UploadLimits.qualities) {
      var (out, info) = await _encode(source, quality, _targetShortest(probe, maxSide));
      if (_longest(info) > maxSide) {
        // The source size was unknown or the encoder rounded up: one more
        // pass on our own (already oriented, metadata-free) output.
        final again = ImageProbe(format: ImageFormat.jpeg, width: info.width, height: info.height);
        (out, info) = await _encode(out, quality, _targetShortest(again, maxSide));
        if (_longest(info) > maxSide) {
          throw const ImagePreparationException(PreparationError.unreadable);
        }
      }
      if (_shortest(info) < UploadLimits.minShortestSide) {
        throw const ImagePreparationException(PreparationError.tooSmall);
      }
      _checkOrientation(probe, info);
      if (out.length <= UploadLimits.maxBytes) {
        return PreparedImage(
          bytes: out,
          filename: uploadFileName(originalName),
          width: info.width,
          height: info.height,
        );
      }
    }
    throw const ImagePreparationException(PreparationError.tooLarge);
  }

  /// The platform encoder's output, metadata removed, with its structure.
  Future<(Uint8List, JpegStructure)> _encode(Uint8List source, int quality, int? targetShortest) async {
    final Uint8List encoded;
    try {
      encoded = await _compressor.toJpeg(source, quality: quality, targetShortestSide: targetShortest);
    } on Object {
      throw const ImagePreparationException(PreparationError.unreadable);
    }
    final checked = await _check(encoded);
    if (checked == null) throw const ImagePreparationException(PreparationError.unreadable);
    return checked;
  }

  // The checks read every byte of a photo of up to several megabytes,
  // longer than many frames on a phone: they run on another isolate, never
  // on the one that runs the screen. The closures are built by static
  // functions, so that what is sent to the isolate holds only the bytes.
  Future<ImageProbe> _probe(Uint8List source) => run(_inspect(source));

  Future<(Uint8List, JpegStructure)?> _check(Uint8List encoded) => run(_strip(encoded));

  static ImageProbe Function() _inspect(Uint8List source) =>
      () => ImageProbe.inspect(source);

  static (Uint8List, JpegStructure)? Function() _strip(Uint8List encoded) =>
      () => _stripAndParse(encoded);

  /// Null when [encoded] is not a complete JPEG.
  static (Uint8List, JpegStructure)? _stripAndParse(Uint8List encoded) {
    final Uint8List clean;
    try {
      clean = JpegSanitizer.strip(encoded); // also proves it is a complete JPEG
    } on FormatException {
      return null;
    }
    return (clean, JpegStructure.parse(clean));
  }

  /// Target for the shorter side so that the longer one ends ≤ [maxSide].
  static int? _targetShortest(ImageProbe p, int maxSide) {
    final longest = p.longestSide;
    final shortest = p.shortestSide;
    if (longest == null || shortest == null) return maxSide;
    if (longest <= maxSide) return null;
    return (shortest * maxSide / longest).floor();
  }

  static int _longest(JpegStructure s) => s.width > s.height ? s.width : s.height;
  static int _shortest(JpegStructure s) => s.width < s.height ? s.width : s.height;

  /// A JPEG source whose EXIF orientation swaps the axes (5–8) must come out
  /// with its width and height swapped; otherwise the platform encoder did
  /// not rotate the pixels and the photo would be stored sideways.
  static void _checkOrientation(ImageProbe source, JpegStructure out) {
    final w = source.width;
    final h = source.height;
    if (source.format != ImageFormat.jpeg || w == null || h == null || w == h) return;
    final sourceLandscape = w > h;
    final outLandscape = out.width > out.height;
    if (out.width == out.height) return;
    final expectedLandscape = source.swapsAxes ? !sourceLandscape : sourceLandscape;
    if (outLandscape != expectedLandscape) throw const ImagePreparationException(PreparationError.orientation);
  }

  /// The multipart file name: the picked name without its extension (a
  /// hint for the server's analysis), letters/digits/_-/. only, ".jpg".
  static String uploadFileName(String? original) {
    var base = (original ?? '').split(RegExp(r'[/\\]')).last;
    final dot = base.lastIndexOf('.');
    if (dot > 0) base = base.substring(0, dot);
    base = base.replaceAll(RegExp(r'[^A-Za-z0-9_-]+'), '_').replaceAll(RegExp('_+'), '_');
    if (base.isEmpty || base == '_') base = 'photo';
    if (base.length > 80) base = base.substring(0, 80);
    return '$base.jpg';
  }
}
