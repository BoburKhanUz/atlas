import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../widgets/lucide_icon.dart';

/// The address field, the twin of `PhoneNumberField`: white with the same
/// soft violet outline, an envelope in front, then the address in bold ink
/// ("siz@example.com" as the example). No visible label: it is read as
/// "Email".
class EmailAddressField extends StatelessWidget {
  const EmailAddressField({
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

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w700,
      fontSize: 18,
      // Off while a request runs, and looks it, as the number field does.
      color: enabled ? p.textPrimary : p.textSecondary,
    );
    final outline = OutlineInputBorder(
      borderRadius: AtlasRadii.field,
      borderSide: BorderSide(color: p.lavenderLine),
    );
    return Semantics(
      label: context.l10n.authEmail,
      child: TextFormField(
        key: const Key('email.address'),
        controller: controller,
        enabled: enabled,
        keyboardType: TextInputType.emailAddress,
        autofillHints: const [AutofillHints.email],
        autocorrect: false,
        enableSuggestions: false,
        textInputAction: TextInputAction.done,
        onFieldSubmitted: (_) => onSubmitted(),
        style: style,
        decoration: InputDecoration(
          errorMaxLines: 3,
          contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 14),
          // The example is shown whole on a narrow phone with large text too.
          hint: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              context.l10n.emailExample,
              style: style?.copyWith(color: p.textSecondary, fontWeight: FontWeight.w500),
            ),
          ),
          enabledBorder: outline,
          disabledBorder: outline,
          focusedBorder: outline.copyWith(borderSide: BorderSide(color: p.lavenderLine, width: 2)),
          // Align: the box the field gives the icon would otherwise stretch
          // the drawing's canvas and put the icon at its top.
          prefixIcon: Align(
            widthFactor: 1,
            heightFactor: 1,
            child: Padding(
              padding: const EdgeInsets.only(left: AtlasSpacing.md, right: AtlasSpacing.sm),
              child: LucideIcon(LucideGlyph.mail, size: 22, color: enabled ? p.accentVivid : p.textSecondary),
            ),
          ),
          prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 52),
        ),
        validator: validator,
      ),
    );
  }
}
