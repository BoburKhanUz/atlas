import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/ai_report/domain/ai_report.dart';
import '../../../core/ai_report/presentation/ai_report_action.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/legal/ai_consent_sheet.dart';
import '../../../core/legal/providers.dart';
import '../../../core/media/item_thumbnail.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/weather/providers.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_pill_row.dart';
import '../../../core/widgets/lookly_settings_row.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/outfit_composition.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/stylist_repository.dart';
import '../domain/conversation.dart';
import '../providers.dart';
import 'chat_controller.dart';

/// Between the messages, and between a message and what belongs under it.
const _gap = 14.0;

/// The conversation in the Stylist tab: its messages and, over the tab bar,
/// the box to write in (owner's canvas, 2026-12-30).
class ChatView extends ConsumerStatefulWidget {
  const ChatView({super.key, required this.chatKey, required this.onOpenList});

  /// A conversation id or the key of a new chat ([isNewChatKey]).
  final String chatKey;

  /// Opens the list of conversations.
  final VoidCallback onOpenList;

  @override
  ConsumerState<ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<ChatView> {
  final _draft = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _draft.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!await ensureAiConsents(context, ref) || !mounted) return;
    final c = ref.read(chatControllerProvider(widget.chatKey).notifier);
    final result = await c.send(_draft.text);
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
      if (ok == true) await c.send(_draft.text, confirmResend: true);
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
    Future<void> open(String id) async {
      await context.push(AtlasRoutes.outfitDetail(id));
      // It may have been taken out of the saved ones or deleted there.
      if (mounted) unawaited(c.refresh());
    }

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
        // An answer's outfit has no page of its own until it is saved.
        onView: (m) async {
          final id = m.outfit.savedOutfitId ?? await c.saveOutfit(m.id!);
          if (id != null && mounted) await open(id);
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
    // The tab bar stands over the page's bottom (Scaffold.extendBody): the
    // box ends a little above it, or right above an open keyboard.
    final under = MediaQuery.paddingOf(context).bottom;
    final typing = View.of(context).viewInsets.bottom > 0;
    const side = EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, 0);

    return LayoutBuilder(
      builder: (context, box) => Column(
        children: [
          // Content fades out at the edges of its area, never cut hard.
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: FadedEdges(child: body),
            ),
          ),
          if (s.status == ChatStatus.ready)
            // Notices + composer never take more than about half the screen
            // (large text, a long draft): they scroll instead of overflowing.
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: (box.maxHeight - under) * 0.55),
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
                        padding: side,
                        child: LooklyNotice(
                          key: const Key('chat.disabled'),
                          message: UserMessages.featureDisabled,
                          liveRegion: true,
                          compact: true,
                        ),
                      ),
                    if (s.send == SendStatus.unknown)
                      Padding(
                        padding: side,
                        child: LooklyNotice(
                          key: const Key('chat.unknown'),
                          glyph: LucideGlyph.info,
                          liveRegion: true,
                          compact: true,
                          message: context.l10n.chatLost,
                          // The way to check: the conversation again, or the
                          // list for a new one.
                          actions: [
                            if (s.conversationId != null)
                              LooklyNoticeAction(
                                key: const Key('chat.refreshFromServer'),
                                label: context.l10n.chatRefresh,
                                glyph: LucideGlyph.refresh,
                                onPressed: s.busy ? null : c.refresh,
                              )
                            else
                              LooklyNoticeAction(
                                key: const Key('chat.openList'),
                                label: context.l10n.chatList,
                                glyph: LucideGlyph.history,
                                onPressed: () {
                                  ref.invalidate(conversationListProvider);
                                  widget.onOpenList();
                                },
                              ),
                          ],
                        ),
                      ),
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
                        padding: side,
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
                    if (on)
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
                    _Composer(draft: _draft, focus: _focus, state: s, enabled: on, onSend: _send),
                  ],
                ),
              ),
            ),
          // The bar brings a fade of its own above it, counted in its height.
          SizedBox(height: typing ? under + AtlasSpacing.sm : math.max(AtlasSpacing.sm, under - 4)),
        ],
      ),
    );
  }
}

