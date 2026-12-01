import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// The stylist's face in the whole app (owner decision, 2026-12-01: the
/// "yulduzcha", a white sparkle on a violet circle; no robot), as on the
/// intro slide.
class StylistAvatar extends StatelessWidget {
  const StylistAvatar({super.key, this.size = 48});
  final double size;

  static const _gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AtlasColors.orchid, AtlasColors.accentBright, AtlasColors.accent],
  );

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(shape: BoxShape.circle, gradient: _gradient, boxShadow: AtlasShadows.lift),
        child: Icon(Icons.auto_awesome, color: AtlasColors.onAccent, size: size * 0.5),
      ),
    );
  }
}
