import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'profile_button.dart';

/// The top of a tab (owner's canvas, 2026-12-30): a large bold title on one
/// line (it shrinks rather than breaks at a large text size) with an optional
/// grey [note] after it ("6 ta"), the tab's own [actions] and, on every tab,
/// the way to the profile.
class LooklyHeader extends StatelessWidget {
  const LooklyHeader({super.key, required this.title, this.note, this.noteKey, this.actions = const []});

  final String title;
  final String? note;
  final Key? noteKey;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final note = this.note;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(title, maxLines: 1, style: text.headlineMedium?.copyWith(fontSize: 26, letterSpacing: -0.52)),
                  if (note != null) ...[
                    const SizedBox(width: AtlasSpacing.xs),
                    Text(
                      note,
                      key: noteKey,
                      maxLines: 1,
                      style: text.bodyMedium?.copyWith(
                        color: context.palette.textSecondary,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          for (final a in [...actions, const ProfileButton()]) ...[const SizedBox(width: AtlasSpacing.xxs), a],
        ],
      ),
    );
  }
}
