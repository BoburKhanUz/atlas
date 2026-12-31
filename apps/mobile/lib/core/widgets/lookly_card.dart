import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// A card (owner's canvas, 2026-12-30): white with a hairline, flat;
/// tappable when [onTap] is given.
class LooklyCard extends StatelessWidget {
  const LooklyCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(AtlasCards.padding),
    this.radius = AtlasCards.shape,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;
  final BorderRadius radius;

  @override
  Widget build(BuildContext context) => Material(
    color: context.palette.surface,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: radius,
      side: BorderSide(color: context.palette.hairline),
    ),
    child: InkWell(
      onTap: onTap,
      child: Padding(padding: padding, child: child),
    ),
  );
}

/// Settings rows that belong together, in one card with lines between them.
class LooklyRowGroup extends StatelessWidget {
  const LooklyRowGroup({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LooklyCard(
    padding: EdgeInsets.zero,
    radius: AtlasRadii.card,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, row) in children.indexed) ...[
          if (i > 0) Divider(height: 1, thickness: 1, color: context.palette.hairline),
          row,
        ],
      ],
    ),
  );
}
