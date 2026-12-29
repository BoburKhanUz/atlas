import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai_report/domain/ai_report.dart';
import '../../../core/ai_report/presentation/ai_report_action.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/catalog/outfit_labels.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart' show clockTime;
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/legal/providers.dart';
import '../../../core/media/item_thumbnail.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/weather/providers.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_pill_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../data/stylist_repository.dart';
import '../domain/conversation.dart';
import '../providers.dart';
import 'chat_controller.dart';

/// The stylist's picture beside its answers; an answer's clothes line up
/// with the bubble past it.
const _avatar = 36.0;

/// One conversation with the AI stylist.
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.chatKey});

  /// A conversation id or [newChatKey].
  final String chatKey;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _draft = TextEditingController();
  final _focus = FocusNode();
  String? _occasion;

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!await ensureAiConsents(context, ref) || !mounted) return;
    final c = ref.read(chatControllerProvider(widget.chatKey).notifier);
    var result = await c.send(_draft.text, occasion: _occasion);
    if (result == SendResult.needsConfirmation && mounted) {
      final ok = await showDialog<bool>(
        context: context,
        barrierColor: context.palette.scrim,
        builder: (_) => LooklyConfirmDialog(
          title: context.l10n.chatResendTitle,
          message: context.l10n.chatResendMessage,
          confirmLabel: context.l10n.chatResendConfirm,
          confirmKey: const Key('chat.confirmResend'),
        ),
      );
      if (ok == true) result = await c.send(_draft.text, occasion: _occasion, confirmResend: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = chatControllerProvider(widget.chatKey);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    ref.watch(aiConsentsProvider); // known by the time a message is sent
    // Switched off by the owner (P1.4): the history stays readable, nothing
    // new can be written.
    final on = ref.watch(featureSwitchesProvider.select((f) => f.stylist));
    // The draft is cleared only once the server confirmed the message.
    ref.listen(provider.select((x) => x.sent), (prev, next) {
      if (next > (prev ?? 0)) _draft.clear();
    });
    final text = Theme.of(context).textTheme;

    final Widget body = switch (s.status) {
      ChatStatus.loading => LoadingView(items: 2, semanticLabel: context.l10n.chatLoading),
      ChatStatus.notFound => EmptyStateView(
        glyph: LucideGlyph.searchX,
        title: context.l10n.chatNotFoundTitle,
        message: context.l10n.chatNotFoundMessage,
      ),
      ChatStatus.loadFailed =>
        s.failure is NoNetworkFailure
            ? OfflineStateView(onRetry: c.retryLoad)
            : ErrorStateView(message: s.failure?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.retryLoad),
      ChatStatus.ready => _Messages(
        state: s,
        onSave: (id) => unawaited(c.saveOutfit(id)),
        onOpenOutfit: (id) async {
          await context.push(AtlasRoutes.outfitDetail(id));
          // It may have been taken out of the saved ones or deleted there.
          if (mounted) unawaited(c.refresh());
        },
        onImageExpired: s.conversationId == null ? null : () => unawaited(c.refresh()),
        onReported: c.answerReported,
        onReportGone: () => unawaited(c.answerGone()),
        onRetry: on
            ? (id) async {
                if (await ensureAiConsents(context, ref) && mounted) unawaited(c.retry(id));
              }
            : null,
        onSuggest: on
            ? (q) => _draft.value = TextEditingValue(
                text: q,
                selection: TextSelection.collapsed(offset: q.length),
              )
            : null,
      ),
    };

    final title = s.title ?? (s.conversationId == null ? context.l10n.chatNewTitle : context.l10n.chatTitle);
    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          child: Column(
            children: [
              // The mockup's header: a frosted card with back, the title and
              // (for a saved conversation) a refresh.
              Padding(
                padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xxs, AtlasSpacing.screen, 0),
                child: LooklyCard(
                  padding: const EdgeInsets.fromLTRB(
                    AtlasSpacing.xxs,
                    AtlasSpacing.xxs,
                    AtlasSpacing.xs,
                    AtlasSpacing.xxs,
                  ),
                  radius: const BorderRadius.all(Radius.circular(AtlasRadii.pill)),
                  child: Row(
                    children: [
                      RoundIconButton(
                        key: const Key('chat.back'),
                        glyph: LucideGlyph.chevronLeft,
                        label: context.l10n.commonBack,
                        onPressed: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.stylist),
                      ),
                      const SizedBox(width: AtlasSpacing.xs),
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.palette.ink,
                              fontSize: 21,
                            ),
                          ),
                        ),
                      ),
                      if (s.conversationId != null)
                        RoundIconButton(
                          key: const Key('chat.refresh'),
                          glyph: LucideGlyph.refresh,
                          label: context.l10n.commonRefresh,
                          onPressed: s.busy ? null : c.refresh,
                        ),
                    ],
                  ),
                ),
              ),
              // Content fades out at the edges of its area, never cut hard.
              Expanded(child: FadedEdges(child: body)),
              if (s.status == ChatStatus.ready)
                // Notices + composer never take more than about half the screen
                // (large text, a long draft): they scroll instead of overflowing.
                ConstrainedBox(
                  // Measured above the keyboard, so an open keyboard never pushes it
                  // past the screen.
                  constraints: BoxConstraints(
                    maxHeight: (MediaQuery.sizeOf(context).height - MediaQuery.viewInsetsOf(context).bottom) * 0.45,
                  ),
                  child: SingleChildScrollView(
                    reverse: true,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (s.startedNewConversation)
                          _Notice(
                            key: const Key('chat.newConversation'),
                            text: context.l10n.chatRestarted,
                            color: context.palette.textSecondary,
                          ),
                        if (!on)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AtlasSpacing.screen,
                              AtlasSpacing.xs,
                              AtlasSpacing.screen,
                              0,
                            ),
                            child: LooklyNotice(
                              key: const Key('chat.disabled'),
                              message: UserMessages.featureDisabled,
                              liveRegion: true,
                              compact: true,
                            ),
                          ),
                        if (s.send == SendStatus.unknown) _UnknownBanner(chatKey: widget.chatKey, state: s),
                        if (s.send == SendStatus.failed)
                          _Notice(
                            key: const Key('chat.failed'),
                            text: context.l10n.chatDraftKept(s.failure?.userMessage ?? context.l10n.chatNotSent),
                            color: context.palette.error,
                          ),
                        if (s.retryFailure case final f?)
                          _Notice(
                            key: const Key('chat.retryFailed'),
                            text: f.userMessage,
                            color: context.palette.error,
                            liveRegion: true,
                          ),
                        if (s.followFailure != null && s.answering)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(
                              AtlasSpacing.screen,
                              AtlasSpacing.xs,
                              AtlasSpacing.screen,
                              0,
                            ),
                            child: LooklyNotice(
                              key: const Key('chat.followStopped'),
                              glyph: LucideGlyph.info,
                              liveRegion: true,
                              compact: true,
                              message: context.l10n.chatReplyUnknown,
                              actions: [
                                LooklyNoticeAction(
                                  key: const Key('chat.followRefresh'),
                                  label: context.l10n.chatRefresh,
                                  glyph: LucideGlyph.refresh,
                                  onPressed: s.busy ? null : c.refresh,
                                ),
                              ],
                            ),
                          ),
                        if (on && s.status == ChatStatus.ready)
                          ValueListenableBuilder(
                            valueListenable: _draft,
                            builder: (context, draft, _) => _QuickReplies(
                              state: s,
                              draftEmpty: draft.text.trim().isEmpty,
                              onReply: (words) {
                                _draft.text = words;
                                unawaited(_send());
                              },
                            ),
                          ),
                        _Composer(
                          draft: _draft,
                          focus: _focus,
                          state: s,
                          enabled: on,
                          occasion: _occasion,
                          onOccasion: (o) => setState(() => _occasion = o),
                          onSend: _send,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({
    required this.state,
    required this.onSave,
    required this.onOpenOutfit,
    required this.onImageExpired,
    required this.onReported,
    required this.onReportGone,
    required this.onRetry,
    required this.onSuggest,
  });
  final ChatState state;

  /// The user reported the answer (by its id): it shows the mark.
  final ValueChanged<String> onReported;

  /// A report found its answer gone: the conversation is read again.
  final VoidCallback onReportGone;

  /// "Qayta urinish" on the failed last message (by its id). Null:
  /// disabled (the stylist is switched off).
  final ValueChanged<String>? onRetry;

  /// Saves the clothes an answer names as one outfit (by the answer's id).
  final ValueChanged<String> onSave;

  /// Opens a saved outfit (by its id).
  final ValueChanged<String> onOpenOutfit;

  /// A picture's address expired: reload the conversation. Null in a new
  /// chat, whose answers have fresh addresses.
  final VoidCallback? onImageExpired;

  /// Puts a suggested question into the composer (sent only by the user).
  /// Null: disabled (the stylist is switched off).
  final ValueChanged<String>? onSuggest;

  static List<(String, LucideGlyph)> suggestions(AppLocalizations l) => [
    (l.chatSuggestWork, LucideGlyph.briefcase),
    (l.chatSuggestBlackTrousers, LucideGlyph.shirt),
    (l.chatSuggestWedding, LucideGlyph.calendar),
    (l.chatSuggestMissing, LucideGlyph.search),
  ];

  @override
  Widget build(BuildContext context) {
    final s = state;
    // Row builders, oldest first: a row is built only when it scrolls into
    // view, so a long conversation costs what the screen shows.
    final items = <Widget Function()>[
      for (final m in s.messages) ...[
        () => _Bubble(message: m),
        if (m.fromUser && m.replyState == ReplyState.failed)
          () => _Unanswered(
            // Only the conversation's last message can be asked again.
            onRetry: s.retriableId == m.id && onRetry != null && !s.busy ? () => onRetry!(m.id!) : null,
            offered: s.retriableId == m.id,
            retrying: s.retrying && s.retriableId == m.id,
          ),
        if (m.showsClothes)
          () => _AnswerClothes(
            message: m,
            save: s.answerSave?.messageId == m.id ? s.answerSave : null,
            // One save at a time: the other answers' buttons wait.
            onSave: (s.answerSave?.running ?? false) && s.answerSave?.messageId != m.id ? null : () => onSave(m.id!),
            onOpen: onOpenOutfit,
            onImageExpired: onImageExpired,
          ),
        // Every stored answer of the stylist, after its clothes; never the
        // user's own messages, the typing state or "Javob olinmadi".
        if (m.reportable)
          () => Padding(
            // Lined up with the bubble, past the sparkle.
            padding: const EdgeInsetsDirectional.only(start: _avatar + AtlasSpacing.xs, bottom: AtlasSpacing.xs),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: AiReportAction(
                target: AiReportTarget.stylistAnswer(m.id!),
                reported: m.reported,
                keyPrefix: 'chat.answer.${m.id}',
                onSent: () => onReported(m.id!),
                onGone: onReportGone,
              ),
            ),
          ),
      ],
      if (s.pending case final pending?)
        () => _Bubble(
          message: ChatMessage(role: 'user', content: pending),
          pending: true,
        ),
      if (s.answering) () => const _Typing(),
    ];
    if (items.isEmpty) {
      final text = Theme.of(context).textTheme;
      return ListView(
        key: const Key('chat.empty'),
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.lg, AtlasSpacing.screen, AtlasSpacing.md),
        children: [
          const Center(child: StylistAvatar(size: 96)),
          const SizedBox(height: AtlasSpacing.md),
          FittedTitle(
            context.l10n.chatEmptyTitle,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: context.palette.ink,
              fontSize: 28,
              height: 1.15,
            ),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs),
            child: Text(
              context.l10n.chatEmptyBody,
              textAlign: TextAlign.center,
              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
          ),
          const SizedBox(height: AtlasSpacing.lg),
          for (final (i, (q, glyph)) in suggestions(context.l10n).indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
              child: _Suggestion(
                key: Key('chat.suggestion.$i'),
                label: q,
                glyph: glyph,
                onTap: switch (onSuggest) {
                  final suggest? => () => suggest(q),
                  null => null,
                },
              ),
            ),
        ],
      );
    }
    // Reversed: the newest message sits at the bottom and new ones scroll
    // into view on their own.
    return Align(
      alignment: Alignment.topCenter,
      child: ListView.builder(
        key: const Key('chat.messages'),
        reverse: true,
        // Few messages sit under the header, not at the bottom. Rows are
        // still built lazily: once the messages fill the screen the list
        // takes the full height and builds only the rows in view.
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.md, AtlasSpacing.screen, AtlasSpacing.md),
        itemCount: items.length,
        itemBuilder: (_, i) => items[items.length - 1 - i](),
      ),
    );
  }
}

