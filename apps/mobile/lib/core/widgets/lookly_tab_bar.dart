import 'dart:ui' show ImageFilter;

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// One tab of [LooklyTabBar].
@immutable
class LooklyTab {
  const LooklyTab({required this.label, required this.icon, required this.selectedIcon});

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

/// The bottom navigation of the owner's mockups (apps/mobile/design/
/// m5-home.png): a capsule of frosted glass floating above the bottom edge;
/// the current tab is a violet pill with its icon and label in white.
///
/// The glass is a blur of what scrolls behind it ([BackdropFilter]); where
/// the platform asks for less transparency (high contrast), it is opaque.
class LooklyTabBar extends StatelessWidget {
  const LooklyTabBar({super.key, required this.items, required this.selectedIndex, required this.onSelected});

  final List<LooklyTab> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// Height of the capsule; with [margin] it is what the pages leave free
  /// at their bottom (the bar floats over them).
  static const height = 68.0;
  static const margin = EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm);

  @override
  Widget build(BuildContext context) {
    final opaque = MediaQuery.highContrastOf(context);
    final capsule = Container(
      height: height,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: opaque ? AtlasColors.surface : AtlasColors.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(AtlasRadii.pill),
        border: Border.all(color: AtlasColors.surface.withValues(alpha: 0.8)),
      ),
      child: Row(
        children: [
          // Each tab as wide as its label needs (bold, as when selected), and
          // the room left shared out in the same proportion: so "Bosh sahifa"
          // is not shrunk to fit a fifth of the bar.
          for (final (i, width) in _labelWidths(context).indexed)
            Expanded(
              flex: width.ceil(),
              child: _TabButton(tab: items[i], selected: i == selectedIndex, onTap: () => onSelected(i)),
            ),
        ],
      ),
    );
    return Padding(
      padding: margin.add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          boxShadow: AtlasShadows.floating,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(AtlasRadii.pill),
          child: opaque ? capsule : BackdropFilter(filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18), child: capsule),
        ),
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

/// The bright violet of the mockup's current tab.
const _selectedGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [AtlasColors.accentBright, AtlasColors.accent],
);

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
    final color = selected ? AtlasColors.onAccent : AtlasColors.textSecondary;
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
            gradient: selected ? _selectedGradient : null,
            borderRadius: BorderRadius.circular(AtlasRadii.pill),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(selected ? tab.selectedIcon : tab.icon, color: color, size: 24),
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
