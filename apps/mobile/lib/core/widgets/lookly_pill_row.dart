import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// One choice in a [LooklyPillRow].
@immutable
class LooklyPill {
  const LooklyPill({required this.key, required this.label, required this.selected});
  final Key key;
  final String label;
  final bool selected;
}

/// A row of choice chips (owner's canvas, 2026-12-30): each as wide as its
/// label (never cut), the selected one dark; the row scrolls sideways past
/// the screen's edge. A chip takes taps over the full 48 pt. [onSelected]
/// null: the choices are shown but cannot change (e.g. while outfits are
/// being made).
class LooklyPillRow extends StatelessWidget {
  const LooklyPillRow({super.key, required this.pills, required this.onSelected});

  final List<LooklyPill> pills;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final pillHeight = 24 + scaler.scale(20);
    final rowHeight = pillHeight < 48 ? 48.0 : pillHeight;
    final enabled = onSelected != null;
    return SizedBox(
      height: rowHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
        itemCount: pills.length,
        separatorBuilder: (_, _) => const SizedBox(width: AtlasSpacing.xs),
        itemBuilder: (context, i) {
          final p = pills[i];
          final on = p.selected;
          final pill = DecoratedBox(
            decoration: BoxDecoration(
              color: on ? context.palette.ink : context.palette.surface,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
              border: Border.all(color: on ? context.palette.ink : context.palette.hairline),
            ),
            child: SizedBox(
              height: pillHeight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    p.label,
                    maxLines: 1,
                    style: text.labelLarge?.copyWith(
                      fontSize: 14,
                      letterSpacing: 0,
                      fontWeight: FontWeight.w600,
                      color: on ? context.palette.surface : context.palette.ink,
                    ),
                  ),
                ),
              ),
            ),
          );
          void tap() {
            if (!on) unawaited(HapticFeedback.selectionClick());
            onSelected?.call(i);
          }

          // One node per pill that keeps the tap (excludeSemantics drops the
          // InkWell's own action, so it is given here).
          return Semantics(
            button: true,
            selected: on,
            enabled: enabled,
            label: p.label,
            onTap: enabled ? tap : null,
            excludeSemantics: true,
            child: Material(
              type: MaterialType.transparency,
              child: InkWell(
                key: p.key,
                customBorder: const StadiumBorder(),
                onTap: enabled ? tap : null,
                child: SizedBox(
                  height: rowHeight,
                  child: Center(widthFactor: 1, child: pill),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