/// A suggested question: its icon on a lavender tile, the words, a chevron.
class _Suggestion extends StatelessWidget {
  const _Suggestion({super.key, required this.label, required this.glyph, required this.onTap});
  final String label;
  final LucideGlyph glyph;

  /// Null: disabled, and shown faded.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = LooklyCard(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, AtlasSpacing.xs, AtlasSpacing.xs, AtlasSpacing.xs),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: context.palette.accentSoft, borderRadius: BorderRadius.circular(12)),
              child: Center(child: LucideIcon(glyph, size: 22, color: context.palette.accent)),
            ),
            const SizedBox(width: AtlasSpacing.sm),
            Expanded(
              child: Text(
                label,
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink, fontSize: 16),
              ),
            ),
            LucideIcon(LucideGlyph.chevronRight, size: 22, color: context.palette.ink),
          ],
        ),
      ),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: onTap == null ? Opacity(opacity: 0.5, child: card) : card,
    );
  }
}

/// One message: the user's on the right in violet, the stylist's on the
/// left in white beside the sparkle; the time under the text.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.pending = false});
  final ChatMessage message;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromUser;
    final text = Theme.of(context).textTheme;
    final fg = mine ? context.palette.onAccent : context.palette.ink;
    final time = message.createdAt;
    const big = Radius.circular(22);
    const small = Radius.circular(6);
    final bubble = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * (mine ? 0.78 : 0.72)),
      // One semantics node per bubble, at least 48 px high: the text is
      // selectable (long press), so the bubble is a touch target.
      child: MergeSemantics(
        child: Opacity(
          opacity: pending ? 0.85 : 1,
          child: Container(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.sm, AtlasSpacing.md, AtlasSpacing.xs),
            constraints: const BoxConstraints(minHeight: 48),
            decoration: BoxDecoration(
              gradient: mine ? context.palette.violetCard : null,
              color: mine ? null : context.palette.surface.withValues(alpha: 0.92),
              // The tail corner on the speaker's side (start/end, so RTL too).
              borderRadius: BorderRadiusDirectional.only(
                topStart: mine ? big : small,
                topEnd: big,
                bottomStart: big,
                bottomEnd: mine ? small : big,
              ),
              border: mine ? null : Border.all(color: context.palette.surface, width: 1.5),
              boxShadow: mine ? context.shadows.lift : context.shadows.tile,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  widthFactor: 1,
                  child: SelectableText(
                    message.content,
                    key: pending ? const Key('chat.pending') : null,
                    style: text.bodyLarge?.copyWith(color: fg, height: 1.35, fontSize: 16),
                  ),
                ),
                if (pending || time != null)
                  Text(
                    pending ? context.l10n.chatSending : clockTime(time!),
                    style: text.labelSmall?.copyWith(
                      color: mine ? context.palette.onAccent : context.palette.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
      child: Row(
        mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!mine) ...[const StylistAvatar(size: _avatar), const SizedBox(width: AtlasSpacing.xs)],
          Flexible(child: bubble),
        ],
      ),
    );
  }
}

