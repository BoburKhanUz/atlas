import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';

/// The owner's picture of a clothes rack: the language screen and the first
/// step of the sign-in. Its ground is near-white, so in the light look it
/// takes the page's own colour; in the dark look the picture is the copy with
/// that white removed (`tool/design/language_dark.py`), straight on the dark
/// page: no white rectangle and no card (owner, 2026-12-23). Decorative:
/// screen readers skip it.
class RackPicture extends StatelessWidget {
  const RackPicture({super.key, required this.page, this.height});

  static const light = 'assets/illustrations/language.webp';
  static const dark = 'assets/illustrations/language_dark.webp';

  /// The colour of the page the picture stands on.
  final Color page;
  final double? height;

  /// The picture's ground is #FEFEFE: scaled so that it becomes exactly [page].
  ColorFilter get _onPage {
    const ground = 254 / 255;
    return ColorFilter.matrix([
      page.r / ground, 0, 0, 0, 0, //
      0, page.g / ground, 0, 0, 0, //
      0, 0, page.b / ground, 0, 0, //
      0, 0, 0, 1, 0,
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = context.palette.isDark;
    final picture = Image.asset(
      isDark ? dark : light,
      height: height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
    );
    return ExcludeSemantics(
      child: isDark ? picture : ColorFiltered(colorFilter: _onPage, child: picture),
    );
  }
}
