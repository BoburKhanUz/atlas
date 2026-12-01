import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// The stylist's face in the whole app (owner decision, 2026-12-01: the
/// "yulduzcha", the 3D sparkle on a violet circle; no robot). The picture is
/// cut from the approved intro illustration (design/m5-intro-3-illustration.png).
class StylistAvatar extends StatelessWidget {
  const StylistAvatar({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(shape: BoxShape.circle, boxShadow: AtlasShadows.lift),
        child: Image.asset('assets/brand/stylist_avatar.webp', width: size, height: size, fit: BoxFit.cover),
      ),
    );
  }
}
