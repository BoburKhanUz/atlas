import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../l10n/l10n.dart';
import '../widgets/labelled_field.dart';

/// The number field (owner's canvas, 2026-12-30): "Telefon raqami" above a
/// white box with `+998` at its front, then the number ("90 123 45 67" as the
/// example). The server takes Uzbek numbers only (M8), so the code is not a
/// choice. When the whole number would not fit at the phone's text size (a
/// narrow phone, large text), the field's text shrinks just enough to fit.
class PhoneNumberField extends StatelessWidget {
  const PhoneNumberField({
    super.key,
    required this.controller,
    required this.enabled,
    required this.validator,
    required this.onSubmitted,
  });

  final TextEditingController controller;
  final bool enabled;
  final FormFieldValidator<String> validator;
  final VoidCallback onSubmitted;

  static const example = '90 123 45 67';
  static const _size = 17.0;

  /// Room the field takes besides the two texts: its padding at both ends,
  /// the gap after the code, the outline and the cursor.
  static const _fixed = AtlasSpacing.md + _gap + AtlasSpacing.sm + 4 + 3 + 4;
  static const _gap = 8.0;

  @override
  Widget build(BuildContext context) {
    final color = enabled ? context.palette.textPrimary : context.palette.textSecondary;
    // A field that is off (a request runs, or SMS was switched off) looks
    // off, as the theme's disabled buttons do.
    final base = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: color);
    return LayoutBuilder(
      builder: (context, box) {
        final scaler = MediaQuery.textScalerOf(context);
        double width(TextScaler s, String text, TextStyle? style) {
          final p = TextPainter(
            text: TextSpan(text: text, style: style),
            textDirection: TextDirection.ltr,
            textScaler: s,
            maxLines: 1,
          )..layout();
          final w = p.width;
          p.dispose();
          return w;
        }

        // Only the number and the code shrink (the hint with them); an error
        // under the field keeps the phone's text size.
        var fit = 1.0;
        final full = base?.copyWith(fontSize: _size);
        final texts = width(scaler, '+998', full) + width(scaler, '00 000 00 00', full);
        final room = box.maxWidth - _fixed;
        if (box.maxWidth.isFinite && texts > room && room > 0) fit = room / texts;
        final number = full?.copyWith(fontSize: _size * fit);
        return LabelledField(
          label: context.l10n.profilePhone,
          child: TextFormField(
            key: const Key('phone.number'),
            controller: controller,
            enabled: enabled,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: const [UzPhoneInputFormatter()],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => onSubmitted(),
            style: number,
            decoration: LabelledField.decoration(context).copyWith(
              hintText: example,
              hintStyle: number?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w500),
              prefixIcon: Padding(
                padding: const EdgeInsets.only(left: AtlasSpacing.md, right: _gap),
                child: ExcludeSemantics(child: Text('+998', style: number)),
              ),
              prefixIconConstraints: const BoxConstraints(),
            ),
            validator: validator,
          ),
        );
      },
    );
  }
}
