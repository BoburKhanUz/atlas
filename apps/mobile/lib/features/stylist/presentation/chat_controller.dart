import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/idempotency_key.dart';
import '../../../core/network/request_outcome.dart';
import '../../../core/weather/domain/weather.dart';
import '../../../core/weather/providers.dart';
import '../data/stylist_repository.dart';
import '../domain/conversation.dart';
import '../providers.dart';

enum ChatStatus { loading, ready, loadFailed, notFound }

enum SendStatus {
  idle,
  sending,

  /// The server answered with an error: the message was not stored. The
  /// draft stays.
  failed,

  /// The answer was lost (timeout, connection, 5xx other than
  /// AI_UNAVAILABLE): the server may have stored the message (and answered).
  /// Never re-sent automatically; the user refreshes from the server and may
  /// explicitly send again — the same text re-uses the same Idempotency-Key,
  /// so the server returns the stored answer instead of a duplicate.
  unknown,
}

/// Saving one answer as an outfit: running, or refused with [failure].
@immutable
class AnswerSave {
  const AnswerSave({required this.messageId, this.failure});
  final String messageId;
  final ApiFailure? failure;
  bool get running => failure == null;
}

@immutable
class ChatState {
  const ChatState({
    this.status = ChatStatus.loading,
    this.conversationId,
    this.title,
    this.messages = const [],
    this.send = SendStatus.idle,
    this.pending,
    this.failure,
    this.summary,
    this.refreshing = false,
    this.resendNeedsConfirmation = false,
    this.startedNewConversation = false,
    this.sent = 0,
    this.answerSave,
  });

  final ChatStatus status;
  final String? conversationId;
  final String? title;

  /// As the server returned them (plus the confirmed turn after a send).
  final List<ChatMessage> messages;
  final SendStatus send;

  /// The text being sent / whose outcome is unknown (shown, not stored).
  final String? pending;
  final ApiFailure? failure;

  /// What the server used as context for its last answer.
  final StylistContextSummary? summary;
  final bool refreshing;

  /// After an unknown outcome, sending again needs the user's confirmation
  /// (it may duplicate the message).
  final bool resendNeedsConfirmation;

  /// The server answered with a different conversation id than the one sent.
  /// The server now answers 404 for an unknown or foreign id instead, so this
  /// is only a safeguard.
  final bool startedNewConversation;

  /// Confirmed sends (the composer clears its draft when this grows).
  final int sent;

  /// Saving an answer's clothes as an outfit: running, or its refusal.
  final AnswerSave? answerSave;

  bool get busy => send == SendStatus.sending || refreshing;

  /// The quick replies are offered under the newest answer when it shows
  /// clothes, while nothing is being sent or reloaded (the screen also
  /// waits for an empty message box).
  bool get quickRepliesOffered =>
      status == ChatStatus.ready &&
      !busy &&
      pending == null &&
      send != SendStatus.unknown &&
      (messages.lastOrNull?.showsClothes ?? false);

  /// A finished save's outcome is dropped once the conversation moved on;
  /// a running one is kept.
  AnswerSave? Function()? get _settledSave => (answerSave?.running ?? false) ? null : () => null;

  ChatState copyWith({
    ChatStatus? status,
    String? conversationId,
    String? Function()? title,
    List<ChatMessage>? messages,
    SendStatus? send,
    String? Function()? pending,
    ApiFailure? Function()? failure,
    StylistContextSummary? Function()? summary,
    bool? refreshing,
    bool? resendNeedsConfirmation,
    bool? startedNewConversation,
    int? sent,
    AnswerSave? Function()? answerSave,
  }) => ChatState(
    status: status ?? this.status,
    conversationId: conversationId ?? this.conversationId,
    title: title == null ? this.title : title(),
    messages: messages ?? this.messages,
    send: send ?? this.send,
    pending: pending == null ? this.pending : pending(),
    failure: failure == null ? this.failure : failure(),
    summary: summary == null ? this.summary : summary(),
    refreshing: refreshing ?? this.refreshing,
    resendNeedsConfirmation: resendNeedsConfirmation ?? this.resendNeedsConfirmation,
    startedNewConversation: startedNewConversation ?? this.startedNewConversation,
    sent: sent ?? this.sent,
    answerSave: answerSave == null ? this.answerSave : answerSave(),
  );
}

/// Outcome of [ChatController.send].
enum SendResult { sent, invalid, blocked, needsConfirmation, failed, unknown }

