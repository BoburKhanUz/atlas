import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../l10n/l10n.dart';
import '../widgets/auth_illustration.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import 'contact_channel.dart';
import 'contact_code_flow.dart';
import 'email_address_field.dart';
import 'phone_number_field.dart';

/// What [ContactEntryView] hands a screen that lays the step out itself
/// ([ContactEntryView.layout]): the number or address [field], the refusal or
/// the screen's own [notice], and [submit] ("Kod olish"; null while the codes
/// are switched off), with [busy] while a request runs.
class ContactEntryParts {
  const ContactEntryParts({required this.field, required this.notice, required this.submit, required this.busy});

  final Widget field;
  final Widget? notice;
  final VoidCallback? submit;
  final bool busy;
}

/// The first step: the phone number after `+998 ⌄` (the owner's mockup
/// `design/m8-phone-sign-in.jpg`) or the e-mail address, as the flow's
/// channel says, then "Kod olish". When the server sent a code (or may
/// have), [onCodeStep] opens the code step. By default the step uses the code
/// step's layout ([AuthFormScaffold]: the back chevron ([onBack]) and the
/// Lookly logo, the channel's picture, [title], [subtitle]; the profile's
/// "Kirish usullari"); [layout] lays it out instead (the sign-in, to its
/// mockup). [notice] shows while the flow has no message of its own (why the
/// user is signed out, R3), and with [noticeWhen] only while that says yes to
/// the number or address typed, as it would be sent (null while it cannot be);
/// [initial] is typed already (an address to confirm). While [held] nothing
/// is sent, the keyboard's Done included: another way in is being started.
class ContactEntryView extends ConsumerStatefulWidget {
  const ContactEntryView({
    super.key,
    required this.flow,
    required this.onCodeStep,
    this.title = '',
    this.subtitle = '',
    this.onBack,
    this.notice,
    this.noticeWhen,
    this.initial,
    this.held = false,
    this.layout,
  }) : assert(layout != null || title != '', 'the default layout needs a title');

  final NotifierProvider<ContactCodeFlow, ContactCodeState> flow;
  final String title;
  final String subtitle;
  final VoidCallback onCodeStep;
  final VoidCallback? onBack;
  final Widget? notice;
  final bool Function(String? contact)? noticeWhen;
  final String? initial;
  final bool held;
  final Widget Function(BuildContext context, ContactEntryParts parts)? layout;

  @override
  ConsumerState<ContactEntryView> createState() => _ContactEntryViewState();
}

class _ContactEntryViewState extends ConsumerState<ContactEntryView> {
  final _form = GlobalKey<FormState>();
  late final ContactChannel _channel = ref.read(widget.flow.notifier).channel;
  late final TextEditingController _typed;
  late bool _noticeFits;

  @override
  void initState() {
    super.initState();
    // Back from the code step ("Raqamni o‘zgartirish"): what was typed stays.
    final contact = ref.read(widget.flow).contact ?? widget.initial ?? '';
    _typed = TextEditingController(
      text: switch (_channel) {
        ContactChannel.phone => groupUzPhoneLocal(uzPhoneLocalDigits(contact) ?? ''),
        ContactChannel.email => contact,
      },
    );
    _noticeFits = _fits();
    _typed.addListener(_onTyped);
  }

  bool _fits() => widget.noticeWhen?.call(_channel.normalized(_typed.text)) ?? true;

  void _onTyped() {
    if (_fits() != _noticeFits) setState(() => _noticeFits = !_noticeFits);
  }

  @override
  void didUpdateWidget(ContactEntryView old) {
    super.didUpdateWidget(old);
    _noticeFits = _fits();
  }

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String? _validate(String? value) => _channel.problemWith(value ?? '');

  Future<void> _submit() async {
    if (widget.held || !(_form.currentState?.validate() ?? false)) return;
    final outcome = await ref.read(widget.flow.notifier).request(_typed.text);
    if (!mounted) return;
    if (outcome != CodeRequestOutcome.refused) widget.onCodeStep();
  }

  @override
  Widget build(BuildContext context) {
    final ContactCodeState(:busy, :error, :switchedOff) = ref.watch(widget.flow);
    final enabled = !busy && !switchedOff;
    final field = switch (_channel) {
      ContactChannel.phone => PhoneNumberField(
        controller: _typed,
        enabled: enabled,
        validator: _validate,
        onSubmitted: _submit,
      ),
      ContactChannel.email => EmailAddressField(
        controller: _typed,
        enabled: enabled,
        validator: _validate,
        onSubmitted: _submit,
      ),
    };
    final picture = switch (_channel) {
      ContactChannel.phone => AuthIllustration.smsBubble,
      ContactChannel.email => AuthIllustration.envelope,
    };
    final keys = _channel.name;
    // On this step a refusal replaces the screen's own notice (on the
    // sign-in, why the user is signed out); the "may still arrive" note
    // belongs to the code step, which opens with it.
    final notice = error == null
        ? (_noticeFits ? widget.notice : null)
        : AuthNotice(
            key: Key('$keys.error'),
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
                child: layout(context, ContactEntryParts(field: field, notice: notice, submit: submit, busy: busy)),
              ),
            )
          : AuthFormScaffold(
              // The code step's look (`design/m8-sms-code-error.jpg`), so the
              // two steps read as one flow (the owner's choice, 2026-12-22).
              header: AuthLogoHeader(logoKey: Key('$keys.logo'), onBack: busy ? null : widget.onBack),
              leading: AuthIllustration(picture, pictureKey: Key('$keys.illustration')),
              title: widget.title,
              subtitle: widget.subtitle,
              notice: notice,
              formKey: _form,
              fields: [field],
              children: [
                const SizedBox(height: AtlasSpacing.md),
                LooklyPillButton(
                  key: Key('$keys.submit'),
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
