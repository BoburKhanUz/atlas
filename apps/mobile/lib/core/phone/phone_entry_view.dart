import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';
import 'phone_code_flow.dart';

/// The phone number step (the owner's mockup `design/m8-phone-sign-in.jpg`):
/// the number after a fixed `+998`, then "Kod olish". When the server sent
/// a code (or may have), [onCodeStep] opens the code step. [children] go
/// under the button (the sign-in's e-mail option and legal line). [leading]
/// replaces the phone tile above the title; [notice] shows while the flow has
/// no message of its own (why the user is signed out, R3).
class PhoneEntryView extends ConsumerStatefulWidget {
  const PhoneEntryView({
    super.key,
    required this.flow,
    required this.title,
    required this.subtitle,
    required this.onCodeStep,
    this.onBack,
    this.leading,
    this.notice,
    this.children = const [],
  });

  final NotifierProvider<PhoneCodeFlow, PhoneCodeState> flow;
  final String title;
  final String subtitle;
  final VoidCallback onCodeStep;
  final VoidCallback? onBack;
  final Widget? leading;
  final Widget? notice;
  final List<Widget> children;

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
    // No leaving while a request runs: its answer belongs to this screen.
    return PopScope(
      canPop: !busy,
      child: AuthFormScaffold(
        onBack: busy ? null : widget.onBack,
        leading: widget.leading ?? const AuthIconTile(LucideGlyph.smartphone),
        title: widget.title,
        subtitle: widget.subtitle,
        // On this step a refusal replaces the screen's own notice (on the
        // sign-in, why the user is signed out); the "may still arrive" note
        // belongs to the code step, which opens with it.
        notice: error == null
            ? widget.notice
            : AuthNotice(
                key: const Key('phone.error'),
                message: error,
                tone: switchedOff ? AuthNoticeTone.info : AuthNoticeTone.error,
              ),
        formKey: _form,
        fields: [
          TextFormField(
            key: const Key('phone.number'),
            controller: _number,
            enabled: !busy && !switchedOff,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumberNational],
            inputFormatters: const [UzPhoneInputFormatter()],
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _submit(),
            style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            // No icon in the field (the mockup has none; the tile above shows
            // the phone) and a narrower inner margin: `+998 90 123 45 67` then
            // fits whole on a 320 pt phone at the 1.6 text cap.
            decoration: const InputDecoration(
              labelText: 'Telefon raqami',
              fillColor: AtlasColors.background,
              contentPadding: EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.md),
              prefixText: '+998 ',
              hintText: '90 123 45 67',
            ),
            validator: _validate,
          ),
        ],
        children: [
          const SizedBox(height: AtlasSpacing.md),
          LooklyPillButton(
            key: const Key('phone.submit'),
            label: 'Kod olish',
            expand: true,
            loading: busy,
            onPressed: switchedOff ? null : _submit,
          ),
          ...widget.children,
        ],
      ),
    );
  }
}