class _Messages extends StatelessWidget {
  const _Messages({
    required this.state,
    required this.onSave,
    required this.onView,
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

  /// Opens the page of the outfit an answer names.
  final ValueChanged<ChatMessage> onView;

  /// A picture's address expired: reload the conversation. Null in a new
  /// chat, whose answers have fresh addresses.
  final VoidCallback? onImageExpired;

  /// Puts a suggested question into the composer (sent only by the user).
  /// Null: disabled (the stylist is switched off).
  final ValueChanged<String>? onSuggest;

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
            onView: () => onView(m),
            onImageExpired: onImageExpired,
          ),
        // Every stored answer of the stylist, after its clothes; never the
        // user's own messages, the typing state or "Javob olinmadi".
        if (m.reportable)
          () => Padding(
            padding: const EdgeInsets.only(bottom: _gap),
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
    if (items.isEmpty) return _Start(onSuggest: onSuggest);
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
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, _gap, AtlasSpacing.screen, 0),
        itemCount: items.length,
        itemBuilder: (_, i) => items[items.length - 1 - i](),
      ),
    );
  }
}

/// A conversation with nothing in it yet: what to ask about, ready questions
/// and what the stylist takes into account and may remember.
class _Start extends ConsumerWidget {
  const _Start({required this.onSuggest});
  final ValueChanged<String>? onSuggest;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final text = Theme.of(context).textTheme;
    ref.watch(weatherControllerProvider);
    final weather = ref.read(weatherControllerProvider.notifier).freshWeather;
    return ListView(
      key: const Key('chat.empty'),
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, _gap, AtlasSpacing.screen, AtlasSpacing.md),
      children: [
        Semantics(header: true, child: Text(l.chatEmptyTitle, style: text.titleLarge?.copyWith(fontSize: 17))),
        const SizedBox(height: AtlasSpacing.xxs),
        Text(l.chatEmptyBody, style: text.bodyMedium?.copyWith(fontSize: 14)),
        const SizedBox(height: AtlasSpacing.md),
        Opacity(
          opacity: onSuggest == null ? 0.5 : 1,
          child: LooklyRowGroup(
            children: [
              for (final (i, (question, glyph)) in _suggestions(l).indexed)
                LooklySettingsRow(
                  key: Key('chat.suggestion.$i'),
                  label: question,
                  glyph: glyph,
                  onTap: switch (onSuggest) {
                    final suggest? => () => suggest(question),
                    null => null,
                  },
                ),
            ],
          ),
        ),
        const SizedBox(height: _gap),
        Text(
          [if (weather != null) l.chatWeatherNote, l.chatMemoryNote].join(' '),
          key: const Key('chat.disclosure'),
          style: text.bodySmall?.copyWith(fontSize: 13, height: 1.45, color: context.palette.textSecondary),
        ),
      ],
    );
  }

  static List<(String, LucideGlyph)> _suggestions(AppLocalizations l) => [
    (l.chatSuggestWork, LucideGlyph.briefcase),
    (l.chatSuggestBlackTrousers, LucideGlyph.shirt),
    (l.chatSuggestWedding, LucideGlyph.calendar),
    (l.chatSuggestMissing, LucideGlyph.search),
  ];
}

/// One message: the user's in a violet bubble on the right, the stylist's as
/// plain text over the page.
class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, this.pending = false});
  final ChatMessage message;
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final mine = message.fromUser;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final words = SelectableText(
      message.content,
      key: pending ? const Key('chat.pending') : null,
      style: text.bodyLarge?.copyWith(color: mine ? p.onAccent : p.ink, fontSize: 15, height: 1.45),
    );
    // One semantics node per message, at least 48 px high: the text is
    // selectable (long press), so the message is a touch target.
    if (!mine) {
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: AtlasSpacing.lg, bottom: _gap),
        child: MergeSemantics(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
            child: Align(alignment: AlignmentDirectional.centerStart, heightFactor: 1, child: words),
          ),
        ),
      );
    }
    const big = Radius.circular(20);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 56, bottom: _gap),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          MergeSemantics(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
              constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
              decoration: BoxDecoration(
                color: p.accentFill,
                // The tail corner on the speaker's side (start/end, so RTL too).
                borderRadius: const BorderRadiusDirectional.only(
                  topStart: big,
                  topEnd: big,
                  bottomStart: big,
                  bottomEnd: Radius.circular(6),
                ),
              ),
              child: words,
            ),
          ),
          if (pending) ...[
            const SizedBox(height: AtlasSpacing.xxs),
            Text(context.l10n.chatSending, style: text.bodySmall?.copyWith(fontSize: 13, color: p.textSecondary)),
          ],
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
      padding: const EdgeInsets.only(bottom: _gap),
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

/// The stylist is answering: three dots and "Stilist yozmoqda…".
class _Typing extends StatelessWidget {
  const _Typing();

