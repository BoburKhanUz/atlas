import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lookly_pill_button.dart';
import 'lucide_icon.dart';

/// One action under a [LooklyNotice]'s text.
@immutable
class LooklyNoticeAction {
  const LooklyNoticeAction({required this.key, required this.label, required this.onPressed, this.glyph});

  final Key key;
  final String label;

  /// Null: disabled.
  final VoidCallback? onPressed;
  final LucideGlyph? glyph;
}

/// The amber notice (M5.21): something to know or to check, never an
/// error: an outcome that is not known, a draft text, a result the AI was
/// unsure of. One look on every screen: the soft amber card, its icon and
/// its text in amber, its actions under it as full-width white pills.
class LooklyNotice extends StatelessWidget {
  const LooklyNotice({
    super.key,
    required this.message,
    this.glyph = LucideGlyph.circleAlert,
    this.actions = const [],
    this.liveRegion = false,
    this.compact = false,
  });

  final String message;

  /// What the notice is about, as the approved screens show it: the alert
  /// circle (default), a question for an outcome that is not known, a file
  /// for a draft text, the info sign for a hint.
  final LucideGlyph glyph;
  final List<LooklyNoticeAction> actions;

  /// Announced when it appears (the result of something the user did).
  final bool liveRegion;

  /// Inside a card or a narrow strip: the inner corner, less padding and a
  /// smaller icon closer to the text.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.warningSoft,
        borderRadius: compact ? const BorderRadius.all(Radius.circular(AtlasCards.inner)) : AtlasRadii.card,
      ),
      child: Padding(
        padding: EdgeInsets.all(compact ? AtlasSpacing.sm : AtlasSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LucideIcon(glyph, size: compact ? 20 : 22, color: context.palette.warning),
                SizedBox(width: compact ? AtlasSpacing.xs : AtlasSpacing.sm),
                Expanded(
                  child: Semantics(
                    liveRegion: liveRegion,
                    child: Text(
                      message,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.warning),
                    ),
                  ),
                ),
              ],
            ),
            for (final (i, a) in actions.indexed) ...[
              SizedBox(height: i == 0 ? AtlasSpacing.sm : AtlasSpacing.xs),
              PillWholeWords(
                label: a.label,
                child: LooklyPillButton(
                  key: a.key,
                  label: a.label,
                  glyph: a.glyph,
                  filled: false,
                  expand: true,
                  onPressed: a.onPressed,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
