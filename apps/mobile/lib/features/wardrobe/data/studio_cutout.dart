import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import '../../../core/design/tokens.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/media/image_preparer.dart';

/// The box around a garment in a foreground image, and how many of its
/// pixels are part of it.
typedef GarmentBounds = ({int left, int top, int right, int bottom, int opaque});

/// Pixels at most this opaque are background (the edge of a recognised
/// garment is a soft ramp; its faint end is not the garment).
const garmentAlphaThreshold = 24;

/// The box around every pixel of [rgba] (straight RGBA, [width]×[height])
/// more opaque than [garmentAlphaThreshold]; null when there is none.
GarmentBounds? garmentBounds(Uint8List rgba, int width, int height) {
  var left = width, top = height, right = -1, bottom = -1, opaque = 0;
  for (var y = 0; y < height; y++) {
    final row = y * width * 4;
    for (var x = 0; x < width; x++) {
      if (rgba[row + x * 4 + 3] > garmentAlphaThreshold) {
        opaque++;
        if (x < left) left = x;
        if (x > right) right = x;
        if (y < top) top = y;
        if (y > bottom) bottom = y;
      }
    }
  }
  if (right < 0) return null;
  return (left: left, top: top, right: right, bottom: bottom, opaque: opaque);
}

/// The studio look of a cut-out (G4, ADR 0015): the garment the phone
/// recognised (a PNG with a transparent background, from Android's or
/// iOS's own recognition) placed on [AtlasColors.cutout] with a soft shadow
/// that follows its outline, cropped to it with a margin. The same on both
/// platforms; the result is a PNG the image preparer turns into the upload.
class StudioCutout {
  const StudioCutout();

  /// Margin around the garment, of its longer side.
  static const margin = 0.08;

  /// How far below the garment its shadow falls, of its longer side; the
  /// bottom margin grows by as much, so the shadow never reaches the edge.
  static const shadowOffset = 0.03;

  /// The shadow's blur (sigma), of the garment's longer side.
  static const shadowBlur = 0.02;

  /// Under this share of the photo, nothing was really recognised.
  static const minCoverage = 0.02;

  /// The cut-out as a PNG; null (with the reason logged) when [foreground]
  /// is unreadable, holds no garment, too little of one, or even the crop's
  /// longer side would be under the upload's minimum side (too small a
  /// garment to be sharp).
  Future<Uint8List?> compose(Uint8List foreground) async {
    ui.Image? image;
    try {
      image = await _decode(foreground);
      final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
      if (data == null) return _none('no pixels');
      final pixels = (
        rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
        w: image.width,
        h: image.height,
      );
      // A 2048-pixel square is four million pixels: off the UI isolate.
      final b = await Isolate.run(() => _bounds(pixels));
      if (b == null) return _none('no garment');
      if (b.opaque < pixels.w * pixels.h * minCoverage) return _none('too little of a garment');

      final longer = math.max(b.right - b.left + 1, b.bottom - b.top + 1);
      final m = (longer * margin).round();
      final dy = (longer * shadowOffset).round();
      final tight = (w: b.right - b.left + 1 + 2 * m, h: b.bottom - b.top + 1 + 2 * m + dy);
      const minSide = UploadLimits.minShortestSide;
      if (math.max(tight.w, tight.h) < minSide) return _none('garment too small');
      // A narrow garment (a tie, a belt) gets more backdrop on its narrow
      // side, so the upload still has the server's minimum side.
      final width = math.max(tight.w, minSide), height = math.max(tight.h, minSide);

      // The garment's top-left lands at (m, m), centred in any extra
      // backdrop; the canvas reaches past the photo's own edges when the
      // garment touches them.
      final at = ui.Offset(
        (m + (width - tight.w) ~/ 2 - b.left).toDouble(),
        (m + (height - tight.h) ~/ 2 - b.top).toDouble(),
      );
      final sigma = longer * shadowBlur;
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder)
        ..drawRect(ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), ui.Paint()..color = AtlasColors.cutout)
        ..drawImage(
          image,
          at.translate(0, dy.toDouble()),
          ui.Paint()
            ..colorFilter = const ui.ColorFilter.mode(AtlasColors.cutoutShadow, ui.BlendMode.srcIn)
            ..imageFilter = ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma, tileMode: ui.TileMode.decal),
        )
        ..drawImage(image, at, ui.Paint());
      final picture = recorder.endRecording();
      final ui.Image out;
      try {
        out = await picture.toImage(width, height);
      } finally {
        picture.dispose();
      }
      try {
        final png = await out.toByteData(format: ui.ImageByteFormat.png);
        return png == null ? _none('not encoded') : png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        out.dispose();
      }
    } on Object catch (e) {
      return _none('not composed (${e.runtimeType})');
    } finally {
      image?.dispose();
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      return (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  }

  static Null _none(String why) {
    AppLog.info('cut-out: $why; the original photo is kept');
    return null;
  }
}

/// [garmentBounds] for [Isolate.run]: a top-level function over plain
/// values, so the closure can never capture a native image.
GarmentBounds? _bounds(({Uint8List rgba, int w, int h}) p) => garmentBounds(p.rgba, p.w, p.h);
