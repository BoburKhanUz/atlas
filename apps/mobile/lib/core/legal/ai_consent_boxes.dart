import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'ai_consents.dart';
import 'consent_checkbox_field.dart';

/// The optional AI consents of a form (registration, the consent step): one
/// unticked box for each of [purposes] and the words that say they are
/// optional and what does not work without them. They never stop the form.
class AiConsentBoxes extends StatelessWidget {
  const AiConsentBoxes({
    super.key,
    required this.keyPrefix,
    required this.fields,
    this.purposes = ConsentPurpose.values,
    this.enabled = true,
  });

  final String keyPrefix;

  /// Each box's own key: the form reads and unticks them through it.
  final Map<ConsentPurpose, GlobalKey<FormFieldState<bool>>> fields;
  final List<ConsentPurpose> purposes;
  final bool enabled;

  /// The keys for [fields], held by the form's state.
  static Map<ConsentPurpose, GlobalKey<FormFieldState<bool>>> keys() => {
    for (final p in ConsentPurpose.values) p: GlobalKey<FormFieldState<bool>>(),
  };

  /// The purposes ticked now.
  static Set<ConsentPurpose> ticked(Map<ConsentPurpose, GlobalKey<FormFieldState<bool>>> fields) => {
    for (final MapEntry(:key, :value) in fields.entries)
      if (value.currentState?.value ?? false) key,
  };

  /// Unticks every box (the texts changed: they are agreed to again).
  static void untick(Map<ConsentPurpose, GlobalKey<FormFieldState<bool>>> fields) {
    for (final key in fields.values) {
      key.currentState?.didChange(false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final p in purposes)
        KeyedSubtree(
          key: Key('$keyPrefix.${p.name}'),
          child: ConsentCheckboxField.optional(key: fields[p], label: p.sentence, enabled: enabled),
        ),
      Padding(
        padding: const EdgeInsets.only(left: 48, top: AtlasSpacing.xxs),
        child: Text(
          context.l10n.aiConsentOptional,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: context.palette.textSecondary),
        ),
      ),
    ],
  );
}
