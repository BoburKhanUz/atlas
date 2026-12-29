import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/code_entry_view.dart';
import '../../../core/contact_code/code_step_view.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_block_button.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../data/telegram_attempt.dart';
import '../providers.dart';
import 'sign_in_page.dart';
import 'telegram_sign_in_screen.dart' show leaveWhenTelegramSwitchedOff;
import 'telegram_start.dart';

/// A sign-in through Telegram under way: one page that shows the step the
/// attempt is at ([TelegramStep]). Back leads out to the first sign-in screen
/// and ends the attempt, except from the SMS code, which leads to its
/// explanation. The attempt's time is watched here: when it passes, on the
/// screen or while the app was away, the page says to start again. A step that
/// takes the place of another is announced to a screen reader, as no page
/// opened. Signed in, the router leaves.
class TelegramStepsScreen extends ConsumerStatefulWidget {
  const TelegramStepsScreen({super.key});

  @override
  ConsumerState<TelegramStepsScreen> createState() => _TelegramStepsScreenState();
}

class _TelegramStepsScreenState extends ConsumerState<TelegramStepsScreen> {
  late final AppLifecycleListener _lifecycle;
  Timer? _deadline;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _watchDeadline);
    WidgetsBinding.instance.addPostFrameCallback((_) => _watchDeadline());
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _watchDeadline() {
    if (!mounted) return;
    final proofBusy = _isProof(ref.read(telegramSignInProvider).step) && ref.read(telegramProofFlowProvider).busy;
    final telegram = ref.read(telegramSignInProvider.notifier)..checkDeadline(proofBusy: proofBusy);
    _deadline?.cancel();
    // A code is checked or sent past the deadline: looked at again after it.
    if (telegram.timeLeft() case final left? when left > Duration.zero) _deadline = Timer(left, _watchDeadline);
  }

  static bool _isProof(TelegramStep? step) => step == TelegramStep.proof || step == TelegramStep.smsCode;

  /// Reads out the title of the [step] now shown.
  void _announce(TelegramStep? step) {
    final l = context.l10n;
    final title = switch (step) {
      TelegramStep.code => l.telegramCodeTitle,
      TelegramStep.proof => l.telegramProofTitle,
      TelegramStep.smsCode => l.codeTitle,
      TelegramStep.notLinked => l.telegramNotLinkedTitle,
      TelegramStep.over => l.telegramEndedTitle,
      null => null,
    };
    if (title == null) return;
    unawaited(SemanticsService.sendAnnouncement(View.of(context), title, Directionality.of(context)));
  }

  void _leave() {
    ref.read(telegramSignInProvider.notifier).discard();
    context.go(firstSignInRoute(ref.read(featureSwitchesProvider)));
  }

  @override
  Widget build(BuildContext context) {
    leaveWhenTelegramSwitchedOff(context, ref);
    ref.listen(telegramSignInProvider.select((s) => (s.attempt?.deadline, s.busy)), (_, _) => _watchDeadline());
    ref.listen(telegramSignInProvider.select((s) => s.step), (_, step) => _announce(step));
    final s = ref.watch(telegramSignInProvider);
    final proof = _isProof(s.step) ? ref.watch(telegramProofFlowProvider) : null;
    if (proof != null) ref.listen(telegramProofFlowProvider.select((p) => p.busy), (_, _) => _watchDeadline());
    // Back from the SMS code of an attempt that ended (a blocked account)
    // leads out: its explanation has nothing more to ask for.
    final toProof = s.step == TelegramStep.smsCode && s.attempt != null;
    void back() {
      if (!toProof) return _leave();
      ref.read(telegramProofFlowProvider.notifier).changeContact();
      ref.read(telegramSignInProvider.notifier).proofAt(TelegramStep.proof);
    }

    final busy = s.busy || s.starting || (proof?.busy ?? false);
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy) back();
      },
      child: switch (s.step) {
        TelegramStep.code => _CodeStep(onBack: back),
        TelegramStep.proof => _ProofStep(onBack: back),
        TelegramStep.smsCode => CodeEntryView(
          flow: telegramProofFlowProvider,
          submitLabel: context.l10n.authSignIn,
          onChangeContact: back,
          changeable: false,
          // A blocked account ended it: only the notice is left to read.
          enabled: s.attempt != null,
        ),
        TelegramStep.notLinked => _NotLinked(onBack: back),
        TelegramStep.over || null => _Over(onBack: busy ? null : back),
      },
    );
  }
}

