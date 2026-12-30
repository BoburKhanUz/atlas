import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/typography.dart';

/// The Lookly mark and wordmark. The mark images are generated from the
/// brand image by `bun run brand:write` (apps/web/scripts/brand.ts), like the
/// app icons. [onDark] for dark grounds: the light mark and a white wordmark.
class AtlasLogo extends StatelessWidget {
  const AtlasLogo({super.key, this.size = 40, this.onDark = false, this.showWordmark = true});

  /// Height of the mark; the wordmark follows it (owner's canvas, 2026-12-30:
  /// 24 pt beside a mark of 44, 17 pt beside one of 28).
  final double size;
  final bool onDark;
  final bool showWordmark;

  static const name = 'Lookly';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.asset(
            onDark ? 'assets/brand/mark_light.png' : 'assets/brand/mark.png',
            width: size,
            height: size,
            filterQuality: FilterQuality.medium,
          ),
          if (showWordmark) ...[
            SizedBox(width: size < 40 ? 8 : 10),
            Text(
              name,
              // Part of the mark, sized with it: the system text size does
              // not grow it (its name is read out through the label above),
              // so it never pushes the mark off a small screen.
              textScaler: TextScaler.noScaling,
              style: AtlasType.title.copyWith(
                fontSize: size < 40 ? size * 17 / 28 : size * 24 / 44,
                height: 1,
                fontWeight: FontWeight.w800,
                letterSpacing: size < 40 ? 0 : -0.02 * size * 24 / 44,
                color: onDark ? context.palette.onAccent : context.palette.ink,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
