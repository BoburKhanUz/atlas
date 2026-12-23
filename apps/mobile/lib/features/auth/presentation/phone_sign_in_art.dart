import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/sparkle_cluster.dart';

/// The phone sign-in's picture (the owner's mockup
/// `design/m8-phone-sign-in.jpg`): a phone with a handset on its screen,
/// rising from a lavender circle, with sparkles at either side. Decorative:
/// the title under it says what the screen is for. Sizes and places are
/// fractions of the circle, measured on the mockup.
class PhoneSignInArt extends StatelessWidget {
  const PhoneSignInArt({super.key, required this.size});

  /// The circle's diameter; the picture is [size] high and 1.6 × [size] wide.
  final double size;

  /// Each star as (centre x, centre y, radius) from the circle's centre.
  static const _stars = [(0.62, -0.21, 0.085), (0.75, -0.1, 0.036), (-0.68, 0.02, 0.075)];

  @override
  Widget build(BuildContext context) {
    final s = size;
    final centre = Offset(s * 0.8, s * 0.5);
    return ExcludeSemantics(
      child: SizedBox(
        width: s * 1.6,
        height: s,
        child: Stack(
          children: [
            Positioned(
              left: centre.dx - s / 2,
              top: 0,
              child: SizedBox.square(
                dimension: s,
                child: ClipOval(child: CustomPaint(painter: _PhonePainter(context.palette))),
              ),
            ),
            Positioned(
              left: centre.dx - s * 0.1,
              top: s * 0.41,
              child: LucideIcon(LucideGlyph.phoneFilled, size: s * 0.2, color: context.palette.accentBright),
            ),
            for (final (x, y, r) in _stars)
              Positioned(
                left: centre.dx + (x - r) * s,
                top: centre.dy + (y - r) * s,
                child: SparkleCluster(
                  size: 2 * r * s,
                  color: context.palette.accentBright,
                  stars: const [(0.5, 0.5, 0.5)],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// The circle and the phone in it: a tall outline with rounded corners, the
/// camera's pill at its top edge and two side buttons at its left, running
/// past the circle's bottom (the circle clips it).
class _PhonePainter extends CustomPainter {
  _PhonePainter(this.palette);
  final AtlasPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.drawCircle(size.center(Offset.zero), s / 2, Paint()..color = palette.accentSoft);
    final w = s * 0.46;
    final left = (size.width - w) / 2;
    final top = s * 0.18;
    final body = RRect.fromRectAndRadius(Rect.fromLTWH(left, top, w, s), Radius.circular(s * 0.09));
    final line = palette.accentBright.withValues(alpha: 0.55);
    canvas
      ..drawRRect(
        body,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [palette.surface.withValues(alpha: 0.9), palette.surface.withValues(alpha: 0.4)],
          ).createShader(body.outerRect),
      )
      ..drawRRect(
        body,
        Paint()
          ..color = line
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.018,
      );
    final fill = Paint()..color = line;
    // The camera's pill, hanging from the top edge.
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, top + s * 0.025), width: s * 0.22, height: s * 0.05),
        Radius.circular(s * 0.025),
      ),
      fill,
    );
    // The side buttons: a short one above a long one.
    for (final (y, length) in [(0.38, 0.07), (0.47, 0.15)]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left - s * 0.024, s * y, s * 0.02, s * length),
          Radius.circular(s * 0.01),
        ),
        fill,
      );
    }
  }

  @override
  bool shouldRepaint(_PhonePainter old) => old.palette != palette;
}
