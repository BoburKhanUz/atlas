import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'atlas_brand.dart';

/// The Lookly mark above its name, centred (About, `design/m5-about.jpg`):
/// the name in proportion to the mark, close under it.
class LooklyMark extends StatelessWidget {
  const LooklyMark({super.key, this.size = 80});

  /// The mark's side.
  final double size;

  @override
  Widget build(BuildContext context) => Semantics(
    label: AtlasLogo.name,
    excludeSemantics: true,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Image.asset('assets/brand/mark.png', width: size, height: size, filterQuality: FilterQuality.medium),
        const SizedBox(height: AtlasSpacing.xxs),
        // Part of the mark: the system text size does not grow it (its name
        // is read out through the label above).
        Text(
          AtlasLogo.name,
          textScaler: TextScaler.noScaling,
          style: Theme.of(context).textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w800,
            color: context.palette.ink,
            fontSize: size * 0.55,
            letterSpacing: -size * 0.02,
            height: 1,
          ),
        ),
      ],
    ),
  );
}