/// One send exactly as it went out, kept after an unknown outcome so that a
/// confirmed re-send repeats it with the same Idempotency-Key.
typedef _Outgoing = ({String key, String message, String? conversationId, String? occasion, WeatherFields? weather});

/// One conversation. Sending is ONE POST per explicit action, never retried
/// automatically; the draft stays in the composer until the server
/// confirms. After a lost answer the app does not guess: it shows the
/// server's transcript on request ("refresh") and re-sending is an explicit,
/// confirmed action.
class ChatController extends Notifier<ChatState> {
  ChatController(this.key);

  /// A conversation id, or [newChatKey].
  final String key;

  StylistRepository get _repo => ref.read(stylistRepositoryProvider);

  /// The request whose outcome is unknown (never shown, never logged).
  _Outgoing? _unknown;

  @override
  ChatState build() {
    if (key == newChatKey) return const ChatState(status: ChatStatus.ready);
    Future.microtask(() => _load(key));
    return ChatState(conversationId: key);
  }

  Future<void> _load(String id) async {
    try {
      final c = await _repo.conversation(id);
      if (!ref.mounted) return;
      state = state.copyWith(status: ChatStatus.ready, title: () => c.title, messages: c.messages);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      final missing = f is ApiHttpFailure && f.code == ApiErrorCode.notFound;
      state = state.copyWith(status: missing ? ChatStatus.notFound : ChatStatus.loadFailed, failure: () => f);
    }
  }

  Future<void> retryLoad() async {
    final id = state.conversationId;
    if (id == null || state.status != ChatStatus.loadFailed) return;
    state = state.copyWith(status: ChatStatus.loading, failure: () => null);
    await _load(id);
  }