/// Under a message the stylist could not answer: "Javob olinmadi" and, on
/// the conversation's last message, "Qayta urinish" (docs/plan/B12-2.md).
class _Unanswered extends StatelessWidget {
  const _Unanswered({required this.onRetry, required this.offered, required this.retrying});

  /// Null: the button is shown disabled (switched off, busy) or, when not
  /// [offered], not shown.
  final VoidCallback? onRetry;
  final bool offered;
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      key: const Key('chat.unanswered'),
      padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
      child: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: Wrap(
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AtlasSpacing.xs,
          runSpacing: AtlasSpacing.xxs,
          children: [
            // Announced when the answer to the last message fails while the
            // conversation is open; earlier failed messages are not re-read.
            Semantics(
              key: const Key('chat.unansweredText'),
              liveRegion: offered,
              container: true,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LucideIcon(LucideGlyph.info, size: 16, color: context.palette.error),
                  const SizedBox(width: AtlasSpacing.xxs),
                  Flexible(
                    child: Text(
                      context.l10n.chatNoReply,
                      style: text.bodySmall?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
            if (offered)
              LooklyPillButton(
                key: const Key('chat.retry'),
                label: context.l10n.commonRetry,
                glyph: LucideGlyph.refresh,
                filled: false,
                dense: true,
                loading: retrying,
                onPressed: onRetry,
              ),
          ],
        ),
      ),
    );
  }
}

