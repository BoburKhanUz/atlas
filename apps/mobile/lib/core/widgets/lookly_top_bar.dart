import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// The top of a detail page in the M5 mockups (outfit, colour profile, selfie
/// analysis): the round back button on the left, the title centred on the
/// screen, round buttons ([actions]) on the right.
class LooklyTopBar extends StatelessWidget {
  const LooklyTopBar({
    super.key,
    required this.title,
    required this.onBack,
    this.backKey,
    this.actions = const [],
    this.actionSlots = 1,
  });

  final String title;

  /// Null: disabled (while a change is sent).
  final VoidCallback? onBack;
  final Key? backKey;

  /// [RoundIconButton]s, left to right.
  final List<Widget> actions;

  /// How many buttons the right side is sized for, so the title stays put
  /// when the actions appear after loading.
  final int actionSlots;

  @override
  Widget build(BuildContext context) {
    final slots = actionSlots < actions.length ? actions.length : actionSlots;
    // Each side as wide as the right's buttons, so the title is centred on the screen.
    final side = slots <= 1 ? 48.0 : 48.0 * slots + AtlasSpacing.xs * (slots - 1);
    return Padding(
      // The circles line up with the content (a 44 pt circle in each 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.xxs, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          SizedBox(
            width: side,
            child: Align(
              alignment: Alignment.centerLeft,
              child: RoundIconButton(
                key: backKey,
                glyph: LucideGlyph.chevronLeft,
                label: context.l10n.commonBack,
                onPressed: onBack,
              ),
            ),
          ),
          Expanded(
            // Room on both sides, so a long title (large text, a narrow
            // phone) shrinks before it touches the buttons and stays centred.
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs),
              child: Semantics(
                header: true,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    title,
                    maxLines: 1,
                    style: Theme.of(context).textTheme.titleLarge
                        ?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
            width: side,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                for (final (i, a) in actions.indexed) ...[if (i > 0) const SizedBox(width: AtlasSpacing.xs), a],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
