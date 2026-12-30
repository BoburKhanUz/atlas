import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// The top of a page opened over the tabs (owner's canvas, 2026-12-30): the
/// back button, the page's [title] beside it (none on a page whose content
/// is its own title) and square buttons ([actions]) on the right.
class LooklyTopBar extends StatelessWidget {
  const LooklyTopBar({super.key, this.title, required this.onBack, this.backKey, this.actions = const []});

  final String? title;

  /// Null: disabled (while a change is sent).
  final VoidCallback? onBack;
  final Key? backKey;

  /// [RoundIconButton]s, left to right.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    return Padding(
      // The buttons line up with the content (44 pt in each 48 pt target).
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen - 2, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          RoundIconButton(
            key: backKey,
            glyph: LucideGlyph.chevronLeft,
            label: context.l10n.commonBack,
            onPressed: onBack,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: title == null
                ? const SizedBox.shrink()
                : Semantics(
                    header: true,
                    // A long title (large text, a narrow phone) shrinks
                    // rather than touch the buttons.
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        maxLines: 1,
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 17, height: 1.3),
                      ),
                    ),
                  ),
          ),
          for (final a in actions) ...[const SizedBox(width: AtlasSpacing.xxs), a],
        ],
      ),
    );
  }
}
