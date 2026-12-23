import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// A choice among several (the editor mockup's attribute pills): white with
/// a hairline edge, or violet with a check when [selected]; a colour choice
/// leads with its [swatch]. As wide as its label (two lines rather than cut),
/// compact to the eye but a 48 pt target. [onTap] null: shown, not choosable.
class LooklyChoicePill extends StatelessWidget {
  const LooklyChoicePill({super.key, required this.label, required this.selected, required this.onTap, this.swatch});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final Color? swatch;

  /// A choice: the selection tick (ui-checklist, Interaction) when the tap
  /// changes what is chosen, read once the caller has rebuilt the pill. The
  /// chosen pill tapped again where only one can be chosen changes nothing,
  /// so it does not tick; in a multiple choice it is unchosen and ticks.
  void _tap(BuildContext context) {
    final element = context as Element;
    onTap!();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final now = element.mounted ? element.widget : null;
      if (now is LooklyChoicePill && now.selected != selected) unawaited(HapticFeedback.selectionClick());
    });
  }

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final tap = onTap == null ? null : () => _tap(context);
    final scaler = MediaQuery.textScalerOf(context);
    final fg = selected ? context.palette.onAccent : context.palette.ink;
    final check = LucideIcon(LucideGlyph.check, size: 16, color: fg);
    const gap = SizedBox(width: 6);
    const radius = BorderRadius.all(Radius.circular(AtlasRadii.pill));
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        gradient: selected ? context.palette.violetCard : null,
        color: selected ? null : context.palette.surface,
        borderRadius: radius,
        border: Border.all(color: selected ? context.palette.accentVivid : context.palette.hairline, width: 1.5),
        boxShadow: selected ? context.shadows.lift : null,
      ),
      child: ConstrainedBox(
        // 38 pt at text 1.0, growing with the text.
        constraints: BoxConstraints(minHeight: 16 + scaler.scale(22), minWidth: kAtlasMinTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (swatch != null) ...[
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? context.palette.onAccent : context.palette.swatchRing,
                      width: 1.5,
                    ),
                  ),
                ),
                gap,
              ] else if (selected) ...[
                check,
                gap,
              ],
              Flexible(
                child: Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  textWidthBasis: TextWidthBasis.longestLine,
                  style: Theme.of(context).textTheme.labelLarge
                      ?.copyWith(fontSize: 14, fontWeight: FontWeight.w600, color: fg),
                ),
              ),
              if (swatch != null && selected) ...[gap, check],
            ],
          ),
        ),
      ),
    );
    // One node that keeps the tap (excludeSemantics drops the InkWell's own).
    return Semantics(
      button: true,
      selected: selected,
      enabled: enabled,
      focusable: enabled,
      label: label,
      onTap: tap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled ? 1 : 0.5, // as a disabled LooklyPillButton
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            customBorder: const StadiumBorder(),
            onTap: tap,
            child: ConstrainedBox(
              // The pill centred in a 48 pt tall target.
              constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
              child: Center(widthFactor: 1, heightFactor: 1, child: pill),
            ),
          ),
        ),
      ),
    );
  }
}
