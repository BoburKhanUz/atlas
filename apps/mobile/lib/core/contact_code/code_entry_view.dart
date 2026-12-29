import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/l10n.dart';
import '../widgets/auth_illustration.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/resend_code_link.dart';
import 'code_step_view.dart';
import 'contact_channel.dart';
import 'contact_code_flow.dart';

/// The code step of a [ContactCodeFlow], in the shared look ([CodeStepView]):
/// the mockup's chat bubble (an envelope for an e-mailed code), the number or
/// the address the code went to in bold, "Kodni qayta yuborish" with its
/// countdown, [submitLabel], and "Raqamni o‘zgartirish" or "Emailni
/// o‘zgartirish", which leads back as the chevron does ([onChangeContact]);
/// not with [changeable] false (a number the user did not type here). With
/// [enabled] false nothing can be typed, sent or asked for again. What happens
/// once the code is accepted is the feature's: it listens to the
/// flow's [ContactCodeStep.done].
class CodeEntryView extends ConsumerWidget {
  const CodeEntryView({
    super.key,
    required this.flow,
    required this.submitLabel,
    required this.onChangeContact,
    this.changeable = true,
    this.enabled = true,
  });

  final NotifierProvider<ContactCodeFlow, ContactCodeState> flow;
  final String submitLabel;
  final VoidCallback onChangeContact;
  final bool changeable;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(flow.notifier);
    final s = ref.watch(flow);
    final channel = notifier.channel;
    final l = context.l10n;
    final (picture, title, sent, requested, codeLabel, changeLabel) = switch (channel) {
      ContactChannel.phone => (
        AuthIllustration.smsBubble,
        l.codeTitle,
        l.codeSent,
        l.codeRequested,
        l.codeSmsLabel,
        l.codeChangeNumber,
      ),
      ContactChannel.email => (
        AuthIllustration.envelope,
        l.emailCodeTitle,
        l.emailCodeSent,
        l.emailCodeRequested,
        l.codeEmailLabel,
        l.codeChangeEmail,
      ),
    };
    void change() {
      ref.read(flow.notifier).changeContact();
      onChangeContact();
    }

    final contact = s.contact ?? '';
    return CodeStepView(
      picture: AuthIllustration(picture, pictureKey: const Key('code.illustration')),
      title: title,
      subtitleSpan: contact.isEmpty
          ? TextSpan(text: l.codeRequestedShared)
          : TextSpan(
              // The words around the number or the address, itself in bold; a
              // screen reader is given an address without its break points.
              children: spansAround(
                s.sendUncertain ? requested : sent,
                TextSpan(
                  text: channel.shown(contact),
                  semanticsLabel: channel == ContactChannel.email ? contact : null,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
      codeLabel: codeLabel,
      submitLabel: submitLabel,
      busy: s.busy,
      enabled: enabled && !s.switchedOff,
      // Codes that were switched off are no failure of the user's.
      error: s.switchedOff ? null : s.error,
      note: s.switchedOff ? s.error : s.note,
      codeRejected: s.codeRejected,
      blocked: s.blocked,
      codeResets: s.codeResets,
      onSubmit: (code) => ref.read(flow.notifier).verify(code),
      onEdited: () => ref.read(flow.notifier).codeEdited(),
      onBack: change,
      // What was said about the code does not follow the user to the first
      // step.
      onPopped: notifier.changeContact,
      after: ResendCodeLink(
        key: const Key('code.resend'),
        resendAt: s.resendAt,
        now: ref.read(contactCodeClockProvider),
        onResend: !enabled || s.busy || s.switchedOff ? null : () => ref.read(flow.notifier).resend(),
      ),
      footer: changeable
          ? AuthTextLink(key: const Key('code.changeContact'), label: changeLabel, onPressed: s.busy ? null : change)
          : null,
    );
  }
}
