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

  // Measured on the mockup (m5-home.png, the violet card's sparkles in a
  // square around them), as fractions of that square: each star's centre
  // and the length of its arms.
  const mockup = [(0.6, 0.34, 0.32), (0.22, 0.66, 0.2), (0.86, 0.74, 0.11)];

  testWidgets('three solid four-point stars where the mockup has them', (tester) async {
    final (image, bytes) = await paint(tester, size: 100);
    expect(image.width, 100);
    for (final (x, y, r) in mockup) {
      expect(lit(image, bytes, x, y), isTrue, reason: 'star at ($x, $y) is solid');
      // Its four points reach out along the axes...
      expect(lit(image, bytes, x + 0.7 * r, y), isTrue, reason: 'right point of ($x, $y)');
      expect(lit(image, bytes, x, y - 0.7 * r), isTrue, reason: 'top point of ($x, $y)');
      // ...with curved-in sides between them: not a circle or a diamond.
      expect(lit(image, bytes, x + 0.4 * r, y - 0.4 * r), isFalse, reason: 'between the points of ($x, $y)');
    }
    // The corners are empty.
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