  /// Sends [draft] (trimmed, 1–2000 characters) with an optional occasion
  /// and the weather when it is fresh. After an unknown outcome the user
  /// must confirm ([confirmResend]) that sending again may duplicate.
  /// Nothing is sent while the owner has the stylist switched off.
  Future<SendResult> send(String draft, {String? occasion, bool confirmResend = false}) async {
    final message = StylistLimits.validMessage(draft);
    if (message == null) return SendResult.invalid;
    if (state.busy || state.status != ChatStatus.ready) return SendResult.blocked;
    // Kept: the refusal below switches the stylist off even when this
    // screen was closed meanwhile.
    final switches = ref.read(featureSwitchesProvider.notifier);
    if (!switches.isOn(AppFeature.stylist)) return SendResult.blocked;
    if (state.resendNeedsConfirmation && !confirmResend) return SendResult.needsConfirmation;
    final sendOccasion = occasion != null && occasion.length <= StylistLimits.maxOccasion ? occasion : null;
    final previous = _unknown;
    // A confirmed re-send of the same text repeats the lost request exactly
    // (same key, conversation, occasion and weather): the server then returns
    // the stored answer if the first attempt had succeeded.
    final out = previous != null && confirmResend && previous.message == message && previous.occasion == sendOccasion
        ? previous
        : (
            key: newIdempotencyKey(),
            message: message,
            conversationId: state.conversationId,
            occasion: sendOccasion,
            weather: switch (ref.read(weatherControllerProvider.notifier).freshWeather) {
              final w? => weatherFieldsOf(w),
              null => null,
            },
          );
    final sentId = out.conversationId;
    state = state.copyWith(send: SendStatus.sending, pending: () => message, failure: () => null);
    try {
      final r = await _repo.send(
        message: out.message,
        idempotencyKey: out.key,
        conversationId: out.conversationId,
        occasion: out.occasion,
        weather: out.weather,
      );
      _unknown = null;
      if (!ref.mounted) return SendResult.sent;
      final switched = sentId != null && r.conversationId != sentId;
      if (switched) AppLog.info('stylist: the server started a new conversation');
      state = state.copyWith(
        conversationId: r.conversationId,
        // A different conversation: the earlier messages are not part of it.
        messages: [
          if (!switched) ...state.messages,
          ChatMessage(role: 'user', content: message),
          ChatMessage(
            id: r.messageId,
            role: 'assistant',
            content: r.assistantMessage,
            items: r.items,
            outfit: r.outfit,
          ),
        ],
        title: switched || sentId == null ? () => null : null,
        send: SendStatus.idle,
        pending: () => null,
        summary: () => r.contextSummary,
        resendNeedsConfirmation: false,
        startedNewConversation: switched || state.startedNewConversation,
        sent: state.sent + 1,
        answerSave: state._settledSave,
      );
      ref.invalidate(conversationListProvider);
      return SendResult.sent;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('stylist message: ${f.describe()}');
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) {
        // The owner switched the stylist off: the screen shows that notice
        // in place of an error; the draft stays.
        switches.switchedOff(AppFeature.stylist);
        if (identical(out, previous)) {
          // The refused request repeated a lost one: that one may still have
          // been stored, so its outcome stays unknown and a later re-send
          // still repeats it (same key) after confirmation.
          if (ref.mounted) state = state.copyWith(send: SendStatus.unknown, resendNeedsConfirmation: true);
          return SendResult.failed;
        }
        _unknown = null;
        if (ref.mounted) {
          state = state.copyWith(
            send: SendStatus.idle,
            pending: () => null,
            failure: () => null,
            resendNeedsConfirmation: false,
          );
        }
        return SendResult.failed;
      }
      if (!ref.mounted) return SendResult.failed;
      if (_definitelyNotStored(f)) {
        _unknown = null;
        state = state.copyWith(
          send: SendStatus.failed,
          pending: () => null,
          failure: () => f,
          resendNeedsConfirmation: false,
        );
        return SendResult.failed;
      }
      _unknown = out;
      state = state.copyWith(send: SendStatus.unknown, failure: () => f, resendNeedsConfirmation: true);
      return SendResult.unknown;
    }
  }

  /// Shows what the server has (after an unknown outcome or any time). No
  /// matching is attempted: the transcript replaces the local one, the draft
  /// stays in the composer, and re-sending still needs confirmation.
  Future<void> refresh() async {
    final id = state.conversationId;
    if (id == null || state.busy) return;
    state = state.copyWith(refreshing: true);
    try {
      final c = await _repo.conversation(id);
      if (!ref.mounted) return;
      state = state.copyWith(
        refreshing: false,
        status: ChatStatus.ready,
        title: () => c.title,
        messages: c.messages,
        send: state.send == SendStatus.unknown ? SendStatus.idle : state.send,
        pending: () => null,
        failure: () => null,
        answerSave: state._settledSave,
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('conversation not refreshed: ${f.describe()}');
      state = state.copyWith(refreshing: false, failure: () => f);
    }
  }

  /// Saves the clothes of the answer [messageId] as an outfit, one save at
  /// a time; the outfit's id, or null when it was not saved (the reason is
  /// [ChatState.answerSave]'s failure). Saving again is safe: the server
  /// gives the outfit saved before instead of a copy.
  Future<String?> saveOutfit(String messageId) async {
    if (state.answerSave?.running ?? false) return null;
    if (!state.messages.any((m) => m.id == messageId && m.outfit.canSave)) return null;
    state = state.copyWith(answerSave: () => AnswerSave(messageId: messageId));
    try {
      final outfitId = await _repo.saveOutfit(messageId);
      if (!ref.mounted) return outfitId;
      state = state.copyWith(
        messages: _withOutfit(messageId, AnswerOutfit(canSave: false, savedOutfitId: outfitId)),
        answerSave: () => null,
      );
      return outfitId;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('stylist outfit not saved: ${f.describe()}');
      if (!ref.mounted) return null;
      // The server says these clothes are no outfit (any more) or the answer
      // is gone: the button goes away, the reason stays.
      final refused =
          f is ApiHttpFailure && (f.code == ApiErrorCode.validationError || f.code == ApiErrorCode.notFound);
      state = state.copyWith(
        messages: refused ? _withOutfit(messageId, AnswerOutfit.none) : null,
        answerSave: () => AnswerSave(messageId: messageId, failure: f),
      );
      return null;
    }
  }

  List<ChatMessage> _withOutfit(String messageId, AnswerOutfit outfit) => [
    for (final m in state.messages) m.id == messageId ? m.withOutfit(outfit) : m,
  ];

  /// The server answered and stored nothing (or the request never left).
  /// AI_UNAVAILABLE (503) and AI_QUOTA_EXCEEDED (429) are definite: the
  /// server stores a turn only when it succeeds. IDEMPOTENCY_IN_PROGRESS is
  /// not: the first attempt is still running and may still be stored.
  static bool _definitelyNotStored(ApiFailure f) => definitelyNoEffect(
    f,
    alsoDefinite: const {ApiErrorCode.aiUnavailable},
    neverDefinite: const {ApiErrorCode.idempotencyInProgress},
  );
}
