import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../widgets/labelled_field.dart';

/// The address field, the twin of `PhoneNumberField`: "Email" above a white
/// box with the address ("siz@example.com" as the example).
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
      fontSize: 17,
      // Off while a request runs, and looks it, as the number field does.
      color: enabled ? p.textPrimary : p.textSecondary,
    );
    return LabelledField(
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
        decoration: LabelledField.decoration(context).copyWith(
          contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 15),
          // The example is shown whole on a narrow phone with large text too.
          hint: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              context.l10n.emailExample,
              style: style?.copyWith(color: p.textSecondary, fontWeight: FontWeight.w500),
            ),
          ),
        ),
        validator: validator,
      ),
    );
  }
}
