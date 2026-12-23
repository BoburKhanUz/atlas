import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_header_card.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../domain/conversation.dart';
import '../providers.dart';
import 'conversation_list_controller.dart';

/// The Stylist tab (the owner's mockup `design/m5-stylist.png`): what the
/// stylist does, the recent conversations and "Yangi suhbat". While the
/// owner has the stylist switched off (P1.4), the notice says so and a new
/// conversation cannot be started; the conversations can still be read.
class StylistScreen extends ConsumerWidget {
  const StylistScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(conversationListProvider);
    final c = ref.read(conversationListProvider.notifier);
    final on = ref.watch(featureSwitchesProvider.select((f) => f.stylist));
    void start() => context.push(AtlasRoutes.stylistNew);
    final empty =
        s.conversations.isEmpty &&
        s.status != ConversationListStatus.loading &&
        s.status != ConversationListStatus.failed;
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
      sliver: SliverToBoxAdapter(child: child),
    );
    return AtlasPage(
      title: context.l10n.stylistTitle,
      backdrop: context.palette.homeBackdrop,
      header: LooklyHeaderCard(title: context.l10n.stylistTitle),
      onRefresh: c.refresh,
      // On a narrow phone or with large text, the plus alone (still read as
      // "Yangi suhbat"), so it never covers a conversation.
      // Everywhere but the empty state (whose card has its own button).
      floatingActionButton: !empty
          ? _NewChatButton(
              iconOnly: MediaQuery.sizeOf(context).width < 360 || MediaQuery.textScalerOf(context).scale(10) > 13,
              onPressed: on ? start : null,
            )
          : null,
      slivers: [
        if (!on)
          boxed(
            Padding(
              padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
              child: LooklyNotice(
                key: const Key('stylist.disabled'),
                message: UserMessages.featureDisabled,
                liveRegion: true,
              ),
            ),
          ),
        switch (s.status) {
          ConversationListStatus.loading => boxed(const SizedBox(height: 420, child: LoadingView())),
          // The page scrolls the state as a whole, centred in at least 420.
          ConversationListStatus.failed => boxed(
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 420),
              child: s.failure is NoNetworkFailure
                  ? OfflineStateView(onRetry: c.refresh)
                  : ErrorStateView(
                      message: s.failure?.userMessage ?? context.l10n.commonLoadFailed,
                      onRetry: c.refresh,
                    ),
            ),
          ),
          _ when empty => boxed(_Empty(onStart: on ? start : null)),
          _ => SliverPadding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
            sliver: SliverMainAxisGroup(
              slivers: [
                if (s.failure case final failure?)
                  SliverToBoxAdapter(
                    child: RefreshFailedBanner(message: failure.userMessage, onRetry: c.refresh),
                  ),
                SliverList.separated(
                  itemCount: s.conversations.length + 1,
                  separatorBuilder: (_, i) => SizedBox(height: i == 0 ? AtlasSpacing.md : AtlasCards.gap),
                  itemBuilder: (context, i) =>
                      i == 0 ? const _Intro() : _ConversationRow(conversation: s.conversations[i - 1]),
                ),
              ],
            ),
          ),
        },
        // Room for "Yangi suhbat" under the last conversation.
        const SliverToBoxAdapter(child: SizedBox(height: 96)),
      ],
    );
  }
}

class _NewChatButton extends StatelessWidget {
  const _NewChatButton({required this.iconOnly, required this.onPressed});
  final bool iconOnly;

  /// Null: disabled (the stylist is switched off).
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => LooklyPillButton(
    tapKey: const Key('stylist.new'),
    label: context.l10n.chatNewTitle,
    glyph: LucideGlyph.plus,
    iconOnly: iconOnly,
    onPressed: onPressed,
  );
}

/// What the stylist does: the violet card with the sparkle avatar.
class _Intro extends StatelessWidget {
  const _Intro();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final titleStyle = text.headlineSmall?.copyWith(
      color: context.palette.onAccent,
      fontWeight: FontWeight.w800,
      fontSize: 24,
      height: 1.15,
    );
    // Large text: a smaller avatar and only the first sentence, so the
    // conversations still show below the card on a small phone. A screen
    // reader always hears the whole description.
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    final description = context.l10n.stylistDescription;
    final avatarSize = large ? 48.0 : 72.0;
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(header: true, child: Text(context.l10n.stylistPersonal, style: titleStyle)),
        const SizedBox(height: AtlasSpacing.xxs),
        Text(
          large ? context.l10n.stylistDescriptionShort : description,
          semanticsLabel: large ? description : null,
          style: text.bodyMedium?.copyWith(color: context.palette.onInkMuted),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AtlasSpacing.md),
      decoration: BoxDecoration(
        gradient: context.palette.violetCard,
        borderRadius: BorderRadius.circular(AtlasCards.radius),
        boxShadow: context.shadows.glow,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          // Beside the avatar while "stilistingiz" fits there; otherwise (a
          // narrow phone, large text) the avatar above the words.
          final painter = TextPainter(
            text: TextSpan(text: context.l10n.stylistLongestWord, style: titleStyle),
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          )..layout();
          final word = painter.width;
          painter.dispose();
          final avatar = StylistAvatar(size: avatarSize);
          if (box.maxWidth - avatarSize - AtlasSpacing.md < word + 1) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                avatar,
                const SizedBox(height: AtlasSpacing.sm),
                words,
              ],
            );
          }
          return Row(
            children: [
              avatar,
              const SizedBox(width: AtlasSpacing.md),
              Expanded(child: words),
            ],
          );
        },
      ),
    );
  }
}

/// No conversation yet: the sparkle, a hint and "Suhbat boshlash".
class _Empty extends StatelessWidget {
  const _Empty({required this.onStart});

  /// Null: disabled (the stylist is switched off).
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('stylist.empty'),
      opaque: true,
      padding: const EdgeInsets.all(AtlasSpacing.lg),
      child: Column(
        children: [
          // Smaller with large text, so the card and its button stay above
          // the tab bar on a small phone.
          StylistAvatar(size: MediaQuery.textScalerOf(context).scale(10) > 13 ? 72 : 96),
          const SizedBox(height: AtlasSpacing.md),
          FittedTitle(
            context.l10n.stylistTalk,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 26),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            context.l10n.stylistExample,
            textAlign: TextAlign.center,
            style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
          ),
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            tapKey: const Key('stylist.start'),
            label: context.l10n.stylistStart,
            glyph: LucideGlyph.plus,
            expand: true,
            singleLine: true,
            onPressed: onStart,
          ),
        ],
      ),
    );
  }
}

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({required this.conversation});
  final ConversationSummary conversation;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: Key('stylist.conversation.${conversation.id}'),
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      onTap: () => context.push(AtlasRoutes.stylistChat(conversation.id)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: context.palette.accentSoft,
              borderRadius: BorderRadius.circular(AtlasCards.inner),
            ),
            child: Center(child: LucideIcon(LucideGlyph.messageCircle, color: context.palette.accent)),
          ),
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  // The time on the title's first line.
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(
                      child: Text(
                        conversation.title ?? context.l10n.chatTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.palette.ink,
                          fontSize: 17,
                        ),
                      ),
                    ),
                    const SizedBox(width: AtlasSpacing.xs),
                    Text(
                      conversationTime(conversation.updatedAt, DateTime.now()),
                      style: text.labelMedium?.copyWith(color: context.palette.textSecondary),
                    ),
                  ],
                ),
                if (conversation.lastMessage != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    conversation.lastMessage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                  ),
                ],
              ],
            ),
          ),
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
