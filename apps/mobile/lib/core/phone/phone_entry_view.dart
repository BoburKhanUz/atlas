import 'dart:math' as math;

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../l10n/l10n.dart';
import '../widgets/auth_illustration.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';
import 'phone_code_flow.dart';

/// What [PhoneEntryView] hands a screen that lays the step out itself
/// ([PhoneEntryView.layout]): the number [field], the refusal or the screen's
/// own [notice], and [submit] ("Kod olish"; null while SMS is switched off),
/// with [busy] while a request runs.
class PhoneEntryParts {
  const PhoneEntryParts({required this.field, required this.notice, required this.submit, required this.busy});

  final Widget field;
  final Widget? notice;
  final VoidCallback? submit;
  final bool busy;
}

/// The phone number step (the owner's mockup `design/m8-phone-sign-in.jpg`):
/// the number after `+998 ⌄`, then "Kod olish". When the server sent a code
/// (or may have), [onCodeStep] opens the code step. By default the step uses
/// the code step's layout ([AuthFormScaffold]: the back chevron ([onBack])
/// and the Lookly logo, the SMS bubble, [title], [subtitle]; linking a phone
/// in the profile); [layout] lays it out
/// instead (the sign-in, to its mockup). [notice] shows while
/// the flow has no message of its own (why the user is signed out, R3).
class PhoneEntryView extends ConsumerStatefulWidget {
  const PhoneEntryView({
    super.key,
    required this.flow,
    required this.onCodeStep,
    this.title = '',
    this.subtitle = '',
    this.onBack,
    this.notice,
    this.layout,
  }) : assert(layout != null || title != '', 'the default layout needs a title');

  final NotifierProvider<PhoneCodeFlow, PhoneCodeState> flow;
  final String title;
  final String subtitle;
  final VoidCallback onCodeStep;
  final VoidCallback? onBack;
  final Widget? notice;
  final Widget Function(BuildContext context, PhoneEntryParts parts)? layout;

  @override
  ConsumerState<PhoneEntryView> createState() => _PhoneEntryViewState();
}

class _PhoneEntryViewState extends ConsumerState<PhoneEntryView> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _number;

  @override
  void initState() {
    super.initState();
    // Back from the code step ("Raqamni o‘zgartirish"): the number stays.
    final phone = ref.read(widget.flow).phone;
    _number = TextEditingController(text: phone == null ? '' : groupUzPhoneLocal(uzPhoneLocalDigits(phone) ?? ''));
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  static String? _validate(String? value) => uzPhoneE164(value ?? '') == null ? PhoneCodeFlow.incompletePhone : null;

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    final outcome = await ref.read(widget.flow.notifier).request(_number.text);
    if (!mounted) return;
    if (outcome != CodeRequestOutcome.refused) widget.onCodeStep();
  }

  @override
  Widget build(BuildContext context) {
    final PhoneCodeState(:busy, :error, :switchedOff) = ref.watch(widget.flow);
    final field = PhoneNumberField(
      controller: _number,
      enabled: !busy && !switchedOff,
      validator: _validate,
      onSubmitted: _submit,
    );
    // On this step a refusal replaces the screen's own notice (on the
    // sign-in, why the user is signed out); the "may still arrive" note
    // belongs to the code step, which opens with it.
    final notice = error == null
        ? widget.notice
        : AuthNotice(
            key: const Key('phone.error'),
            message: error,
            tone: switchedOff ? AuthNoticeTone.info : AuthNoticeTone.error,
          );
    final submit = switchedOff ? null : _submit;
    final layout = widget.layout;
    // No leaving while a request runs: its answer belongs to this screen.
    return PopScope(
      canPop: !busy,
      child: layout != null
          ? Form(
              key: _form,
              child: AutofillGroup(
                child: layout(context, PhoneEntryParts(field: field, notice: notice, submit: submit, busy: busy)),
              ),
            )
          : AuthFormScaffold(
              // The code step's look (`design/m8-sms-code-error.jpg`), so the
              // two steps read as one flow (the owner's choice, 2026-12-22).
              header: AuthLogoHeader(logoKey: const Key('phone.logo'), onBack: busy ? null : widget.onBack),
              leading: const AuthIllustration(AuthIllustration.smsBubble, pictureKey: Key('phone.illustration')),
              title: widget.title,
              subtitle: widget.subtitle,
              notice: notice,
              formKey: _form,
              fieldsOnCard: false,
              fields: [field],
              children: [
                const SizedBox(height: AtlasSpacing.md),
                LooklyPillButton(
                  key: const Key('phone.submit'),
                  label: context.l10n.phoneGetCode,
                  large: true,
                  expand: true,
                  loading: busy,
                  onPressed: submit,
                ),
              ],
            ),
    );
  }
}