/// Three short steps, the bot again, and the code it sent.
class _CodeStep extends ConsumerWidget {
  const _CodeStep({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(telegramSignInProvider);
    final telegram = ref.read(telegramSignInProvider.notifier);
    final going = s.attempt != null;
    final l = context.l10n;
    return CodeStepView(
      picture: const AuthIllustration.glyph(LucideGlyph.send, pictureKey: Key('code.illustration')),
      title: l.telegramCodeTitle,
      codeLabel: l.telegramCodeLabel,
      submitLabel: l.authSignIn,
      busy: s.busy,
      enabled: going,
      // Before it can be used up, the keyboard would hide the way to it.
      autofocus: false,
      error: s.error ?? (s.notOpened ? l.telegramNotOpened : null),
      codeRejected: s.codeRejected,
      blocked: s.blocked,
      onSubmit: telegram.verify,
      onEdited: telegram.codeEdited,
      onBack: onBack,
      before: [
        _Steps([l.telegramStepOpen, l.telegramStepShare, l.telegramStepCode]),
        const SizedBox(height: AtlasSpacing.md),
        LooklyBlockButton(
          key: const Key('telegram.open'),
          label: l.telegramOpen,
          glyph: LucideGlyph.send,
          outlined: true,
          onPressed: going && !s.busy ? telegram.open : null,
        ),
        const SizedBox(height: AtlasSpacing.lg),
      ],
    );
  }
}

class _Steps extends StatelessWidget {
  const _Steps(this.steps);

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The circle grows with the number in it.
    final circle = MediaQuery.textScalerOf(context).scale(26);
    return Column(
      children: [
        for (final (i, step) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : AtlasSpacing.sm),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: circle,
                    height: circle,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: context.palette.accentSoft, shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: text.labelLarge?.copyWith(
                        color: context.palette.accentStrong,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(step, style: text.bodyLarge?.copyWith(color: context.palette.authFieldText)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

/// Why one SMS is needed, and "SMS kod olish".
class _ProofStep extends ConsumerWidget {
  const _ProofStep({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(telegramProofFlowProvider);
    final l = context.l10n;
    return AuthFormScaffold(
      header: AuthLogoHeader(logoKey: const Key('telegram.logo'), onBack: s.busy ? null : onBack),
      leading: const AuthIllustration(AuthIllustration.smsBubble, pictureKey: Key('telegram.illustration')),
      title: l.telegramProofTitle,
      subtitle: l.telegramProofBody,
      notice: switch (s.error) {
        final error? => AuthNotice(key: const Key('telegram.error'), message: error),
        null => null,
      },
      children: [
        LooklyPillButton(
          key: const Key('telegram.smsCode'),
          label: l.telegramProofGet,
          large: true,
          expand: true,
          loading: s.busy,
          onPressed: () => ref.read(telegramProofFlowProvider.notifier).ask(),
        ),
      ],
    );
  }
}

/// The number has an account and SMS is off: the e-mail, while it is on.
class _NotLinked extends ConsumerWidget {
  const _NotLinked({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final emailOn = ref.watch(featureSwitchesProvider.select((f) => f.emailSignIn));
    final l = context.l10n;
    return AuthFormScaffold(
      header: AuthLogoHeader(logoKey: const Key('telegram.logo'), onBack: onBack),
      leading: emailOn
          ? const AuthIllustration(AuthIllustration.envelope, pictureKey: Key('telegram.illustration'))
          : const AuthIllustration.glyph(LucideGlyph.lock, pictureKey: Key('telegram.illustration')),
      title: l.telegramNotLinkedTitle,
      subtitle: emailOn ? l.telegramNotLinkedEmail : l.telegramNotLinkedWait,
      children: [
        LooklyPillButton(
          key: Key(emailOn ? 'telegram.toEmail' : 'telegram.leave'),
          label: emailOn ? l.phoneWithEmail : l.commonBack,
          large: true,
          expand: true,
          onPressed: emailOn ? () => context.go(AtlasRoutes.emailSignIn) : onBack,
        ),
      ],
    );
  }
}

/// The attempt ended: only a new one goes on.
class _Over extends StatelessWidget {
  const _Over({required this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return AuthFormScaffold(
      header: AuthLogoHeader(logoKey: const Key('telegram.logo'), onBack: onBack),
      leading: const AuthIllustration.glyph(LucideGlyph.send, pictureKey: Key('telegram.illustration')),
      title: l.telegramEndedTitle,
      subtitle: l.telegramEndedBody,
      children: const [TelegramStart.again()],
    );
  }
}