/// The stylist is answering: the sparkle, three dots, "Stilist yozmoqda…".
class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      key: const Key('chat.typing'),
      padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const StylistAvatar(size: _avatar),
          const SizedBox(width: AtlasSpacing.xs),
          Semantics(
            liveRegion: true,
            label: context.l10n.chatTyping,
            excludeSemantics: true,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 14),
                  decoration: BoxDecoration(
                    color: context.palette.surface.withValues(alpha: 0.92),
                    borderRadius: const BorderRadiusDirectional.only(
                      topStart: Radius.circular(6),
                      topEnd: Radius.circular(22),
                      bottomStart: Radius.circular(22),
                      bottomEnd: Radius.circular(22),
                    ),
                    border: Border.all(color: context.palette.surface, width: 1.5),
                    boxShadow: context.shadows.tile,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 6),
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: context.palette.accentVivid.withValues(alpha: 0.35 + 0.2 * i),
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AtlasSpacing.xxs),
                Text(context.l10n.chatTyping, style: text.bodySmall?.copyWith(color: context.palette.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({super.key, required this.text, required this.color, this.liveRegion = false});
  final String text;
  final Color color;

  /// Announced by screen readers when it appears.
  final bool liveRegion;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
    child: Semantics(
      liveRegion: liveRegion,
      container: liveRegion,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: LucideIcon(LucideGlyph.info, size: 16, color: color),
          ),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    ),
  );
}

