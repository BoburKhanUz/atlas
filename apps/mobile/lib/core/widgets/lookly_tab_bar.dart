import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// One tab of [LooklyTabBar].
@immutable
class LooklyTab {
  const LooklyTab({required this.label, required this.icon});

  final String label;

  /// A Lucide icon (owner, 2026-12-02), the same open or not; the colour
  /// and the pill show which tab is open.
  final LucideGlyph icon;
}

/// The bottom navigation of the owner's mockups (apps/mobile/design/
/// m5-home.png): a capsule of translucent white floating above the bottom
/// edge; the current tab is a lavender pill with its Lucide icon and label in
/// violet, the others grey-violet (owner, 2026-12-02).
///
/// The shell stands it on the page background, so no page content shows
/// through or around it (UI/UX phase 1); where the platform asks for less
/// transparency (high contrast), it is opaque white.
class LooklyTabBar extends StatelessWidget {
  const LooklyTabBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  final List<LooklyTab> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Height of the capsule; with [margin] it is part of what the pages
  /// leave free at their bottom (the bar stands over them).
  static const height = 68.0;
  static const margin = EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm);

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final capsule = Container(
      height: height,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: opaque ? context.palette.surface : context.palette.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        border: Border.all(color: context.palette.surface.withValues(alpha: 0.8)),
      ),
      child: Row(
        children: [
          // Each tab as wide as its label needs (bold, as when selected), and
          // the room left shared out in the same proportion: so "Bosh sahifa"
          // is not shrunk to fit a fifth of the bar.
          for (final (i, width) in _labelWidths(context).indexed)
            Expanded(
              flex: width.ceil(),
              child: _TabButton(
                tab: items[i],
                selected: i == selectedIndex,
                onTap: () {
                  // Another tab: the selection tick; the open one scrolls to its top.
                  if (i != selectedIndex) unawaited(HapticFeedback.selectionClick());
                  onSelected(i);
                },
              ),
            ),
        ],
      ),
    );
    return Padding(
      padding: margin.add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          boxShadow: context.shadows.floating,
        ),
        child: ClipRRect(borderRadius: BorderRadius.circular(AtlasRadii.pill), child: capsule),
      ),
    );
  }
}

extension on LooklyTabBar {
  /// The width each label needs with its padding, at the current text size.
  List<double> _labelWidths(BuildContext context) {
    final style = _TabButton.labelStyle(context, selected: true);
    final scaler = MediaQuery.textScalerOf(context);
    return [
      for (final tab in items)
        (TextPainter(
              text: TextSpan(text: tab.label, style: style),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout()).width +
            2 * _TabButton.labelPadding,
    ];
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.selected, required this.onTap});

  final LooklyTab tab;
  final bool selected;
  final VoidCallback onTap;

  /// Room between the label and the pill's rounded ends.
  static const labelPadding = 9.0;

  static TextStyle? labelStyle(BuildContext context, {required bool selected}) =>
      Theme.of(context).textTheme.labelSmall?.copyWith(fontWeight: selected ? FontWeight.w700 : FontWeight.w600);

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.palette.accent : context.palette.tabInactive;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      onTap: onTap,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        child: AnimatedContainer(
          duration: AtlasMotion.of(context, AtlasMotion.normal),
          curve: AtlasMotion.curve,
          decoration: BoxDecoration(
            color: selected ? context.palette.accentSoft : null,
            borderRadius: BorderRadius.circular(AtlasRadii.pill),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              LucideIcon(tab.icon, color: color),
              const SizedBox(height: 2),
              // Labels stay one line: they shrink rather than wrap at large text sizes.
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: labelPadding),
                  child: Text(
                    tab.label,
                    maxLines: 1,
                    style: labelStyle(context, selected: selected)?.copyWith(color: color),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
