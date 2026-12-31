import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/contact_code/code_help_card.dart';
import '../../../core/contact_code/code_step_view.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'telegram_link_flow.dart';

String telegramStepTitle(BuildContext context, TelegramLinkStep step) => switch (step) {
  TelegramLinkStep.code => context.l10n.telegramCodeTitle,
  TelegramLinkStep.over => context.l10n.telegramEndedTitle,
  TelegramLinkStep.inUse => context.l10n.telegramLinkInUseTitle,
};

/// The bot's code, and under it the way back to the bot.
class TelegramCodeStep extends ConsumerWidget {
  const TelegramCodeStep({super.key, required this.onSubmit});

  final void Function(String code) onSubmit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(telegramLinkFlowProvider);
    final flow = ref.read(telegramLinkFlowProvider.notifier);
    final l = context.l10n;
    return CodeStepView(
      title: telegramStepTitle(context, TelegramLinkStep.code),
      subtitleSpan: TextSpan(text: '${l.telegramCodeLine} ${l.telegramLinkWarning}'),
      codeLabel: l.telegramCodeLabel,
      submitLabel: l.signInMethodLink,
      busy: s.busy,
      enabled: s.attempt != null,
      // Before it can be used up, the keyboard would hide the way to it.
      autofocus: false,
      error: s.error ?? (s.notOpened ? l.telegramNotOpened : null),
      codeRejected: s.codeRejected,
      onSubmit: onSubmit,
      onEdited: flow.codeEdited,
      onBack: flow.discard,
      focusOnReturn: true,
      quiet: Text(l.telegramCodeLife),
      help: CodeHelpCard(
        question: l.telegramNoCode,
        answer: l.telegramNoCodeLinkStep,
        label: l.telegramOpen,
        onOpen: s.busy ? null : flow.open,
      ),
    );
  }
}

/// The linking ended without a link: only a new one goes on.
class TelegramLinkEnded extends ConsumerWidget {
  const TelegramLinkEnded({super.key, required this.step});

  final TelegramLinkStep step;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(telegramLinkFlowProvider);
    final flow = ref.read(telegramLinkFlowProvider.notifier);
    final l = context.l10n;
    return AuthFormScaffold(
      message: true,
      header: AuthLogoHeader(logoKey: const Key('telegram.logo'), onBack: flow.discard),
      leading: const AuthIllustration(LucideGlyph.send, pictureKey: Key('telegram.illustration')),
      title: telegramStepTitle(context, step),
      subtitle: step == TelegramLinkStep.inUse ? l.errorTelegramInUse : l.telegramLinkEndedBody,
      notice: switch (s.error) {
        final error? => AuthNotice(key: const Key('telegram.error'), message: error),
        null => null,
      },
      children: [
        LooklyPillButton(
          key: const Key('telegram.again'),
          label: l.telegramStartAgain,
          expand: true,
          loading: s.starting,
          onPressed: () => unawaited(flow.start()),
        ),
      ],
    );
  }
}