/// The answer did not come: the amber notice with the way to check —
/// refresh the conversation, or the list for a new one.
class _UnknownBanner extends ConsumerWidget {
  const _UnknownBanner({required this.chatKey, required this.state});
  final String chatKey;
  final ChatState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = ref.read(chatControllerProvider(chatKey).notifier);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0),
      child: LooklyNotice(
        key: const Key('chat.unknown'),
        glyph: LucideGlyph.info,
        liveRegion: true,
        compact: true,
        message: context.l10n.chatLost,
        actions: [
          if (state.conversationId != null)
            LooklyNoticeAction(
              key: const Key('chat.refreshFromServer'),
              label: context.l10n.chatRefresh,
              glyph: LucideGlyph.refresh,
              onPressed: state.busy ? null : c.refresh,
            )
          else
            LooklyNoticeAction(
              key: const Key('chat.openList'),
              label: context.l10n.chatList,
              glyph: LucideGlyph.messageCircle,
              onPressed: () {
                ref.invalidate(conversationListProvider);
                context.pop();
              },
            ),
        ],
      ),
    );
  }
}

class _Composer extends ConsumerWidget {
  const _Composer({
    required this.draft,
    required this.focus,
    required this.state,
    required this.enabled,
    required this.occasion,
    required this.onOccasion,
    required this.onSend,
  });
  final TextEditingController draft;