/// The number field of the mockup (`design/m8-phone-sign-in.jpg`): white
/// with a soft violet outline, `+998 ⌄` at the front behind a line as tall
/// as the field, then the number in bold ink ("90 123 45 67" as the example).
/// `+998 ⌄` opens the list of country codes ([showCountryCodes]), which has
/// Uzbekistan alone. No visible label: it is read as "Telefon raqami". When
/// the whole number would not fit at the phone's text size (a narrow phone,
/// large text), the field's text shrinks just enough for it to fit.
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
  static const _numberSize = 20.0;
  static const _codeSize = 18.0;
  static const _chevron = 20.0;
  static const _vertical = 14.0;

  /// Room the field takes besides the two texts: the code's start margin, the
  /// gaps around the chevron and the line, the gap after it; then what the
  /// input adds (the decorator's 4 after a prefix, the end padding, the
  /// outline's 4 and the cursor's 3).
  static const _fixed =
      AtlasSpacing.md + AtlasSpacing.xxs + _chevron + AtlasSpacing.sm + 1 + _afterLine + 4 + AtlasSpacing.sm + 4 + 3;

  /// The mockup's gap between the line and the number (the field's own start
  /// padding mostly gives way to the prefix).
  static const _afterLine = AtlasSpacing.sm;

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
        final full = base?.copyWith(fontSize: _numberSize);
        final texts =
            width(scaler, '+998', full?.copyWith(fontSize: _codeSize, fontWeight: FontWeight.w800)) +
            width(scaler, '00 000 00 00', full);
        final room = box.maxWidth - _fixed;
        if (box.maxWidth.isFinite && texts > room && room > 0) fit = room / texts;
        final number = base?.copyWith(fontSize: _numberSize * fit);
        final code = number?.copyWith(fontSize: _codeSize * fit, fontWeight: FontWeight.w800);
        final line = TextPainter(
          text: TextSpan(text: example, style: number),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout();
        // The code and its line as tall as the field.
        final height = math.max(52.0, line.height + 2 * _vertical);
        line.dispose();
        // The mockup's soft violet outline, a little stronger while typing.
        final outline = OutlineInputBorder(
          borderRadius: AtlasRadii.field,
          borderSide: BorderSide(color: context.palette.lavenderLine),
        );
        final focused = OutlineInputBorder(
          borderRadius: AtlasRadii.field,
          borderSide: BorderSide(color: context.palette.lavenderLine, width: 2),
        );
        return Semantics(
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
            decoration: InputDecoration(
              contentPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: _vertical),
              hintText: example,
              hintStyle: number?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w500),
              enabledBorder: outline,
              disabledBorder: outline,
              focusedBorder: focused,
              prefixIcon: _CountryCode(height: height, style: code, enabled: enabled),
              prefixIconConstraints: BoxConstraints(minHeight: height),
            ),
            validator: validator,
          ),
        );
      },
    );
  }
}

/// `+998 ⌄` and the line after it, as tall as the field. A tap opens the
/// list of country codes.
class _CountryCode extends StatelessWidget {
  const _CountryCode({required this.height, required this.style, required this.enabled});

  final double height;
  final TextStyle? style;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final button = Semantics(
      button: true,
      enabled: enabled,
      label: context.l10n.phoneCountryCodeLabel,
      excludeSemantics: true,
      onTap: enabled ? () => showCountryCodes(context) : null,
      // Its own see-through Material, so the ripple shows above the field's fill.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('phone.countryCode'),
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(AtlasRadii.md)),
          onTap: enabled ? () => showCountryCodes(context) : null,
          child: SizedBox(
            height: height,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(width: AtlasSpacing.md),
                Center(child: Text('+998', style: style)),
                const SizedBox(width: AtlasSpacing.xxs),
                Center(
                  child: LucideIcon(
                    LucideGlyph.chevronDown,
                    size: PhoneNumberField._chevron,
                    color: enabled ? context.palette.accentVivid : context.palette.textSecondary,
                  ),
                ),
                const SizedBox(width: AtlasSpacing.sm),
                VerticalDivider(width: 1, thickness: 1, color: context.palette.lavenderLine),
              ],
            ),
          ),
        ),
      ),
    );
    // The gap after the line is the field's: a tap there types, not opens.
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        button,
        const SizedBox(width: PhoneNumberField._afterLine),
      ],
    );
  }
}

/// The country codes a number can have: Uzbekistan alone for now, chosen
/// (the server takes Uzbek numbers only, M8).
Future<void> showCountryCodes(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  barrierColor: context.palette.scrim,
  builder: (context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      key: const Key('phone.countrySheet'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.lg, 0, AtlasSpacing.lg, AtlasSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                context.l10n.phoneCountryCode,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
              ),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Semantics(
              selected: true,
              button: true,
              // The fill on the Material, so the ripple shows on it.
              child: Material(
                color: context.palette.accentSoft,
                borderRadius: AtlasRadii.field,
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  key: const Key('phone.country.uz'),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    Navigator.of(context).pop();
                  },
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 56),
                    padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            context.l10n.phoneUzbekistan,
                            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
                          ),
                        ),
                        Text(
                          '+998',
                          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                        ),
                        const SizedBox(width: AtlasSpacing.sm),
                        LucideIcon(LucideGlyph.check, size: 22, color: context.palette.accent),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            Text(context.l10n.phoneOnlyUz, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
          ],
        ),
      ),
    );
  },
);
