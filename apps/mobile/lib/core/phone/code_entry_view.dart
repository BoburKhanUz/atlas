import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../l10n/l10n.dart';
import '../support/support_contacts.dart';
import '../widgets/auth_illustration.dart';
import '../widgets/code_boxes.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/resend_code_link.dart';
import 'phone_code_flow.dart';

/// The code step (the owner's mockup `design/m8-sms-code-error.jpg`): the
/// back chevron and the Lookly logo on one row, the mockup's chat bubble, the
/// number the code went to in bold, six boxes, "Kodni qayta yuborish" with its
/// countdown, [submitLabel], and "Raqamni o‘zgartirish" ([onChangeNumber]).
/// What happens once the code is accepted is the feature's: it listens to
/// the flow's [PhoneCodeStep.done].
class CodeEntryView extends ConsumerStatefulWidget {
  const CodeEntryView({super.key, required this.flow, required this.submitLabel, required this.onChangeNumber});

  final NotifierProvider<PhoneCodeFlow, PhoneCodeState> flow;
  final String submitLabel;
  final VoidCallback onChangeNumber;

  @override
  ConsumerState<CodeEntryView> createState() => _CodeEntryViewState();
}

class _CodeEntryViewState extends ConsumerState<CodeEntryView> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() => ref.read(widget.flow.notifier).verify(_code.text);

  void _changeNumber() {
    ref.read(widget.flow.notifier).changeNumber();
    widget.onChangeNumber();
  }

  Future<void> _resend() => ref.read(widget.flow.notifier).resend();

  @override
  Widget build(BuildContext context) {
    final flow = ref.read(widget.flow.notifier);
    ref.listen(widget.flow.select((s) => s.codeResets), (_, _) => _code.clear());
    final PhoneCodeState(
      :phone,
      :resendAt,
      :busy,
      :error,
      :note,
      :sendUncertain,
      :codeRejected,
      :blocked,
      :switchedOff,
    ) = ref.watch(
      widget.flow,
    );
    final shown = phone == null ? '' : formatUzPhone(phone);
    // A wrong code is told under the boxes; any other failure, or a note,
    // above them.
    final message = codeRejected ? null : error ?? note;
    final info = error == null || switchedOff;
    // No leaving while a request runs: its answer belongs to this screen.
    return PopScope(
      canPop: !busy,
      // A system back leaves the code step too: what was said about the code
      // does not follow the user to the phone step.
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) flow.changeNumber();
      },
      child: AuthFormScaffold(
        header: AuthLogoHeader(logoKey: const Key('code.logo'), onBack: busy ? null : _changeNumber),
        leading: const AuthIllustration(AuthIllustration.smsBubble, pictureKey: Key('code.illustration')),
        title: context.l10n.codeTitle,
        subtitleKey: const Key('code.sentTo'),
        subtitleSpan: TextSpan(
          // The words around the number, the number itself in bold.
          children: spansAround(
            sendUncertain ? context.l10n.codeRequested : context.l10n.codeSent,
            TextSpan(
              text: shown,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        notice: message == null
            ? null
            : AuthNotice(
                key: const Key('code.error'),
                message: message,
                tone: info ? AuthNoticeTone.info : AuthNoticeTone.error,
                footer: blocked
                    ? const Padding(
                        padding: EdgeInsets.only(top: AtlasSpacing.xxs),
                        child: SupportContactLinks(keyPrefix: 'code.support'),
                      )
                    : null,
              ),
        children: [
          CodeBoxes(
            fieldKey: const Key('code.field'),
            controller: _code,
            rejected: codeRejected,
            enabled: !busy && !switchedOff,
            onChanged: (_) => flow.codeEdited(),
            onSubmitted: (_) => _submit(),
          ),
          if (codeRejected && error != null) CodeRejectedMessage(error, textKey: const Key('code.rejected')),
          const SizedBox(height: AtlasSpacing.sm),
          ResendCodeLink(
            key: const Key('code.resend'),
            resendAt: resendAt,
            now: ref.read(phoneCodeClockProvider),
            onResend: busy || switchedOff ? null : _resend,
          ),
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            key: const Key('code.submit'),
            label: widget.submitLabel,
            large: true,
            expand: true,
            loading: busy,
            onPressed: switchedOff ? null : _submit,
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Center(
            child: AuthTextLink(
              key: const Key('code.changeNumber'),
              label: context.l10n.codeChangeNumber,
              onPressed: busy ? null : _changeNumber,
            ),
          ),
        ],
      ),
    );
  }
}