  /// The input's focus: a tap anywhere on its card (the pencil, the
  /// padding) puts the cursor there.
  final FocusNode focus;
  final ChatState state;

  /// False while the stylist is switched off: nothing can be written.
  final bool enabled;
  final String? occasion;
  final void Function(String?) onOccasion;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final sending = state.send == SendStatus.sending;
    final writable = enabled && !sending;
    final weather = ref.watch(weatherControllerProvider.notifier).freshWeather;
    ref.watch(weatherControllerProvider);
    const choices = [null, ...outfitOccasions];
    // With large text the composer would take about 40% of a small screen:
    // there the pencil makes room for the placeholder and the note folds to
    // one line.
    final compact = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: const EdgeInsets.only(top: AtlasSpacing.xs, bottom: AtlasSpacing.sm),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LooklyPillRow(
            pills: [
              for (final o in choices)
                LooklyPill(
                  key: Key('chat.occasion.${o ?? 'none'}'),
                  label: o == null ? context.l10n.chatNoOccasion : OutfitLabels.occasion(o),
                  selected: occasion == o,
                ),
            ],
            onSelected: writable ? (i) => onOccasion(choices[i]) : null,
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: draft,
              builder: (context, value, _) {
                final length = value.text.trim().length;
                final valid = StylistLimits.validMessage(value.text) != null;
                // One answer at a time: the next message waits for it.
                final canSend = enabled && valid && state.canSend;
                return Row(
                  children: [
                    Expanded(
                      // A tap anywhere on the card puts the cursor in the input
                      // (screen readers go to the input itself).
                      child: GestureDetector(
                        excludeFromSemantics: true,
                        behavior: HitTestBehavior.opaque,
                        onTap: writable ? focus.requestFocus : null,
                        child: LooklyCard(
                          radius: const BorderRadius.all(Radius.circular(26)),
                          padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, 2, AtlasSpacing.md, 2),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              if (!compact) ...[
                                LucideIcon(LucideGlyph.pencil, size: 20, color: context.palette.textSecondary),
                                const SizedBox(width: AtlasSpacing.xs),
                              ],
                              Expanded(
                                child: TextField(
                                  key: const Key('chat.input'),
                                  controller: draft,
                                  focusNode: focus,
                                  // Switched off: the kept draft can still be read and copied.
                                  enabled: !sending,
                                  readOnly: !enabled,
                                  minLines: 1,
                                  maxLines: 5,
                                  textInputAction: TextInputAction.newline,
                                  style: text.bodyLarge?.copyWith(color: context.palette.ink),
                                  decoration: InputDecoration(
                                    // Shrinks rather than ending in "…" (a narrow phone, large text).
                                    hint: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      alignment: Alignment.centerLeft,
                                      child: Text(
                                        context.l10n.chatHint,
                                        maxLines: 1,
                                        style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
                                      ),
                                    ),
                                    filled: false,
                                    border: InputBorder.none,
                                    enabledBorder: InputBorder.none,
                                    focusedBorder: InputBorder.none,
                                    disabledBorder: InputBorder.none,
                                    isDense: true,
                                    contentPadding: const EdgeInsets.symmetric(vertical: 14),
                                    // Shown only near the limit.
                                    counterText: length >= StylistLimits.maxMessage - 200
                                        ? '$length / ${StylistLimits.maxMessage}'
                                        : '',
                                    counterStyle: length > StylistLimits.maxMessage
                                        ? text.labelSmall?.copyWith(color: context.palette.error)
                                        : text.labelSmall,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: AtlasSpacing.xs),
                    _SendButton(sending: sending, onPressed: canSend ? onSend : null),
                  ],
                );
              },
            ),
          ),
          SizedBox(height: compact ? 0 : AtlasSpacing.xs),
          _Disclosure(
            text: [if (weather != null) context.l10n.chatWeatherNote, context.l10n.chatMemoryNote].join(' '),
            foldable: compact,
          ),
        ],
      ),
    );
  }
}

