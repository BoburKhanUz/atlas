import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'atlas_brand.dart';

/// The Lookly mark above its name, centred: About (`design/m5-about.jpg`)
/// and, through [LooklyMark.signIn], the e-mail sign-in.
class LooklyMark extends StatelessWidget {
  /// The name in proportion to the mark, close under it (About).
  const LooklyMark({super.key, this.size = 80}) : nameSize = null;

  /// The e-mail sign-in's mockup (`design/m5-sign-in.png`): a heavier name
  /// of [nameSize] a little further under the mark.
  const LooklyMark.signIn({super.key, required this.size, required double this.nameSize});

  /// The mark's side.
  final double size;

  /// The sign-in name's font size; null for About's name.
  final double? nameSize;

  @override
  Widget build(BuildContext context) {
    final signIn = nameSize;
    return Semantics(
      label: AtlasLogo.name,
      excludeSemantics: true,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset('assets/brand/mark.png', width: size, height: size, filterQuality: FilterQuality.medium),
          SizedBox(height: signIn == null ? AtlasSpacing.xxs : AtlasSpacing.xs + 2),
          // Part of the mark: the system text size does not grow it (its
          // name is read out through the label above).
          if (signIn == null)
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
            )
          else
            _HeavyWordmark(fontSize: signIn),
        ],
      ),
    );
  }
}

/// The sign-in's "Lookly" (`design/m5-sign-in.png`): heavier than Manrope's
/// heaviest bundled weight, so the letters are drawn once with a thin
/// outline of their own colour under the filled ones.
class _HeavyWordmark extends StatelessWidget {
  const _HeavyWordmark({required this.fontSize});

  final double fontSize;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.displaySmall
        ?.copyWith(fontWeight: FontWeight.w800, fontSize: fontSize, letterSpacing: 0, height: 1);
    final outline = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = fontSize * 0.025
      ..strokeJoin = StrokeJoin.round
      ..color = context.palette.ink;
    return Stack(
      children: [
        Text(
          AtlasLogo.name,
          textScaler: TextScaler.noScaling,
          style: style?.copyWith(foreground: outline),
        ),
        Text(
          AtlasLogo.name,
          textScaler: TextScaler.noScaling,
          style: style?.copyWith(color: context.palette.ink),
        ),
      ],
    );
  }
}
