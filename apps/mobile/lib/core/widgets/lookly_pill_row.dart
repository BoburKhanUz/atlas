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

/// A row of choice pills (the M5 mockups' filters): each pill as wide as its
/// label (never cut), the selected one violet; the row scrolls sideways and
/// fades out at its end to show there is more. A pill looks compact but takes
/// taps over the full 48 pt. [onSelected] null: the choices are shown but
/// cannot change (e.g. while outfits are being made).
class LooklyPillRow extends StatelessWidget {
  const LooklyPillRow({super.key, required this.pills, required this.onSelected});

  final List<LooklyPill> pills;
  final ValueChanged<int>? onSelected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final pillHeight = 14 + scaler.scale(22);
    final rowHeight = pillHeight < 48 ? 48.0 : pillHeight;
    final enabled = onSelected != null;
    return SizedBox(
      height: rowHeight,
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        // Only the mask's alpha matters: opaque, then clear at the end.
        shaderCallback: (rect) => LinearGradient(
          colors: [context.palette.ink, context.palette.ink, context.palette.sheenClear],
          stops: [0, 0.92, 1],
        ).createShader(rect),
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
          itemCount: pills.length,
          separatorBuilder: (_, _) => const SizedBox(width: AtlasSpacing.xxs),
          itemBuilder: (context, i) {
            final p = pills[i];
            final on = p.selected;
            final pill = DecoratedBox(
              decoration: BoxDecoration(
                gradient: on ? context.palette.violetCard : null,
                color: on ? null : context.palette.surface.withValues(alpha: 0.86),
                borderRadius: BorderRadius.circular(AtlasRadii.pill),
                border: Border.all(color: on ? context.palette.accentBright : context.palette.surface, width: 1.5),
                boxShadow: on ? context.shadows.lift : context.shadows.tile,
              ),
              child: SizedBox(
                height: pillHeight,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      p.label,
                      maxLines: 1,
                      style: text.labelLarge?.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: on ? context.palette.onAccent : context.palette.ink,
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
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
                    child: SizedBox(
                      height: rowHeight,
                      child: Center(widthFactor: 1, child: pill),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
