import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import 'lucide_icon.dart';

/// The picture above the title of a page of the sign-in and the profile's
/// steps (owner's canvas, 2026-12-30): a violet icon on a soft violet
/// circle. Decoration only: a screen reader skips it.
class AuthIllustration extends StatelessWidget {
  const AuthIllustration(this.glyph, {super.key, this.pictureKey});

  final LucideGlyph glyph;

  /// The key of the circle.
  final Key? pictureKey;

  @override
  Widget build(BuildContext context) => Container(
    key: pictureKey,
    width: 80,
    height: 80,
    alignment: Alignment.center,
    decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette.accentSoft),
    child: LucideIcon(glyph, size: 36, color: context.palette.accent),
  );
}