  @override
  Widget build(BuildContext context) => Padding(
    key: const Key('chat.typing'),
    padding: const EdgeInsets.only(bottom: _gap),
    child: Semantics(
      liveRegion: true,
      label: context.l10n.chatTyping,
      excludeSemantics: true,
      child: Row(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: context.palette.accentVivid.withValues(alpha: 0.35 + 0.2 * i),
                shape: BoxShape.circle,
              ),
            ),
          ],
          const SizedBox(width: AtlasSpacing.xs),
          Flexible(
            child: Text(
              context.l10n.chatTyping,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(fontSize: 15, color: context.palette.textSecondary),
            ),
          ),
        ],
      ),
    ),
  );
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

/// The box to write in, with the send button inside it.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.draft,
    required this.focus,
    required this.state,
    required this.enabled,
    required this.onSend,
  });
  final TextEditingController draft;
  final FocusNode focus;
  final ChatState state;

  /// False while the stylist is switched off: nothing can be written.
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final sending = state.send == SendStatus.sending;
    final style = text.bodyLarge?.copyWith(fontSize: 16, height: 1.3, color: p.ink);
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: AtlasRadii.control,
      borderSide: BorderSide(color: color),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 10, AtlasSpacing.screen, 0),
      child: ValueListenableBuilder<TextEditingValue>(
        valueListenable: draft,
        builder: (context, value, _) {
          final length = value.text.trim().length;
          final valid = StylistLimits.validMessage(value.text) != null;
          // One answer at a time: the next message waits for it.
          final canSend = enabled && valid && state.canSend;
          final tooLong = length > StylistLimits.maxMessage;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Stack(
                children: [
                  TextField(
                    key: const Key('chat.input'),
                    controller: draft,
                    focusNode: focus,
                    // Switched off: the kept draft can still be read and copied.
                    enabled: !sending,
                    readOnly: !enabled,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    style: style,
                    decoration: InputDecoration(
                      // Shrinks rather than ending in "…" (a narrow phone, large text).
                      hint: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(context.l10n.chatHint, maxLines: 1, style: style?.copyWith(color: p.textSecondary)),
                      ),
                      filled: true,
                      fillColor: p.surface,
                      border: border(p.outline),
                      enabledBorder: border(p.outline),
                      disabledBorder: border(p.outline),
                      focusedBorder: border(p.accent),
                      isDense: true,
                      constraints: const BoxConstraints(minHeight: 52),
                      contentPadding: const EdgeInsetsDirectional.fromSTEB(13, 16, 56, 15),
                    ),
                  ),
                  PositionedDirectional(
                    end: 2,
                    bottom: 2,
                    child: _SendButton(sending: sending, onPressed: canSend ? onSend : null),
                  ),
                ],
              ),
              // Shown only near the limit.
              if (length >= StylistLimits.maxMessage - 200)
                Padding(
                  padding: const EdgeInsets.only(top: AtlasSpacing.xxs),
                  child: Text(
                    '$length / ${StylistLimits.maxMessage}',
                    key: const Key('chat.counter'),
                    textAlign: TextAlign.end,
                    style: text.bodySmall?.copyWith(fontSize: 13, color: tooLong ? p.error : p.textSecondary),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The lavender send button (an arrow up) inside the box: 44 pt in a 48 pt
/// target; a spinner while sending.
class _SendButton extends StatelessWidget {
  const _SendButton({required this.sending, required this.onPressed});
  final bool sending;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: context.l10n.chatSend,
      onTap: onPressed,
      excludeSemantics: true,
      child: Tooltip(
        message: context.l10n.chatSend,
        excludeFromSemantics: true,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: Material(
              color: p.accentSoft,
              borderRadius: const BorderRadius.all(Radius.circular(12)),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: const Key('chat.send'),
                onTap: onPressed,
                child: SizedBox.square(
                  dimension: 44,
                  child: Center(
                    child: sending
                        ? SizedBox.square(
                            dimension: 20,
                            child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
                          )
                        : LucideIcon(LucideGlyph.arrowUp, size: 22, color: p.accent),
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

/// Under a stylist answer: the clothes it names. One outfit is a picture
/// with "Saqlash" (then "Saqlandi") and "Ko‘rish"; anything else, the
/// clothes side by side.
class _AnswerClothes extends StatelessWidget {
  const _AnswerClothes({
    required this.message,
    required this.save,
    required this.onSave,
    required this.onView,
    required this.onImageExpired,
  });

  final ChatMessage message;

  /// This answer's save, when one runs or failed.
  final AnswerSave? save;

  /// Null while another answer is being saved.
  final VoidCallback? onSave;
  final VoidCallback onView;
  final VoidCallback? onImageExpired;

  static String _name(StylistItem i) =>
      WardrobeLabels.itemName(category: i.category, subcategory: i.subcategory, colors: i.colors);

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    final outfit = message.outfit;
    final saved = outfit.savedOutfitId != null;
    final saving = save?.running ?? false;
    final failure = save?.failure;
    final Widget clothes;
    if (saved || outfit.canSave) {
      final keep = LooklyPillButton(
        key: Key('chat.${saved ? 'saved' : 'save'}.${message.id}'),
        label: saved ? l.chatSaved : l.commonSave,
        semanticLabel: saved ? null : l.chatSaveOutfit,
        glyph: saved ? LucideGlyph.bookmarkFilled : LucideGlyph.bookmark,
        filled: false,
        selected: saved,
        expand: true,
        loading: saving,
        onPressed: saved || saving ? null : onSave,
      );
      final view = LooklyPillButton(
        key: Key('chat.view.${message.id}'),
        label: l.commonView,
        filled: false,
        expand: true,
        onPressed: saving || (!saved && onSave == null) ? null : onView,
      );
      clothes = LooklyCard(
        key: Key('chat.clothes.${message.id}'),
        padding: const EdgeInsets.all(11),
        radius: const BorderRadius.all(Radius.circular(22)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            OutfitComposition(
              height: 200,
              scale: 0.72,
              radius: 16,
              semanticLabel: message.items.map(_name).join(', '),
              pieces: [
                for (final i in message.items)
                  OutfitPiece(
                    place: OutfitPlace.of(i.category),
                    picture: _ClothPicture(item: i, onImageExpired: onImageExpired, fit: BoxFit.contain),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, box) => box.maxWidth >= MediaQuery.textScalerOf(context).scale(260)
                  ? Row(
                      children: [
                        Expanded(child: keep),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(child: view),
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        keep,
                        const SizedBox(height: AtlasSpacing.xs),
                        view,
                      ],
                    ),
            ),
          ],
        ),
      );
    } else {
      clothes = Wrap(
        key: Key('chat.clothes.${message.id}'),
        spacing: AtlasSpacing.xs,
        runSpacing: AtlasSpacing.xs,
        children: [for (final item in message.items) _ClothTile(item: item, onImageExpired: onImageExpired)],
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: AtlasSpacing.xxs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          clothes,
          if (failure != null)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs),
              // Announced: the spinner stops and the reason is read out.
              child: Semantics(
                liveRegion: true,
                child: Text(
                  failure.userMessage,
                  key: Key('chat.saveFailed.${message.id}'),
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 14, color: context.palette.error),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One named item: its picture and its name ("Oq futbolka").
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
    final width = MediaQuery.textScalerOf(context).scale(base).clamp(base, widest);
    final name = _AnswerClothes._name(item);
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
              height: width,
              padding: const EdgeInsets.all(AtlasSpacing.xs),
              decoration: BoxDecoration(color: context.palette.cutout, borderRadius: AtlasRadii.control),
              clipBehavior: Clip.antiAlias,
              child: _ClothPicture(item: item, onImageExpired: onImageExpired, fit: BoxFit.contain),
            ),
            const SizedBox(height: 6),
            Text(
              name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium
                  ?.copyWith(fontSize: 13, color: context.palette.ink, fontWeight: FontWeight.w600),
            ),
          ],
        ),
      ),
    );
  }
}

/// An item's picture, or the shirt glyph when it has none.
class _ClothPicture extends StatelessWidget {
  const _ClothPicture({required this.item, required this.onImageExpired, required this.fit});
  final StylistItem item;
  final VoidCallback? onImageExpired;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final image = item.image;
    if (image == null) {
      return Center(child: LucideIcon(LucideGlyph.shirt, size: 28, color: context.palette.textSecondary));
    }
    return SignedImage(
      image: thumbnailRef(
        imageId: image.id,
        url: image.url,
        thumbnailUrl: image.thumbnailUrl,
        expiresAt: image.urlExpiresAt,
      ),
      onExpired: onImageExpired,
      fit: fit,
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
    (l.chatReplyWarmer, l.chatReplyWarmerMessage),
  ];

  @override
  Widget build(BuildContext context) {
    final shown = draftEmpty && state.quickRepliesOffered;
    if (!shown) return const SizedBox.shrink();
    final replies = _QuickReplies.replies(context.l10n);
    return KeyedSubtree(
      key: const Key('chat.quickReplies'),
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
