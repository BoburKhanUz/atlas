import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';

/// A round frosted button with a Lucide icon (the item mockup's back, edit
/// and delete): 44 pt to the eye, a 48 pt target, its [label] read aloud and
/// shown on a long press.
class RoundIconButton extends StatelessWidget {
  const RoundIconButton({
    super.key,
    required this.glyph,
    required this.label,
    required this.onPressed,
    this.color = AtlasColors.accent,
    this.loading = false,
  });

  final LucideGlyph glyph;

  /// What screen readers read ("Orqaga", "Tuzatish", "O‘chirish").
  final String label;

  /// Null: disabled.
  final VoidCallback? onPressed;
  final Color color;

  /// A spinner in place of the icon (e.g. while deleting).
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      value: loading ? context.l10n.commonBusy : null,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: label,
        excludeFromSemantics: true,
        // The whole 48 pt square takes the tap (the circle inside is 44 pt
        // and shows the ink).
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 48,
            child: Center(
              child: Opacity(
                opacity: enabled || loading ? 1 : 0.5,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AtlasColors.surface.withValues(alpha: 0.86),
                    shape: BoxShape.circle,
                    border: Border.all(color: AtlasColors.surface, width: 1.5),
                    boxShadow: AtlasShadows.tile,
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    shape: const CircleBorder(),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: onPressed,
                      child: SizedBox.square(
                        dimension: 44,
                        child: Center(
                          child: loading
                              ? SizedBox.square(
                                  dimension: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: color),
                                )
                              : LucideIcon(glyph, size: 22, color: color),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
