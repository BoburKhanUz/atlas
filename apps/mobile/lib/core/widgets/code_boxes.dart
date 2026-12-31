import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';

/// The six boxes of a code sent by SMS or e-mail (the owner's canvas,
/// `design/nl-code-windows.png`). One real
/// text field lies over the boxes, invisible, so typing, pasting and the
/// keyboard's one-time-code suggestion all work as in any field; the boxes
/// only draw its digits, the next one outlined in violet. [rejected] draws
/// them red (the server said the code is wrong), and the next digit typed
/// starts a new code.
class CodeBoxes extends StatelessWidget {
  const CodeBoxes({
    super.key,
    required this.controller,
    this.rejected = false,
    this.enabled = true,
    this.autofocus = true,
    this.checking = false,
    this.focusNode,
    this.onChanged,
    this.onSubmitted,
    this.fieldKey,
    this.label,
  });

  static const length = 6;

  /// What a screen reader calls the field ("SMS kod", "Email kod"); the
  /// SMS one when null.
  final String? label;

  final TextEditingController controller;
  final bool rejected;
  final bool enabled;

  /// The keyboard opens with the screen; not where there is something to do
  /// first (the Telegram bot's code).
  final bool autofocus;

  /// The code is being checked: typing changes nothing, and the keyboard
  /// stays up for the next try.
  final bool checking;
  final FocusNode? focusNode;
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
                      current: enabled && !checking && i == value.text.length,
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
            focusNode: focusNode,
            enabled: enabled,
            autofocus: autofocus,
            keyboardType: TextInputType.number,
            textInputAction: TextInputAction.done,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              TextInputFormatter.withFunction(
                (before, after) => checking
                    ? before
                    : rejected && after.text.length == before.text.length + 1 && after.text.startsWith(before.text)
                    ? TextEditingValue(
                        text: after.text.substring(before.text.length),
                        selection: const TextSelection.collapsed(offset: 1),
                      )
                    : after,
              ),
              LengthLimitingTextInputFormatter(length),
            ],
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
              labelText: label ?? context.l10n.codeSmsLabel,
              floatingLabelBehavior: FloatingLabelBehavior.never,
              labelStyle: const TextStyle(color: Colors.transparent, fontSize: 1),
              errorText: rejected ? context.l10n.codeWrong : null,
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
    final p = context.palette;
    final border = rejected
        ? p.error
        : current
        ? p.accent
        : digit != null
        ? p.fieldLine
        : p.outline;
    return AnimatedContainer(
      duration: AtlasMotion.of(context, AtlasMotion.fast),
      height: 58,
      decoration: BoxDecoration(
        color: rejected ? p.errorSoft : p.surface,
        borderRadius: AtlasRadii.control,
        border: Border.all(color: border, width: 2),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(AtlasSpacing.xxs),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          digit ?? '',
          style: Theme.of(context).textTheme.headlineMedium
              ?.copyWith(fontSize: 25, color: rejected ? p.error : p.textPrimary),
        ),
      ),
    );
  }
}

/// Why the typed code is not taken ("Kod noto‘g‘ri. Qayta yozing."), in red
/// with an alert sign, announced to a screen reader.
class CodeRejectedMessage extends StatelessWidget {
  const CodeRejectedMessage(this.message, {super.key, this.textKey});

  final String message;

  /// The key of the text itself.
  final Key? textKey;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Row(
      children: [
        LucideIcon(LucideGlyph.circleAlert, size: 18, color: context.palette.error),
        const SizedBox(width: AtlasSpacing.xs),
        Expanded(
          child: Text(
            message,
            key: textKey,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: context.palette.error, fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}
