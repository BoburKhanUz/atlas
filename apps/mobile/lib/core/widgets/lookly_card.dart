import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// A card of the M5 screens (Home, Wardrobe): frosted white over the violet
/// haze, the card system's corner, padding and soft violet shadow
/// ([AtlasCards]); tappable when [onTap] is given.
class LooklyCard extends StatelessWidget {
  const LooklyCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AtlasCards.padding),
    this.radius = AtlasCards.shape,
    this.opaque = false,
  });

  final Widget child;

  /// Solid white instead of frosted: behind an illustration whose own
  /// background is white, so no pale box shows around it.
  final bool opaque;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: opaque ? context.palette.surface : context.palette.surface.withValues(alpha: 0.86),
        borderRadius: radius,
        border: Border.all(color: context.palette.surface, width: 1.5),
        boxShadow: context.shadows.tile,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}
