import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../format/uz_phone.dart';
import '../support/support_contacts.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import 'code_boxes.dart';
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
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _startTicking();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _code.dispose();
    super.dispose();
  }

  /// Redraws every second while the resend countdown runs.
  void _startTicking() {
    _tick?.cancel();
    if (ref.read(widget.flow.notifier).resendWait() == Duration.zero) return;
    _tick = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {});
      if (ref.read(widget.flow.notifier).resendWait() == Duration.zero) t.cancel();
    });
  }

  Future<void> _submit() => ref.read(widget.flow.notifier).verify(_code.text);

  void _changeNumber() {
    ref.read(widget.flow.notifier).changeNumber();
    widget.onChangeNumber();
  }

  Future<void> _resend() async {
    await ref.read(widget.flow.notifier).resend();
    if (mounted) _startTicking();
  }

  static String _clock(Duration d) {
    final s = d.inSeconds + (d.inMilliseconds % 1000 == 0 ? 0 : 1);
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final flow = ref.read(widget.flow.notifier);
    ref.listen(widget.flow.select((s) => s.codeResets), (_, _) => _code.clear());
    ref.listen(widget.flow.select((s) => s.resendAt), (_, _) => _startTicking());
    final PhoneCodeState(:phone, :busy, :error, :note, :sendUncertain, :codeRejected, :blocked, :switchedOff) = ref
        .watch(widget.flow);
    final wait = flow.resendWait();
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
        // The mockup's 3D bubble on its lavender circle with the sparkles
        // (cut from the mockup: tool/design/sms_bubble.py).
        leading: Image.asset(
          'assets/illustrations/sms_bubble.webp',
          key: const Key('code.illustration'),
          width: AuthFormScaffold.compact(context) ? 132 : 176,
          // Its place is kept while it decodes (the picture is 384×264).
          height: (AuthFormScaffold.compact(context) ? 132 : 176) * 264 / 384,
          excludeFromSemantics: true,
          filterQuality: FilterQuality.medium,
        ),
        title: 'SMS kodni kiriting',
        subtitleKey: const Key('code.sentTo'),
        subtitleSpan: TextSpan(
          children: [
            TextSpan(
              text: shown,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            TextSpan(text: sendUncertain ? ' raqamiga kod so‘raldi.' : ' raqamiga 6 xonali kod yubordik.'),
          ],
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
          if (codeRejected && error != null) ...[
            const SizedBox(height: AtlasSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(
                error,
                key: const Key('code.rejected'),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AtlasColors.error),
              ),
            ),
          ],
          const SizedBox(height: AtlasSpacing.sm),
          Center(
            child: AuthTextLink(
              key: const Key('code.resend'),
              label: wait > Duration.zero ? 'Kodni qayta yuborish (${_clock(wait)})' : 'Kodni qayta yuborish',
              onPressed: busy || switchedOff || wait > Duration.zero ? null : _resend,
            ),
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
              label: 'Raqamni o‘zgartirish',
              onPressed: busy ? null : _changeNumber,
            ),
          ),
        ],
      ),
    );
  }
}
