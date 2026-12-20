import 'package:material_ui/material_ui.dart';

/// The Home mockup's sparkles (`design/m5-home.png`): three solid
/// four-point stars, a large one, a smaller one down-left and a small one
/// down-right. Decorative: nothing is read aloud. The Lucide set has only an
/// outlined sparkle, which does not match the mockup's solid stars.
class SparkleCluster extends StatelessWidget {
  const SparkleCluster({super.key, required this.size, required this.color, this.stars = homeStars});

  final double size;
  final Color color;

  /// Each star as (centre x, centre y, radius), as fractions of [size].
  final List<(double, double, double)> stars;

  /// Home's three stars.
  static const homeStars = [(0.6, 0.34, 0.32), (0.22, 0.66, 0.2), (0.86, 0.74, 0.11)];

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(size: Size.square(size), painter: _SparklePainter(color, stars)),
    );
  }
}

class _SparklePainter extends CustomPainter {
  _SparklePainter(this.color, this.stars);
  final Color color;
  final List<(double, double, double)> stars;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final paint = Paint()
      ..color = color
      ..isAntiAlias = true;
    for (final (fx, fy, fr) in stars) {
      final c = Offset(fx * s, fy * s);
      final r = fr * s;
      // Four points joined by inward curves; the control points sit a little
      // off the centre, which gives the full-bodied star of the mockup.
      final k = 0.18 * r;
      final path = Path()
        ..moveTo(c.dx, c.dy - r)
        ..quadraticBezierTo(c.dx + k, c.dy - k, c.dx + r, c.dy)
        ..quadraticBezierTo(c.dx + k, c.dy + k, c.dx, c.dy + r)
        ..quadraticBezierTo(c.dx - k, c.dy + k, c.dx - r, c.dy)
        ..quadraticBezierTo(c.dx - k, c.dy - k, c.dx, c.dy - r)
        ..close();
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_SparklePainter old) => old.color != color || old.stars != stars;
}
