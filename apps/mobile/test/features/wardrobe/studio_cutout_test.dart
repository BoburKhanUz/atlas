import 'dart:async';
import 'dart:ui' as ui;

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/features/wardrobe/data/background_remover.dart';
import 'package:atlas_mobile/features/wardrobe/data/studio_cutout.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// A PNG of [w]×[h], transparent except what [draw] paints.
Future<Uint8List> png(int w, int h, void Function(Canvas c) draw) async {
  final recorder = ui.PictureRecorder();
  draw(Canvas(recorder));
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// An opaque rectangle of [colour] on a transparent [w]×[h] image.
Future<Uint8List> garment(int w, int h, Rect rect, {Color colour = const Color(0xFFFF0000)}) =>
    png(w, h, (c) => c.drawRect(rect, Paint()..color = colour));

class Decoded {
  Decoded(this.width, this.height, this.rgba);
  final int width;
  final int height;
  final ByteData rgba;

  Color at(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(rgba.getUint8(i + 3), rgba.getUint8(i), rgba.getUint8(i + 1), rgba.getUint8(i + 2));
  }
}

Future<Decoded> decode(Uint8List bytes) async {
  final codec = await ui.instantiateImageCodec(bytes);
  final image = (await codec.getNextFrame()).image;
  final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
  final out = Decoded(image.width, image.height, data!);
  image.dispose();
  return out;
}

int r8(Color c) => (c.r * 255).round();
int g8(Color c) => (c.g * 255).round();
int b8(Color c) => (c.b * 255).round();

/// Every channel within [tolerance] of [expected], fully opaque.
Matcher near(Color expected, {int tolerance = 1}) => predicate<Color>(
  (c) =>
      (c.a * 255).round() == 255 &&
      (r8(c) - r8(expected)).abs() <= tolerance &&
      (g8(c) - g8(expected)).abs() <= tolerance &&
      (b8(c) - b8(expected)).abs() <= tolerance,
  'within $tolerance of ${expected.toARGB32().toRadixString(16)}',
);

const backdrop = AtlasColors.cutout; // F7F5F1
const red = Color(0xFFFF0000);
const channel = MethodChannel('uz.lookly.app/subject_cutout');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('garment bounds', () {
    // 4×3 RGBA, worked out by hand.
    Uint8List pixels(Map<(int, int), int> alpha) {
      final out = Uint8List(4 * 3 * 4);
      alpha.forEach((p, a) => out[(p.$2 * 4 + p.$1) * 4 + 3] = a);
      return out;
    }

    test('the box around every pixel more opaque than the threshold', () {
      final b = garmentBounds(pixels({(1, 0): 255, (2, 2): 200, (0, 1): 24}), 4, 3)!;
      expect((b.left, b.top, b.right, b.bottom), (1, 0, 2, 2), reason: 'alpha 24 is background');
      expect(b.opaque, 2);
    });

    test('nothing opaque enough: no bounds', () {
      expect(garmentBounds(pixels({(1, 1): 24, (3, 2): 10}), 4, 3), isNull);
      expect(garmentBounds(Uint8List(48), 4, 3), isNull);
    });

    test('one pixel: a box of one', () {
      final b = garmentBounds(pixels({(3, 2): 25}), 4, 3)!;
      expect((b.left, b.top, b.right, b.bottom, b.opaque), (3, 2, 3, 2, 1));
    });
  });

  group('studio composition', () {
    // A 300×400 garment at (300, 200) on a 1000×800 foreground: the longer
    // side is 400, so margin 32 (8 %), shadow offset 12 (3 %), the bottom
    // margin 32 + 12 = 44. Output 364×476, the garment at (32, 32).
    late Decoded out;
    setUpAll(() async {
      final composed = await const StudioCutout().compose(
        await garment(1000, 800, const Rect.fromLTWH(300, 200, 300, 400)),
      );
      out = await decode(composed!);
    });

    test('cropped to the garment with the margin, room below for the shadow', () {
      expect((out.width, out.height), (364, 476));
    });

    test('the garment keeps its own pixels', () {
      expect(out.at(32 + 150, 32 + 200), red);
      expect(out.at(32, 32), red, reason: 'its top-left corner');
      expect(out.at(32 + 299, 32 + 399), red, reason: 'its bottom-right corner');
    });

    test('the backdrop is the cut-out colour, the shadow never reaches an edge', () {
      for (var x = 0; x < out.width; x++) {
        expect(out.at(x, 0), near(backdrop), reason: 'top row, x=$x');
        expect(out.at(x, out.height - 1), near(backdrop), reason: 'bottom row, x=$x');
      }
      for (var y = 0; y < out.height; y++) {
        expect(out.at(0, y), near(backdrop), reason: 'left column, y=$y');
        expect(out.at(out.width - 1, y), near(backdrop), reason: 'right column, y=$y');
      }
    });

    test('a soft shadow just below the garment: darker, then fading', () {
      final below = out.at(32 + 150, 32 + 400 + 6);
      final further = out.at(32 + 150, 32 + 400 + 20);
      expect(r8(below), lessThan(r8(backdrop) - 12), reason: 'visibly darker right under it');
      expect(r8(further), greaterThan(r8(below)), reason: 'lighter further away');
      expect(b8(below) <= r8(below) + 6, isTrue, reason: 'a neutral shade, not a colour');
    });

    test('a garment at the photo edge still gets the whole margin', () async {
      final composed = await const StudioCutout().compose(
        await garment(1000, 800, const Rect.fromLTWH(0, 200, 300, 400)),
      );
      final o = await decode(composed!);
      expect((o.width, o.height), (364, 476));
      expect(o.at(10, 32 + 200), near(backdrop), reason: 'left of the garment');
      expect(o.at(32 + 1, 32 + 200), red);
    });

    test('a narrow garment: more backdrop beside it, up to the minimum side; the shadow follows its outline', () async {
      // A 60×400 tie: its crop would be 124 wide, so it is centred on 256:
      // (256 − 124) / 2 = 66 more on each side, the tie from x = 98.
      final composed = await const StudioCutout().compose(
        await garment(800, 800, const Rect.fromLTWH(300, 200, 60, 400)),
      );
      final o = await decode(composed!);
      expect((o.width, o.height), (256, 400 + 32 + 44));
      expect(r8(o.at(97, 32 + 200)), lessThan(r8(backdrop) - 8), reason: 'just left of it: the soft shadow');
      expect(o.at(98, 32 + 200), red);
      expect(o.at(98 + 59, 32 + 200), red);
      expect(o.at(98 + 60 + 40, 32 + 200), near(backdrop), reason: 'beside it, beyond the blur');
      expect(r8(o.at(98 + 30, 32 + 400 + 6)), lessThan(r8(backdrop) - 12), reason: 'its shadow, below it');
      expect(o.at(98 + 60 + 40, 32 + 400 + 6), near(backdrop), reason: 'no shadow beyond its outline');
    });
  });

  group('no cut-out', () {
    test('nothing recognised (fully transparent)', () async {
      expect(await const StudioCutout().compose(await png(600, 600, (_) {})), isNull);
    });

    test('only faint pixels', () async {
      final faint = await garment(600, 600, const Rect.fromLTWH(0, 0, 600, 600), colour: const Color(0x14FF0000));
      expect(await const StudioCutout().compose(faint), isNull);
    });

    test('under 2 % of the photo', () async {
      // 110×110 = 12 100 of 800 000 pixels (1.5 %).
      expect(
        await const StudioCutout().compose(await garment(1000, 800, const Rect.fromLTWH(10, 10, 110, 110))),
        isNull,
      );
    });

    test('2 % or more is kept', () async {
      // 260×260 = 8.5 %: crop 302×310 (margin 21, offset 8).
      final o = await decode(
        (await const StudioCutout().compose(await garment(1000, 800, const Rect.fromLTWH(10, 10, 260, 260))))!,
      );
      expect((o.width, o.height), (302, 310));
    });

    test('a garment too small to be sharp', () async {
      // The crop's longer side is the height: L + 2 × margin + offset.
      // 200 → 200 + 32 + 6 = 238; 215 → 215 + 34 + 6 = 255: refused.
      // 216 → 216 + 34 + 6 = 256 (and 250 wide, widened to 256): kept.
      for (final side in [200.0, 215.0]) {
        expect(
          await const StudioCutout().compose(await garment(1000, 800, Rect.fromLTWH(10, 10, side, side))),
          isNull,
          reason: '$side',
        );
      }
      final o = await decode(
        (await const StudioCutout().compose(await garment(1000, 800, const Rect.fromLTWH(10, 10, 216, 216))))!,
      );
      expect((o.width, o.height), (256, 256));
    });

    test('exactly 2 % of the photo is enough, one row less is not', () async {
      // 10×320 = 3 200 of 400 × 400 = 160 000 pixels: exactly 2 %; its crop
      // (margin 26, offset 10) is 62×382, widened to 256×382.
      final o = await decode(
        (await const StudioCutout().compose(await garment(400, 400, const Rect.fromLTWH(100, 40, 10, 320))))!,
      );
      expect((o.width, o.height), (256, 382));
      // 10×319 = 3 190: under 2 %.
      expect(
        await const StudioCutout().compose(await garment(400, 400, const Rect.fromLTWH(100, 40, 10, 319))),
        isNull,
      );
    });

    test('not an image', () async {
      expect(await const StudioCutout().compose(Uint8List.fromList([1, 2, 3, 4])), isNull);
    });
  });

  group('platform remover', () {
    final photo = Uint8List.fromList(List.generate(64, (i) => i));
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(() => messenger.setMockMethodCallHandler(channel, null));

    test('asks the phone for the garment and composes it', () async {
      final fg = await garment(1000, 800, const Rect.fromLTWH(300, 200, 300, 400));
      final calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls.add(call);
        return fg;
      });
      final cut = await const PlatformBackgroundRemover(supported: true).cutout(photo);
      expect(calls.single.method, 'foreground');
      expect(calls.single.arguments, photo);
      final o = await decode(cut!);
      expect((o.width, o.height), (364, 476));
    });

    test('the phone found nothing: the photo is kept', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => null);
      expect(await const PlatformBackgroundRemover(supported: true).cutout(photo), isNull);
    });

    test('the phone fails or has no handler: the photo is kept', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'vision'));
      expect(await const PlatformBackgroundRemover(supported: true).cutout(photo), isNull);
      messenger.setMockMethodCallHandler(channel, null);
      expect(await const PlatformBackgroundRemover(supported: true).cutout(photo), isNull);
    });

    test('the phone never answers: the photo is kept after the limit', () async {
      final never = Completer<Uint8List?>();
      messenger.setMockMethodCallHandler(channel, (_) => never.future);
      final r = const PlatformBackgroundRemover(supported: true, timeout: Duration(milliseconds: 50)).cutout(photo);
      expect(await r, isNull);
    });

    test('the phone answers with something that is no garment: the photo is kept', () async {
      messenger.setMockMethodCallHandler(channel, (_) async => Uint8List.fromList([9, 9, 9]));
      expect(await const PlatformBackgroundRemover(supported: true).cutout(photo), isNull);
    });

    test('other platforms: the phone is not asked', () async {
      var asked = false;
      messenger.setMockMethodCallHandler(channel, (_) async {
        asked = true;
        return null;
      });
      expect(await const PlatformBackgroundRemover(supported: false).cutout(photo), isNull);
      // The real platform check: these tests run on Linux or macOS.
      expect(await const PlatformBackgroundRemover().cutout(photo), isNull);
      expect(asked, isFalse);
    });
  });
}