/// What the stylist takes into account and may remember, under the input.
/// [foldable] (large text): one line ending in "…", a tap shows it whole
/// and another folds it; screen readers always read it whole.
class _Disclosure extends StatefulWidget {
  const _Disclosure({required this.text, required this.foldable});
  final String text;
  final bool foldable;

  @override
  State<_Disclosure> createState() => _DisclosureState();
}

class _DisclosureState extends State<_Disclosure> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final folded = widget.foldable && !_open;
    final row = Row(
      crossAxisAlignment: folded ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 1),
          child: LucideIcon(LucideGlyph.info, size: 16, color: context.palette.textSecondary),
        ),
        const SizedBox(width: AtlasSpacing.xs),
        Expanded(
          child: Text(
            widget.text,
            key: const Key('chat.disclosure'),
            maxLines: folded ? 1 : null,
            overflow: folded ? TextOverflow.ellipsis : null,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w500),
          ),
        ),
        if (widget.foldable) ...[
          const SizedBox(width: AtlasSpacing.xs),
          LucideIcon(
            _open ? LucideGlyph.chevronUp : LucideGlyph.chevronDown,
            size: 16,
            color: context.palette.textSecondary,
          ),
        ],
      ],
    );
    if (!widget.foldable) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
        child: row,
      );
    }
    void toggle() => setState(() => _open = !_open);
    return Semantics(
      button: true,
      expanded: _open,
      label: widget.text,
      onTap: toggle,
      excludeSemantics: true,
      // Its own transparent Material, so the ripple shows over the
      // page's gradient.
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('chat.disclosure.toggle'),
          onTap: toggle,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
              child: row,
            ),
          ),
        ),
      ),
    );
  }
}

