import 'dart:async';
import 'dart:math' as math;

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

/// The bottom navigation (owner, 2026-12-30, variant E of the design
/// canvas): the tabs in one white block floating above the bottom edge, and
/// beside it, apart from them as it opens no tab, the violet "+" that adds
/// clothes. The open tab has its icon, filled, on a lavender pill and its label in
/// violet; the others are grey-violet.
class LooklyTabBar extends StatelessWidget {
  const LooklyTabBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
    required this.addLabel,
    required this.onAdd,
  });

  final List<LooklyTab> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  /// What a screen reader calls the "+" ("Kiyim qo‘shish").
  final String addLabel;
  final VoidCallback onAdd;

  /// Height of the block and side of the "+"; with [margin] it is part of
  /// what the pages leave free at their bottom (the bar stands over them).
  static const height = 68.0;
  static const margin = EdgeInsets.fromLTRB(AtlasSpacing.sm, 0, AtlasSpacing.sm, AtlasSpacing.sm);
  static const _shape = BorderRadius.all(Radius.circular(26));

  /// Labels stay one line and one size: at large text sizes all of them
  /// shrink as far as the longest needs in its [width], not each on its own.
  TextScaler _labelScaler(BuildContext context, double width) {
    final scaler = MediaQuery.textScalerOf(context);
    // The open tab's weight is the wider one.
    final style = _TabButton.labelStyle(context, selected: true);
    var widest = 0.0;
    for (final tab in items) {
      final label = TextPainter(
        text: TextSpan(text: tab.label, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      widest = math.max(widest, label.width);
      label.dispose();
    }
    final room = width - 2;
    final size = style?.fontSize ?? 12;
    return widest <= room ? scaler : TextScaler.linear(scaler.scale(size) / size * room / widest);
  }

  @override
  Widget build(BuildContext context) {
    final block = DecoratedBox(
      decoration: BoxDecoration(
        color: context.palette.surface,
        borderRadius: _shape,
        border: Border.all(color: context.palette.hairline),
        boxShadow: context.shadows.floating,
      ),
      child: Material(
        type: MaterialType.transparency,
        borderRadius: _shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
          child: LayoutBuilder(
            builder: (context, box) {
              final scaler = _labelScaler(context, box.maxWidth / items.length);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, tab) in items.indexed)
                    Expanded(
                      child: _TabButton(
                        tab: tab,
                        selected: i == selectedIndex,
                        labelScaler: scaler,
                        onTap: () {
                          // Another tab: the selection tick; the open one scrolls to its top.
                          if (i != selectedIndex) unawaited(HapticFeedback.selectionClick());
                          onSelected(i);
                        },
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
    return Padding(
      padding: margin.add(EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom)),
      child: SizedBox(
        height: height,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: block),
            const SizedBox(width: AtlasSpacing.xs),
            _AddButton(label: addLabel, onTap: onAdd),
          ],
        ),
      ),
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    onTap: onTap,
    excludeSemantics: true,
    child: Tooltip(
      message: label,
      excludeFromSemantics: true,
      child: DecoratedBox(
        decoration: BoxDecoration(borderRadius: LooklyTabBar._shape, boxShadow: context.shadows.add),
        child: Material(
          color: context.palette.accentFill,
          borderRadius: LooklyTabBar._shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: const Key('shell.addItem'),
            onTap: onTap,
            child: SizedBox(
              width: LooklyTabBar.height,
              child: Center(
                child: LucideIcon(LucideGlyph.plus, size: 28, stroke: 2.6, color: context.palette.onAccent),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _TabButton extends StatelessWidget {
  const _TabButton({required this.tab, required this.selected, required this.labelScaler, required this.onTap});

  final LooklyTab tab;
  final bool selected;
  final TextScaler labelScaler;
  final VoidCallback onTap;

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
        borderRadius: LooklyTabBar._shape,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: AtlasMotion.of(context, AtlasMotion.normal),
              curve: AtlasMotion.curve,
              width: 50,
              height: 30,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected ? context.palette.accentSoft : null,
                borderRadius: BorderRadius.circular(AtlasRadii.pill),
              ),
              child: LucideIcon(
                tab.icon,
                size: 22,
                color: color,
                fill: selected ? context.palette.tabFill : null,
                stroke: selected ? 2.2 : 2,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              tab.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              textScaler: labelScaler,
              style: labelStyle(context, selected: selected)?.copyWith(color: color),
            ),
          ],
        ),
      ),
    );
  }
}
