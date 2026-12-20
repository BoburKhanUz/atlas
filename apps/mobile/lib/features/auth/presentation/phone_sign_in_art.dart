import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/sparkle_cluster.dart';

/// The phone sign-in's picture (the owner's mockup
/// `design/m8-phone-sign-in.jpg`): a phone with a handset on its screen,
/// rising from a lavender circle, with sparkles at either side. Decorative:
/// the title under it says what the screen is for.
class PhoneSignInArt extends StatelessWidget {
  const PhoneSignInArt({super.key, required this.size});

  /// The circle's diameter; the picture is [size] high and 1.8 × [size] wide.
  final double size;

  /// The large star and the small one at the upper right.
  static const _rightStars = [(0.36, 0.42, 0.34), (0.86, 0.8, 0.16)];

  /// The single star at the left.
  static const _leftStars = [(0.5, 0.5, 0.42)];

  @override
  Widget build(BuildContext context) {
    final s = size;
    return ExcludeSemantics(
      child: SizedBox(
        width: s * 1.8,
        height: s,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Container(
              width: s,
              height: s,
              decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AtlasColors.iconTile),
            ),
            SizedBox.square(
              dimension: s,
              child: ClipOval(child: CustomPaint(painter: _PhonePainter())),
            ),
            Positioned(
              top: s * 0.47,
              child: LucideIcon(LucideGlyph.phone, size: s * 0.2, color: AtlasColors.accentBright),
            ),
            Positioned(
              right: 0,
              top: s * 0.08,
              child: SparkleCluster(size: s * 0.34, color: AtlasColors.accentBright, stars: _rightStars),
            ),
            Positioned(
              left: s * 0.06,
              top: s * 0.4,
              child: SparkleCluster(size: s * 0.2, color: AtlasColors.accentBright, stars: _leftStars),
            ),
          ],
        ),
      ),
    );
  }
}

/// The phone: a tall outline with rounded top corners and a speaker slot,
/// running past the circle's bottom (the circle clips it).
class _PhonePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final w = s * 0.46;
    final left = (size.width - w) / 2;
    final top = s * 0.17;
    final body = RRect.fromRectAndCorners(
      Rect.fromLTWH(left, top, w, s),
      topLeft: Radius.circular(s * 0.1),
      topRight: Radius.circular(s * 0.1),
    );
    canvas
      ..drawRRect(body, Paint()..color = AtlasColors.surface.withValues(alpha: 0.6))
      ..drawRRect(
        body,
        Paint()
          ..color = AtlasColors.accentBright.withValues(alpha: 0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = s * 0.03,
      );
    final slot = s * 0.16;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: Offset(size.width / 2, top + s * 0.06), width: slot, height: s * 0.028),
        Radius.circular(s * 0.014),
      ),
      Paint()..color = AtlasColors.accentBright.withValues(alpha: 0.6),
    );
  }

  @override
  bool shouldRepaint(_PhonePainter old) => false;
}
