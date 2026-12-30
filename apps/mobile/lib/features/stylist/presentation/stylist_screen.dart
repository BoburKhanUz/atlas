import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/lookly_header.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../providers.dart';
import 'chat_controller.dart';
import 'chat_view.dart';
import 'conversation_list_controller.dart';

/// The Stylist tab (owner's canvas, 2026-12-30): the conversation itself, the
/// latest one until the user picks another ("Suhbatlar") or starts a new one
/// ("Yangi suhbat"). While the owner has the stylist switched off (P1.4), a
/// new conversation cannot be started; the conversations can still be read.
class StylistScreen extends ConsumerWidget {
  const StylistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chat = ref.watch(stylistChatProvider);
    final on = ref.watch(featureSwitchesProvider.select((f) => f.stylist));
    // A message on its way belongs to the chat on screen: leaving it now
    // would lose sight of how it went.
    final sending = chat != null && ref.watch(chatControllerProvider(chat).select((s) => s.send == SendStatus.sending));
    void openList() => unawaited(context.push(AtlasRoutes.stylistChats));
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            LooklyHeader(
              title: context.l10n.stylistTitle,
              actions: [
                RoundIconButton(
                  key: const Key('stylist.chats'),
                  glyph: LucideGlyph.history,
                  label: context.l10n.stylistChats,
                  onPressed: sending ? null : openList,
                ),
                RoundIconButton(
                  key: const Key('stylist.new'),
                  glyph: LucideGlyph.squarePen,
                  label: context.l10n.chatNewTitle,
                  // Also when the list could not be read.
                  onPressed: on && !sending ? ref.read(stylistChatProvider.notifier).startNew : null,
                ),
              ],
            ),
            Expanded(
              child: chat == null
                  ? const _Opening()
                  : ChatView(
                      // Each conversation has a box, and a draft, of its own.
                      key: ValueKey(chat),
                      chatKey: chat,
                      onOpenList: openList,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Which conversation to show is not known yet: the list is being read, or
/// could not be.
class _Opening extends ConsumerWidget {
  const _Opening();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(conversationListProvider);
    final retry = ref.read(conversationListProvider.notifier).refresh;
    if (s.status != ConversationListStatus.failed) return LoadingView(semanticLabel: context.l10n.chatLoading);
    return s.failure is NoNetworkFailure
        ? OfflineStateView(onRetry: retry)
        : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: retry);
  }
}
