import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// The six boxes of an SMS code (the owner's mockup
/// `design/m8-sms-code-error.jpg`). One real text field lies over the boxes,
/// invisible, so typing, pasting and the keyboard's one-time-code
/// suggestion all work as in any field; the boxes only draw its digits.
/// [rejected] draws them red (the server said the code is wrong).
class CodeBoxes extends StatelessWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    this.rejected = false,
    this.enabled = true,
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
  });

  static const length = 6;

  final TextEditingController controller;
  final bool rejected;
  final bool enabled;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;

  /// The key of the text field itself (tests type into it).
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) => ExcludeSemantics(
            child: Row(
              children: [
                for (var i = 0; i < length; i++) ...[
                  if (i > 0) const SizedBox(width: AtlasSpacing.xs),
                  Expanded(
                    child: _Box(
                      digit: i < value.text.length ? value.text[i] : null,
                      current: enabled && i == value.text.length,
                      rejected: rejected,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Positioned.fill(
          child: TextField(
            key: fieldKey,
            controller: controller,
            enabled: enabled,
            autofocus: true,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(length)],
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            showCursor: false,
            // The digits are drawn by the boxes under the field.
            style: const TextStyle(color: Colors.transparent, fontSize: 1),
            decoration: InputDecoration(
              border: InputBorder.none,
              enabledBorder: InputBorder.none,
              focusedBorder: InputBorder.none,
              disabledBorder: InputBorder.none,
              // The boxes turn red themselves; the theme's red outline
              // would otherwise frame all six.
              errorBorder: InputBorder.none,
              focusedErrorBorder: InputBorder.none,
              filled: false,
              counterText: '',
              contentPadding: EdgeInsets.zero,
              labelText: 'SMS kod',
              floatingLabelBehavior: FloatingLabelBehavior.never,
              labelStyle: const TextStyle(color: Colors.transparent, fontSize: 1),
              errorText: rejected ? 'Kod noto‘g‘ri' : null,
              errorStyle: const TextStyle(color: Colors.transparent, fontSize: 0, height: 0),
            ),
          ),
        ),
      ],
    );
  }
}

class _Box extends StatelessWidget {
  const _Box({required this.digit, required this.current, required this.rejected});

  final String? digit;
  final bool current;
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    final border = rejected
        ? AtlasColors.error
        : current
        ? AtlasColors.accentBright
        : AtlasColors.hairline;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: AspectRatio(
        aspectRatio: 0.9,
        child: AnimatedContainer(
          duration: AtlasMotion.of(context, AtlasMotion.fast),
          decoration: BoxDecoration(
            color: rejected ? AtlasColors.errorSoft : AtlasColors.surface,
            borderRadius: BorderRadius.circular(AtlasRadii.lg),
            border: Border.all(color: border, width: rejected || current ? 2 : 1.5),
          ),
          alignment: Alignment.center,
          padding: const EdgeInsets.all(AtlasSpacing.xxs),
          child: FittedBox(
            child: Text(
              digit ?? '',
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.ink),
            ),
          ),
        ),
      ),
    );
  }
}
