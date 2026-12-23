import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// A row of the settings cards (Profile, About): a Lucide icon on a lavender tile, the
/// label, an optional [value] (the setting as it is now, in grey), a chevron
/// (or a spinner while it works); at least 60 pt tall.
class LooklySettingsRow extends StatelessWidget {
  const LooklySettingsRow({
    super.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.divider = false,
    this.loading = false,
    this.value,
  });
  final LucideGlyph glyph;
  final String label;
  final VoidCallback? onTap;
  final bool divider;
  final bool loading;
  final String? value;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (divider) Divider(height: 1, thickness: 1, color: context.palette.hairline, indent: 56),
        Semantics(
          button: true,
          label: label,
          value: value,
          enabled: onTap != null,
          onTap: onTap,
          excludeSemantics: true,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 60),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xs),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: context.palette.accentSoft,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Center(child: LucideIcon(glyph, size: 22, color: context.palette.accent)),
                    ),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Text(
                        label,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink, fontSize: 17),
                      ),
                    ),
                    if (value case final value?)
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(left: AtlasSpacing.xs, right: AtlasSpacing.xxs),
                          child: Text(
                            value,
                            textAlign: TextAlign.end,
                            style: Theme.of(context).textTheme.bodyLarge
                                ?.copyWith(color: context.palette.textSecondary),
                          ),
                        ),
                      ),
                    if (loading)
                      SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.accent),
                      )
                    else
                      LucideIcon(LucideGlyph.chevronRight, color: context.palette.ink),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
