import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// A settings row (owner's canvas, 2026-12-30): a violet Lucide icon, the
/// label, an optional [value] (the setting as it is now, in grey), a chevron
/// (or a spinner while it works); at least 54 pt tall. Rows stand in a
/// [LooklyRowGroup].
class LooklySettingsRow extends StatelessWidget {
  const LooklySettingsRow({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.loading = false,
    this.value,
    this.danger = false,
  });
  final LucideGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final String? value;

  /// A step that cannot be undone (deleting the account): in red.
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: label,
      value: value,
      enabled: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
            child: Row(
              children: [
                LucideIcon(glyph, size: 20, color: danger ? p.error : p.accent),
                const SizedBox(width: AtlasSpacing.sm),
                // The value at the end of the row, or under the label when
                // the two do not fit side by side: no word is split.
                Expanded(
                  child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AtlasSpacing.xs,
                    children: [
                      Text(
                        label,
                        style: text.titleMedium?.copyWith(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: danger ? p.error : p.ink,
                        ),
                      ),
                      if (value case final value?)
                        Text(
                          value,
                          style: text.bodyMedium?.copyWith(
                            color: p.textSecondary,
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                if (loading)
                  SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.accent))
                else
                  LucideIcon(LucideGlyph.chevronRight, size: 18, color: p.chevron),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
