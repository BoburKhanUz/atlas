import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';

/// Lowers the text size under [child], a full-width [LooklyPillButton] with
/// [label] (not dense, with an icon or the spinner), just enough for the
/// label's longest word to fit whole beside the icon in the width it is
/// given: a narrow phone at large text ("Saqlanganlardan", "Saqlanganlar").
class PillWholeWords extends StatelessWidget {
  const PillWholeWords({super.key, required this.label, required this.child, this.width});

  final String label;
  final Widget child;

  /// The button's width, from a caller that knows it: needed under an
  /// [IntrinsicHeight] (the wardrobe grid), where the room cannot be asked.
  final double? width;

  @override
  Widget build(BuildContext context) {
    final known = width;
    if (known != null) return _fit(context, known);
    return LayoutBuilder(builder: (context, box) => _fit(context, box.maxWidth));
  }

  Widget _fit(BuildContext context, double maxWidth) {
    final scaler = MediaQuery.textScalerOf(context);
    final style = LooklyPillButton.labelStyle(context);
    var word = 0.0;
    for (final w in label.split(' ')) {
      final p = TextPainter(
        text: TextSpan(text: w, style: style),
        textDirection: TextDirection.ltr,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      word = math.max(word, p.width);
      p.dispose();
    }
    final room = LooklyPillButton.labelRoom(maxWidth);
    if (word <= room || word == 0) return child;
    final size = style?.fontSize ?? 16;
    return MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scaler.scale(size) / size * room / word)),
      child: child,
    );
  }
}

/// The pill buttons of the M5 mockups: violet gradient ([filled], the main
/// action: "Qo‘shish", "Boshqa variant", "Saqlash") or white without an
/// outline ("Yoqdi", "Yoqmadi"; owner, 2026-12-03). Always one semantics node that keeps its
/// tap; [semanticLabel] when the spoken label differs from [label].
class LooklyPillButton extends StatelessWidget {
  const LooklyPillButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.filled = true,
    this.danger = false,
    this.selected = false,
    this.expand = false,
    this.loading = false,
    this.iconOnly = false,
    this.dense = false,
    this.singleLine = false,
    this.large = false,
    this.tapKey,
    this.semanticLabel,
  }) : assert(!large || !danger, 'the red pill has one size');

  /// Tighter padding, icon and text, for three pills side by side
  /// ("Yoqdi", "Yoqmadi", "Saqlash"); [denseWidth] is the room one needs.
  final bool dense;

  /// The label stays on one line beside its icon: at large text on a narrow
  /// phone it shrinks to fit rather than wrap ("Suhbat boshlash").
  final bool singleLine;

  /// The e-mail sign-in's pills (`design/m5-sign-in.png`): 56 pt tall. A
  /// [filled] one has a 19 pt label on violet from bright at the top to deep
  /// at the bottom, with a soft glow under it; a secondary one (the phone
  /// pill under "Kirish", of the same height) stays white with the usual
  /// label, so its longer words keep to one line.
  final bool large;

  /// The width a dense pill with [label] and an icon needs at the current
  /// text size (to decide whether three fit in a row).
  static double denseWidth(BuildContext context, String label) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 15);
    final painter = TextPainter(
      text: TextSpan(text: label, style: style),
      textDirection: TextDirection.ltr,
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width + 2 * _densePad + 18 + _denseGap + 1;
  }

  /// The label's style of a pill that is not [dense].
  static TextStyle? labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 16);

  /// The room a [width] wide pill that is not [dense] leaves its label beside
  /// an icon or the spinner.
  static double labelRoom(double width) => width - 2 * _pad - _icon - AtlasSpacing.xs - 1;

  static const _pad = 20.0;
  static const _icon = 22.0;
  static const _densePad = 6.0;
  static const _denseGap = 6.0;

  final String label;

  /// Null: disabled.
  final VoidCallback? onPressed;

  /// The icon before the label.
  final LucideGlyph? glyph;
  final bool filled;

  /// Red instead of violet: the main action of a page whose action cannot
  /// be undone (deleting the account).
  final bool danger;

  /// A secondary pill that is on (a given like): soft violet.
  final bool selected;
  final bool expand;

  /// A spinner in place of the icon; taps are ignored.
  final bool loading;

  /// Just the icon, in a 56 pt circle (the label is still read aloud).
  final bool iconOnly;
  final Key? tapKey;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final enabled = onPressed != null && !loading;
    final fg = filled || danger
        ? context.palette.onAccent
        : (selected ? context.palette.accentStrong : context.palette.accent);
    const radius = BorderRadius.all(Radius.circular(AtlasRadii.pill));
    final iconWidget = loading
        ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        : glyph == null
        ? null
        : LucideIcon(glyph!, color: fg, size: iconOnly ? 24 : (dense ? 18 : _icon));
    final labelText = Text(
      label,
      textAlign: TextAlign.center,
      // Two lines hug the icon (no gap from a wide first line's leftover
      // room); a long label on a narrow phone at large text takes a third
      // rather than be cut.
      textWidthBasis: TextWidthBasis.longestLine,
      maxLines: dense || singleLine ? 1 : 3,
      softWrap: !singleLine,
      style: text.titleMedium?.copyWith(
        color: fg,
        fontWeight: dense ? FontWeight.w700 : FontWeight.w800,
        fontSize: dense ? 15 : (large && filled ? 19 : 16),
      ),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      selected: !filled && !danger && selected,
      label: semanticLabel ?? label,
      // Busy: read as in progress (as RoundIconButton is).
      value: loading ? context.l10n.commonBusy : null,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: onPressed == null && !loading ? 0.5 : 1,
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: danger
                ? context.palette.dangerCard
                : (filled ? (large ? context.palette.violetPill : context.palette.violetCard) : null),
            color: filled || danger ? null : (selected ? context.palette.accentSoft : context.palette.surface),
            borderRadius: radius,
            // The secondary pill has no outline (owner, 2026-12-03): white on
            // the haze, lifted by a soft shadow.
            boxShadow: filled && !danger
                ? (large ? context.shadows.pillGlow : context.shadows.lift)
                : context.shadows.tile,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: tapKey,
              borderRadius: radius,
              onTap: enabled ? onPressed : null,
              child: iconOnly && iconWidget != null
                  ? SizedBox.square(dimension: 56, child: Center(child: iconWidget))
                  : ConstrainedBox(
                      constraints: BoxConstraints(minHeight: large ? 56 : 48),
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: dense ? _densePad : _pad, vertical: 10),
                        child: Row(
                          mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (iconWidget != null) ...[
                              iconWidget,
                              SizedBox(width: dense ? _denseGap : AtlasSpacing.xs),
                            ],
                            Flexible(
                              child: singleLine ? FittedBox(fit: BoxFit.scaleDown, child: labelText) : labelText,
                            ),
                          ],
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
