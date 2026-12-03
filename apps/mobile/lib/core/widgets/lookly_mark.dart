import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'atlas_brand.dart';

/// The Lookly mark above its name, centred (About, sign-in).
class LooklyMark extends StatelessWidget {
  const LooklyMark({super.key, this.size = 80});

  /// The mark's side; the name follows it.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: AtlasLogo.name,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/brand/mark.png', width: size, height: size, filterQuality: FilterQuality.medium),
          const SizedBox(height: AtlasSpacing.xxs),
          // Part of the mark: the system text size does not grow it (its
          // name is read out through the label above).
          Text(
            AtlasLogo.name,
            textScaler: TextScaler.noScaling,
            style: Theme.of(context).textTheme.displaySmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: AtlasColors.ink,
              fontSize: size * 0.55,
              letterSpacing: -size * 0.02,
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}
