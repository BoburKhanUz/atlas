import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// A large title that may take several lines but never breaks a word: when
/// its longest word is wider than the room (a narrow phone, large text),
/// the type shrinks just enough for that word to fit.
class FittedTitle extends StatelessWidget {
  const FittedTitle(this.text, {super.key, required this.style, this.textAlign = TextAlign.start});

  final String text;
  final TextStyle? style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        var widest = 0.0;
        for (final word in text.split(RegExp(r'\s+'))) {
          final p = TextPainter(
            text: TextSpan(text: word, style: style),
            textDirection: TextDirection.ltr,
            textScaler: scaler,
            maxLines: 1,
          )..layout();
          widest = math.max(widest, p.width);
          p.dispose();
        }
        final size = style?.fontSize;
        final shrink = widest <= box.maxWidth || size == null ? 1.0 : (box.maxWidth - 1) / widest;
        return Semantics(
          header: true,
          child: Text(
            text,
            textAlign: textAlign,
            style: shrink == 1 ? style : style?.copyWith(fontSize: size! * shrink),
          ),
        );
      },
    );
  }
}
