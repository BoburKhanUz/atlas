import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/conversation.dart';
import '../providers.dart';
import 'conversation_list_controller.dart';

/// "Suhbatlar": the recent conversations with the stylist, over the tabs; a
/// tap shows the conversation in the Stylist tab.
class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(conversationListProvider);
    final c = ref.read(conversationListProvider.notifier);
    // Opened by its address there is no tab under it.
    void leave() => context.canPop() ? context.pop() : context.go(AtlasRoutes.stylist);
    Widget filled(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, 0),
      sliver: SliverToBoxAdapter(
        child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 420), child: child),
      ),
    );
    return AtlasPage(
      title: context.l10n.stylistChats,
      header: LooklyTopBar(title: context.l10n.stylistChats, backKey: const Key('chats.back'), onBack: leave),
      onRefresh: c.refresh,
      slivers: [
        switch (s.status) {
          ConversationListStatus.loading => filled(const SizedBox(height: 420, child: LoadingView())),
          ConversationListStatus.failed => filled(
            s.failure is NoNetworkFailure
                ? OfflineStateView(onRetry: c.refresh)
                : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.refresh),
          ),
          _ when s.conversations.isEmpty => filled(
            EmptyStateView(
              key: const Key('stylist.empty'),
              glyph: LucideGlyph.messageCircle,
              title: context.l10n.stylistTalk,
              message: context.l10n.stylistExample,
              actionLabel: context.l10n.stylistStart,
              onAction: leave,
            ),
          ),
          _ => SliverPadding(
            padding: const EdgeInsets.fromLTRB(
              AtlasSpacing.screen,
              AtlasSpacing.md,
              AtlasSpacing.screen,
              AtlasSpacing.lg,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (s.failure case final failure?)
                  SliverToBoxAdapter(
                    child: RefreshFailedBanner(message: failure.userMessage, onRetry: c.refresh),
                  ),
                SliverList.separated(
                  itemCount: s.conversations.length,
                  separatorBuilder: (_, _) => const SizedBox(height: AtlasSpacing.xs),
                  itemBuilder: (context, i) => _ConversationRow(
                    conversation: s.conversations[i],
                    onTap: () {
                      ref.read(stylistChatProvider.notifier).open(s.conversations[i].id);
                      leave();
                    },
                  ),
                ),
              ],
            ),
          ),
        },
      ],
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({required this.conversation, required this.onTap});
  final ConversationSummary conversation;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return LooklyCard(
      key: Key('stylist.conversation.${conversation.id}'),
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 14),
      radius: AtlasRadii.card,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, box) => Row(
              // The time on the title's first line.
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    conversation.title ?? context.l10n.chatTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(fontSize: 15, fontWeight: FontWeight.w700, color: p.ink),
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                // A date with its year is long in large text: it wraps
                // rather than taking the title's half.
                ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: box.maxWidth / 2),
                  child: Text(
                    conversationTime(conversation.updatedAt, DateTime.now()),
                    textAlign: TextAlign.end,
                    style: text.bodySmall?.copyWith(fontSize: 13, color: p.textSecondary),
                  ),
                ),
              ],
            ),
          ),
          if (conversation.lastMessage != null) ...[
            const SizedBox(height: 2),
            Text(
              conversation.lastMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.bodyMedium?.copyWith(fontSize: 14, color: p.textSecondary),
            ),
          ],
        ],
      ),
    );
  }
}

/// When a conversation was last active, on the phone's clock: "14:20"
/// today, "Kecha" yesterday, else "28-noyabr" (the year when not this one).
String conversationTime(DateTime t, DateTime now) {
  final l = t.toLocal();
  final n = now.toLocal();
  // Calendar days, counted in UTC so a daylight-saving day of 23 or 25
  // hours is still one day.
  final days = DateTime.utc(n.year, n.month, n.day).difference(DateTime.utc(l.year, l.month, l.day)).inDays;
  if (days <= 0) return clockTime(l);
  if (days == 1) return AppStrings.current.stylistYesterday;
  return dayMonthOrYear(l, n);
}