/// The round violet send button (an arrow), 52 pt; a spinner while sending.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.sending, required this.onPressed});
  final bool sending;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      label: context.l10n.chatSend,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: context.l10n.chatSend,
        excludeFromSemantics: true,
        child: Opacity(
          opacity: enabled || sending ? 1 : 0.6,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: context.palette.violetCard,
              shape: BoxShape.circle,
              boxShadow: enabled ? context.shadows.lift : null,
            ),
            child: Material(
              type: MaterialType.transparency,
              shape: const CircleBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('chat.send'),
                onTap: onPressed,
                child: SizedBox.square(
                  dimension: 52,
                  child: Center(
                    child: sending
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.onAccent),
                          )
                        : LucideIcon(LucideGlyph.arrowRight, color: context.palette.onAccent),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Under a stylist answer: the pictures of the clothes it names and, when
/// they are one outfit, "Obraz sifatida saqlash" (then "Saqlandi", which
/// opens the outfit).
class _AnswerClothes extends StatelessWidget {
  const _AnswerClothes({
    required this.message,
    required this.save,
    required this.onSave,
    required this.onOpen,
    required this.onImageExpired,
  });

  final ChatMessage message;

  /// This answer's save, when one runs or failed.
  final AnswerSave? save;

  /// Null while another answer is being saved.
  final VoidCallback? onSave;
  final ValueChanged<String> onOpen;
  final VoidCallback? onImageExpired;

  @override
  Widget build(BuildContext context) {
    final outfit = message.outfit;
    final saving = save?.running ?? false;
    final failure = save?.failure;
    return Padding(
      // Lined up with the bubble, past the sparkle.
      padding: const EdgeInsetsDirectional.only(start: _avatar + AtlasSpacing.xs, bottom: AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Wrap(
            key: Key('chat.clothes.${message.id}'),
            spacing: AtlasSpacing.xs,
            runSpacing: AtlasSpacing.xs,
            children: [for (final item in message.items) _ClothTile(item: item, onImageExpired: onImageExpired)],
          ),
          if (outfit.savedOutfitId case final id?) ...[
            const SizedBox(height: AtlasSpacing.xs),
            LooklyPillButton(
              key: Key('chat.saved.${message.id}'),
              label: context.l10n.chatSaved,
              expand: true,
              glyph: LucideGlyph.bookmarkFilled,
              filled: false,
              selected: true,
              semanticLabel: context.l10n.chatSavedOpen,
              onPressed: () => onOpen(id),
            ),
          ] else if (outfit.canSave) ...[
            const SizedBox(height: AtlasSpacing.xs),
            LooklyPillButton(
              key: Key('chat.save.${message.id}'),
              label: context.l10n.chatSaveOutfit,
              expand: true,
              glyph: LucideGlyph.bookmarkPlus,
              filled: false,
              loading: saving,
              onPressed: saving ? null : onSave,
            ),
          ],
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xxs),
              // Announced: the spinner stops and the reason is read out.
              child: Semantics(
                liveRegion: true,
                child: Text(
                  failure.userMessage,
                  key: Key('chat.saveFailed.${message.id}'),
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: context.palette.error),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One named item: its picture (or the shirt glyph) and its name ("Oq futbolka").
class _ClothTile extends StatelessWidget {
  const _ClothTile({required this.item, required this.onImageExpired});
  final StylistItem item;
  final VoidCallback? onImageExpired;

  /// The tile's width at the normal text size; it grows with larger text
  /// (up to [widest], so two still fit side by side on a 320 pt phone) to
  /// keep the item's name whole.
  static const base = 84.0;
  static const widest = 116.0;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final width = MediaQuery.textScalerOf(context).scale(base).clamp(base, widest);
    final name = WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);
    final image = item.image;
    return Semantics(
      label: name,
      excludeSemantics: true,
      child: SizedBox(
        width: width,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: width,
              height: width * 5 / 4,
              decoration: BoxDecoration(
                color: context.palette.surface,
                borderRadius: AtlasRadii.control,
                boxShadow: context.shadows.thumbnail,
              ),
              clipBehavior: Clip.antiAlias,
              child: image == null
                  ? Center(child: LucideIcon(LucideGlyph.shirt, size: 28, color: context.palette.textSecondary))
                  : SignedImage(
                      image: thumbnailRef(
                        imageId: image.id,
                        url: image.url,
                        thumbnailUrl: image.thumbnailUrl,
                        expiresAt: image.urlExpiresAt,
                      ),
                      onExpired: onImageExpired,
                    ),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: text.labelMedium?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

/// Follow-up questions under the newest answer that shows clothes, while the
/// message box is empty. A tap sends its words as the user's message.
class _QuickReplies extends StatelessWidget {
  const _QuickReplies({required this.state, required this.draftEmpty, required this.onReply});
  final ChatState state;
  final bool draftEmpty;
  final ValueChanged<String> onReply;

  static List<(String, String)> replies(AppLocalizations l) => [
    (l.chatReplyOther, l.chatReplyOtherMessage),
    (l.chatReplyFormal, l.chatReplyFormalMessage),
    (l.chatReplyAccessory, l.chatReplyAccessoryMessage),
  ];

  @override
  Widget build(BuildContext context) {
    final shown = draftEmpty && state.quickRepliesOffered;
    if (!shown) return const SizedBox.shrink();
    final replies = _QuickReplies.replies(context.l10n);
    return Padding(
      key: const Key('chat.quickReplies'),
      padding: const EdgeInsets.only(bottom: AtlasSpacing.xxs),
      child: LooklyPillRow(
        pills: [
          for (final (i, (label, _)) in replies.indexed)
            LooklyPill(key: Key('chat.quickReply.$i'), label: label, selected: false),
        ],
        onSelected: (i) => onReply(replies[i].$2),
      ),
    );
  }
}
