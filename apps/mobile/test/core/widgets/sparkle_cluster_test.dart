import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_mobile/core/widgets/sparkle_cluster.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The Home mockup's sparkles (m5-home.png): three solid four-point stars,
/// a large one, a smaller one down-left and a small one down-right.
void main() {
  Future<(ui.Image, ByteData)> paint(WidgetTester tester, {double size = 40}) async {
    final key = GlobalKey();
    await tester.pumpWidget(
      Center(
        child: RepaintBoundary(
          key: key,
          child: ColoredBox(
            color: const Color(0xFF000000),
            child: SparkleCluster(size: size, color: const Color(0xFFFFFFFF)),
          ),
        ),
      ),
    );
    final image = (await tester.runAsync(
      () => (tester.renderObject(find.byKey(key)) as RenderRepaintBoundary).toImage(),
    ))!;
    final bytes = (await tester.runAsync(() => image.toByteData()))!;
    return (image, bytes);
  }

  bool lit(ui.Image image, ByteData bytes, double fx, double fy) {
    final x = (fx * image.width).round().clamp(0, image.width - 1);
    final y = (fy * image.height).round().clamp(0, image.height - 1);
    return bytes.getUint8((y * image.width + x) * 4) > 200;
  }

  testWidgets('three solid stars: each centre is filled, the gaps between them are not', (tester) async {
    final (image, bytes) = await paint(tester);
    expect(image.width, 40);
    for (final (x, y) in SparkleCluster.centres) {
      expect(lit(image, bytes, x, y), isTrue, reason: 'star at ($x, $y) is solid');
    }
    // Between the points of a star (concave sides) and in the corners: empty.
    expect(lit(image, bytes, 0.02, 0.02), isFalse);
    expect(lit(image, bytes, 0.98, 0.02), isFalse);
  });

  testWidgets('decorative: nothing is read aloud', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SparkleCluster(size: 40, color: Color(0xFFFFFFFF))),
      ),
    );
    expect(find.semantics.byLabel(RegExp('.')), findsNothing);
    semantics.dispose();
  });
}
