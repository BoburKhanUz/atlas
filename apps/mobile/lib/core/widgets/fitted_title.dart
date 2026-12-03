import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A large title that may take several lines but never breaks a word: when
/// its longest word is wider than the room (a narrow phone, large text),
/// the type shrinks just enough for that word to fit. The words are what a
/// line may break between: spaces, and after a hyphen ("ob-havo").
class FittedTitle extends StatelessWidget {
  const FittedTitle(this.text, {super.key, required this.style, this.textAlign = TextAlign.start, this.header = true});

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  /// Read as a heading (false for a label, e.g. under a number).
  final bool header;

  static final _breaks = RegExp(r'[ \t\n]+|(?<=-)');

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final words = text.split(_breaks).where((w) => w.isNotEmpty).toList();
    return LayoutBuilder(
      builder: (context, box) {
        double widest(TextStyle? s) {
          var w = 0.0;
          for (final word in words) {
            final p = TextPainter(
              text: TextSpan(text: word, style: s),
              textDirection: TextDirection.ltr,
              textScaler: scaler,
              maxLines: 1,
            )..layout();
            w = math.max(w, p.width);
            p.dispose();
          }
          return w;
        }

        var fitted = style;
        final size = style?.fontSize;
        if (size != null && box.maxWidth.isFinite && box.maxWidth > 0) {
          // The phone may scale text non-linearly (Android 14+), so a size
          // is measured again after each step rather than assumed.
          var current = size;
          for (var i = 0; i < 6; i++) {
            final w = widest(fitted);
            if (w <= box.maxWidth) break;
            current = current * (box.maxWidth - 1) / w;
            fitted = style!.copyWith(fontSize: current);
          }
        }
        final label = Text(text, textAlign: textAlign, style: fitted);
        return header ? Semantics(header: true, child: label) : label;
      },
    );
  }
}
