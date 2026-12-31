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

/// The buttons of the app (owner's canvas, 2026-12-30): solid violet
/// ([filled], the main action) or white with an outline. Always one semantics
/// node that keeps its tap; [semanticLabel] when the spoken label differs
/// from [label].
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
    this.dense = false,
    this.singleLine = false,
    this.accentGlyph = false,
    this.tapKey,
    this.semanticLabel,
  });

  /// 48 pt instead of 52 and tighter at the sides: inside a card.
  final bool dense;

  /// The label stays on one line beside its icon: at large text on a narrow
  /// phone it shrinks to fit rather than wrap.
  final bool singleLine;

  /// The icon of a white button in violet ("Telegram orqali kirish").
  final bool accentGlyph;

  /// The label's style.
  static TextStyle? labelStyle(BuildContext context) =>
      Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, fontSize: 16, height: 1.25);

  /// The room a [width] wide button that is not [dense] leaves its label
  /// beside an icon or the spinner.
  static double labelRoom(double width) => width - 2 * _pad - _icon - AtlasSpacing.xs - 1;

  static const _pad = 16.0;
  static const _densePad = 8.0;
  static const _icon = 20.0;

  final String label;

  /// Null: disabled.
  final VoidCallback? onPressed;

  /// The icon before the label.
  final LucideGlyph? glyph;
  final bool filled;

  /// Red instead of violet: an action that cannot be undone (deleting the
  /// account).
  final bool danger;

  /// A white button that is on (a given like): soft violet.
  final bool selected;
  final bool expand;

  /// A spinner in place of the icon; taps are ignored.
  final bool loading;
  final Key? tapKey;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final enabled = onPressed != null && !loading;
    final solid = filled || danger;
    final fg = solid
        ? p.onAccent
        : selected
        ? p.accentStrong
        : p.textPrimary;
    final glyphColor = accentGlyph && !solid ? p.accent : fg;
    final icon = loading
        ? SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        : glyph == null
        ? null
        : LucideIcon(glyph!, color: glyphColor, size: _icon);
    final text = Text(
      label,
      textAlign: TextAlign.center,
      // Two lines hug the icon (no gap from a wide first line's leftover
      // room); a long label on a narrow phone at large text takes a third
      // rather than be cut.
      textWidthBasis: TextWidthBasis.longestLine,
      maxLines: singleLine ? 1 : 3,
      softWrap: !singleLine,
      style: labelStyle(context)?.copyWith(color: fg),
    );
    return Semantics(
      button: true,
      enabled: enabled,
      selected: !solid && selected,
      label: semanticLabel ?? label,
      // Busy: read as in progress (as RoundIconButton is).
      value: loading ? context.l10n.commonBusy : null,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: onPressed == null && !loading ? kAtlasDisabledOpacity : 1,
        child: Material(
          color: danger
              ? AtlasColors.error
              : filled
              ? p.accentFill
              : selected
              ? p.accentSoft
              : p.surface,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: AtlasRadii.control,
            side: solid ? BorderSide.none : BorderSide(color: selected ? p.accentSoft : p.outline),
          ),
          child: InkWell(
            key: tapKey,
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: dense ? 48 : 52),
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: dense ? _densePad : _pad, vertical: 6),
                child: Row(
                  mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[icon, const SizedBox(width: AtlasSpacing.xs)],
                    Flexible(
                      child: singleLine ? FittedBox(fit: BoxFit.scaleDown, child: text) : text,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
