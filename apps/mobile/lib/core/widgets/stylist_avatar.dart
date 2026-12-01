import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// The stylist's face in the whole app (owner decision, 2026-12-01: the
/// "yulduzcha", the 3D sparkle on a violet circle; no robot). The picture is
/// cut from the approved intro illustration (design/m5-intro-3-illustration.png).
class StylistAvatar extends StatelessWidget {
  const StylistAvatar({super.key, this.size = 48, this.ring = false});
  final double size;

  /// A white ring instead of a drop shadow (on a light card, where a shadow
  /// below would make the avatar look lower than the text beside it).
  final bool ring;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: ring ? const EdgeInsets.all(3) : null,
        decoration: ring
            ? const BoxDecoration(shape: BoxShape.circle, color: AtlasColors.surface)
            : const BoxDecoration(shape: BoxShape.circle, boxShadow: AtlasShadows.lift),
        child: Image.asset('assets/brand/stylist_avatar.webp', fit: BoxFit.cover),
      ),
    );
  }
}
