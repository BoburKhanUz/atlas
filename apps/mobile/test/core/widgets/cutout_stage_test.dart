import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/signed_image.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/l10n.dart';

const _garment = Color(0xFF336699);

/// A picture as the wardrobe keeps it: the garment (here the right half) on
/// the baked-in backdrop.
Future<Uint8List> _picture() async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, 40, 40), Paint()..color = AtlasColors.cutout)
    ..drawRect(const Rect.fromLTWH(20, 0, 20, 40), Paint()..color = _garment);
  final image = await recorder.endRecording().toImage(40, 40);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return png!.buffer.asUint8List();
}

/// Two garments side by side in an outfit: the second one's picture lies
/// over a part of the first garment.
void main() {
  for (final (stage, under) in [(true, _garment), (false, AtlasColors.cutout)]) {
    testWidgets('${stage ? 'on' : 'off'} the stage a picture\'s backdrop ${stage ? 'hides nothing' : 'covers'}', (
      tester,
    ) async {
      final bytes = (await tester.runAsync(_picture))!;
      final h = SessionHarness(stored: pair(1));
      SignedImageRef picture(String id) {
        h.backend.handlers['/api/v1/media/users/u1/$id.webp'] = (_) => BytesReply(200, bytes);
        return SignedImageRef(
          imageId: 'stage-$stage-$id',
          url: 'http://api.test/api/v1/media/users/u1/$id.webp?exp=4102444800&sig=abc',
          expiresAt: DateTime.utc(2100),
        );
      }

      final container = ProviderContainer(overrides: appOverrides(h));
      addTearDown(container.dispose);
      await tester.runAsync(h.session.restore);
      final pictures = Stack(
        children: [
          Positioned(left: 0, top: 0, width: 40, height: 40, child: SignedImage(image: picture('one'))),
          Positioned(left: 20, top: 0, width: 40, height: 40, child: SignedImage(image: picture('two'))),
        ],
      );
      final key = GlobalKey();
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: MaterialApp(
            theme: AtlasTheme.light(),
            locale: testLocale,
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: testSupportedLocales,
            home: Center(
              child: RepaintBoundary(
                key: key,
                child: SizedBox(
                  width: 60,
                  height: 40,
                  child: ColoredBox(
                    color: AtlasColors.cutout,
                    child: stage ? CutoutStage(child: pictures) : pictures,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (var i = 0; i < 30; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
      }

      final pixels = (await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage();
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        return data!;
      }))!;
      void expectAt(int x, Color color, String what) {
        final at = (20 * 60 + x) * 4;
        for (final (i, value) in [color.r, color.g, color.b].indexed) {
          expect(pixels.getUint8(at + i), closeTo(value * 255, 2), reason: '$what, channel $i');
        }
      }

      expectAt(10, AtlasColors.cutout, 'the backdrop of the first picture');
      expectAt(30, under, 'the first garment under the second picture\'s backdrop');
      expectAt(50, _garment, 'the second garment keeps its colours');
    });
  }
}
