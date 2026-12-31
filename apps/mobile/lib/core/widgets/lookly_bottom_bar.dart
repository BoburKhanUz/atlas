import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// The main action of a page opened over the tabs, pinned at the bottom
/// (owner's canvas, 2026-12-30).
class LooklyBottomBar extends StatelessWidget {
  const LooklyBottomBar({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final inset = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.surface,
        border: Border(top: BorderSide(color: context.palette.hairline)),
      ),
      child: Padding(
        // 20 under the button; above a phone's own bar, 12 are enough.
        padding: EdgeInsets.fromLTRB(
          AtlasSpacing.screen,
          AtlasSpacing.sm,
          AtlasSpacing.screen,
          inset > 0 ? inset + AtlasSpacing.sm : AtlasSpacing.screen,
        ),
        child: child,
      ),
    );
  }
}
