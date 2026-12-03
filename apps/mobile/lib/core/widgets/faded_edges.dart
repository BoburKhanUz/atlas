import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Scrolling content fades out at the top and bottom of its area instead of
/// being cut hard (and never covers the shadow of a header above it).
class FadedEdges extends StatelessWidget {
  const FadedEdges({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ShaderMask(
    blendMode: BlendMode.dstIn,
    shaderCallback: (rect) {
      final edge = rect.height <= 0 ? 0.0 : (AtlasSpacing.md / rect.height).clamp(0.0, 0.5);
      return LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [AtlasColors.sheenClear, AtlasColors.ink, AtlasColors.ink, AtlasColors.sheenClear],
        stops: [0, edge, 1 - edge, 1],
      ).createShader(rect);
    },
    child: child,
  );
}
