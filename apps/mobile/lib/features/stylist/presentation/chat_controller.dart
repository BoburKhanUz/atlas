import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState, WidgetsBinding;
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

  /// The server's answer was lost (timeout, connection, 5xx other than
  /// AI_UNAVAILABLE): it may have stored the message. Never re-sent
  /// automatically; the user refreshes from the server and may explicitly
  /// send again — the same text re-uses the same Idempotency-Key, so the
  /// server returns the stored message instead of a duplicate.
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
    this.refreshing = false,
    this.retrying = false,
    this.retryFailure,
    this.resendNeedsConfirmation = false,
    this.startedNewConversation = false,
    this.sent = 0,
    this.answerSave,
    this.followFailure,
  });

  final ChatStatus status;
  final String? conversationId;
  final String? title;

  /// As the server returned them (plus the message the server accepted
  /// after a send, until the conversation is read again).
  final List<ChatMessage> messages;
  final SendStatus send;

  /// The text being sent / whose outcome is unknown (shown, not stored).
  final String? pending;
  final ApiFailure? failure;

  final bool refreshing;

  /// "Qayta urinish" on the failed last message is running.
  final bool retrying;

  /// Why the last "Qayta urinish" was refused (shown until the next one or
  /// the next send).
  final ApiFailure? retryFailure;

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

  /// Why the reads while an answer is prepared stopped for good (signed
  /// out, refused, a fault of this app): the user refreshes to see it.
  final ApiFailure? followFailure;

  bool get busy => send == SendStatus.sending || refreshing || retrying;

  /// The stylist is preparing the answer to a message here: the next one
  /// waits (the server allows one answer at a time in a conversation).
  bool get answering => messages.any((m) => m.answering);

  /// A new message can be sent now.
  bool get canSend => !busy && !answering;

  /// The conversation's last message when it is the user's and its answer
  /// failed: "Qayta urinish" asks again. A message followed by another one
  /// was given up and is not offered.
  String? get retriableId => switch (messages.lastOrNull) {
    ChatMessage(fromUser: true, replyState: ReplyState.failed, :final id?) => id,
    _ => null,
  };

  /// The quick replies are offered under the newest answer when it shows
  /// clothes, while nothing is being sent, answered or reloaded (the screen
  /// also waits for an empty message box).
  bool get quickRepliesOffered =>
      status == ChatStatus.ready &&
      canSend &&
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
    bool? refreshing,
    bool? retrying,
    ApiFailure? Function()? retryFailure,
    bool? resendNeedsConfirmation,
    bool? startedNewConversation,
    int? sent,
    AnswerSave? Function()? answerSave,
    ApiFailure? Function()? followFailure,
  }) => ChatState(
    status: status ?? this.status,
    conversationId: conversationId ?? this.conversationId,
    title: title == null ? this.title : title(),
    messages: messages ?? this.messages,
    send: send ?? this.send,
    pending: pending == null ? this.pending : pending(),
    failure: failure == null ? this.failure : failure(),
    refreshing: refreshing ?? this.refreshing,
    retrying: retrying ?? this.retrying,
    retryFailure: retryFailure == null ? this.retryFailure : retryFailure(),
    resendNeedsConfirmation: resendNeedsConfirmation ?? this.resendNeedsConfirmation,
    startedNewConversation: startedNewConversation ?? this.startedNewConversation,
    sent: sent ?? this.sent,
    answerSave: answerSave == null ? this.answerSave : answerSave(),
    followFailure: followFailure == null ? this.followFailure : followFailure(),
  );
}

/// Outcome of [ChatController.send].
enum SendResult { sent, invalid, blocked, needsConfirmation, failed, unknown }

/// One send exactly as it went out, kept after an unknown outcome so that a
/// confirmed re-send repeats it with the same Idempotency-Key.
typedef _Outgoing = ({String key, String message, String? conversationId, String? occasion, WeatherFields? weather});

/// One conversation. Sending is ONE POST per explicit action, never retried
/// automatically; the draft stays in the composer until the server
/// confirms. The server stores the message at once and its worker prepares
/// the answer (docs/plan/B12-2.md): while a message here waits, the
/// conversation is read again after growing waits until the answer (or
/// "Javob olinmadi") is there; reopening the conversation resumes. After a
/// lost send the app does not guess: it shows the server's transcript on
/// request ("refresh") and re-sending is an explicit, confirmed action.
class ChatController extends Notifier<ChatState> {
  ChatController(this.key);

  /// A conversation id, or [newChatKey].
  final String key;

  /// The waits between reads while an answer is prepared: doubling from the
  /// first to the last, then the last (the stylist answers in seconds).
  static const firstWait = Duration(seconds: 1);
  static const lastWait = Duration(seconds: 5);

  StylistRepository get _repo => ref.read(stylistRepositoryProvider);

  /// The request whose outcome is unknown (never shown, never logged).
  _Outgoing? _unknown;

  Timer? _timer;
  Duration _wait = firstWait;

  /// Pauses the reads while the app is not in front; only while they run.
  AppLifecycleListener? _lifecycle;

  /// The app is not in front (hidden, paused): no reads.
  var _background = false;

  /// A read was due while the app was not in front: read on return.
  var _paused = false;

  /// Counts the changes made here (a message accepted, a retry, a saved
  /// outfit, a refresh): a read that started before the latest one is not
  /// applied.
  int _version = 0;

  @override
  ChatState build() {
    ref.onDispose(() {
      _timer?.cancel();
      _lifecycle?.dispose();
    });
    if (key == newChatKey) return const ChatState(status: ChatStatus.ready);
    Future.microtask(() => _load(key));
    return ChatState(conversationId: key);
  }

  Future<void> _load(String id) async {
    try {
      final c = await _repo.conversation(id);
      if (!ref.mounted) return;
      _version++;
      state = state.copyWith(status: ChatStatus.ready, title: () => c.title, messages: c.messages);
      _schedule();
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
    if (!state.canSend || state.status != ChatStatus.ready) return SendResult.blocked;
    // Kept: the refusal below switches the stylist off even when this
    // screen was closed meanwhile.
    final switches = ref.read(featureSwitchesProvider.notifier);
    if (!switches.isOn(AppFeature.stylist)) return SendResult.blocked;
    if (state.resendNeedsConfirmation && !confirmResend) return SendResult.needsConfirmation;
    final sendOccasion = occasion != null && occasion.length <= StylistLimits.maxOccasion ? occasion : null;
    final previous = _unknown;
    // A confirmed re-send of the same text repeats the lost request exactly
    // (same key, conversation, occasion and weather): the server then returns
    // the stored message if the first attempt had succeeded.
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
    state = state.copyWith(
      send: SendStatus.sending,
      pending: () => message,
      failure: () => null,
      retryFailure: () => null,
    );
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
      _version++;
      state = state.copyWith(
        conversationId: r.conversationId,
        // A different conversation: the earlier messages are not part of it.
        // A replayed message already shown keeps its place (before its answer).
        messages: switched ? [r.message] : _placed(r.message),
        title: switched || sentId == null ? () => null : null,
        send: SendStatus.idle,
        pending: () => null,
        resendNeedsConfirmation: false,
        startedNewConversation: switched || state.startedNewConversation,
        sent: state.sent + 1,
        answerSave: state._settledSave,
        followFailure: () => null,
      );
      // A replay may give back a message already answered (or failed): the
      // conversation is read for its answer; otherwise the reads begin.
      if (r.message.answering) {
        _wait = firstWait;
        _schedule();
      } else {
        unawaited(_read());
      }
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
        // An answer is still being prepared here (sent from another device):
        // the conversation shows it, and the button waits for it.
        if (f case ApiHttpFailure(code: ApiErrorCode.conflict)) unawaited(_read());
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
      _version++;
      state = _withRetryReason(
        state.copyWith(
          refreshing: false,
          status: ChatStatus.ready,
          title: () => c.title,
          messages: c.messages,
          send: state.send == SendStatus.unknown ? SendStatus.idle : state.send,
          pending: () => null,
          failure: () => null,
          answerSave: state._settledSave,
          followFailure: () => null,
        ),
      );
      _schedule();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('conversation not refreshed: ${f.describe()}');
      state = state.copyWith(refreshing: false, failure: () => f);
      _schedule();
    }
  }

  /// "Qayta urinish": asks again for the answer to the failed last message
  /// [messageId] (a new unit of the day, as the server counts it). Nothing
  /// is asked while the owner has the stylist switched off.
  Future<void> retry(String messageId) async {
    if (state.busy || state.status != ChatStatus.ready || state.retriableId != messageId) return;
    final switches = ref.read(featureSwitchesProvider.notifier);
    if (!switches.isOn(AppFeature.stylist)) return;
    state = state.copyWith(retrying: true, retryFailure: () => null, failure: () => null);
    try {
      final r = await _repo.retry(messageId);
      if (!ref.mounted) return;
      _version++;
      state = state.copyWith(
        retrying: false,
        messages: [for (final m in state.messages) m.id == messageId ? r.message : m],
        followFailure: () => null,
      );
      _wait = firstWait;
      _schedule();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('stylist retry: ${f.describe()}');
      if (f case ApiHttpFailure(code: ApiErrorCode.featureDisabled)) switches.switchedOff(AppFeature.stylist);
      if (!ref.mounted) return;
      final switchedOff = f is ApiHttpFailure && f.code == ApiErrorCode.featureDisabled;
      state = state.copyWith(retrying: false, retryFailure: () => switchedOff ? null : f);
      // The message may have changed meanwhile (answered elsewhere, no
      // longer the last one), or the lost answer may hide an accepted retry:
      // the conversation shows what the server has.
      if (!definitelyNoEffect(f) || (f is ApiHttpFailure && f.code == ApiErrorCode.conflict)) {
        unawaited(_read());
      }
    }
  }

  /// While an answer is prepared here, the next read after the current wait
  /// (which then grows); otherwise none, and the next starts from the first.
  void _schedule() {
    _timer?.cancel();
    _timer = null;
    if (!ref.mounted ||
        state.status != ChatStatus.ready ||
        state.conversationId == null ||
        !state.answering ||
        state.followFailure != null) {
      _wait = firstWait;
      _paused = false;
      _background = false;
      _lifecycle?.dispose();
      _lifecycle = null;
      return;
    }
    if (_lifecycle == null) {
      _lifecycle = AppLifecycleListener(onStateChange: _lifecycleChanged);
      // The listener hears changes only from now on: start from where the app is.
      _background = switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached => true,
        _ => false,
      };
    }
    if (_background) {
      _paused = true;
      return;
    }
    _timer = Timer(_wait, () {
      _timer = null;
      unawaited(_read());
    });
    final doubled = _wait * 2;
    _wait = doubled > lastWait ? lastWait : doubled;
  }

  /// Not in front (hidden, paused): no reads; back in front: one at once,
  /// then the waits start again from the first.
  void _lifecycleChanged(AppLifecycleState s) {
    switch (s) {
      case AppLifecycleState.hidden || AppLifecycleState.paused || AppLifecycleState.detached:
        _background = true;
        if (_timer == null) return;
        _timer!.cancel();
        _timer = null;
        _paused = true;
      case AppLifecycleState.resumed:
        _background = false;
        if (!_paused) return;
        _paused = false;
        _wait = firstWait;
        unawaited(_read());
      case AppLifecycleState.inactive:
        break;
    }
  }

  /// Reads the conversation as the server has it and shows it, unless a
  /// change was made here meanwhile or a send, a retry or a refresh runs
  /// (their own outcome is shown); then schedules the next read.
  Future<void> _read() async {
    final id = state.conversationId;
    if (id == null) return;
    final version = _version;
    try {
      final c = await _repo.conversation(id);
      if (!ref.mounted) return;
      if (version == _version && !state.busy && state.conversationId == id) {
        final answered = state.messages
            .where((m) => m.answering)
            .any((m) => !c.messages.any((n) => n.id == m.id && n.answering));
        state = _withRetryReason(
          state.copyWith(title: () => c.title, messages: c.messages, answerSave: state._settledSave),
        );
        if (answered) ref.invalidate(conversationListProvider);
      }
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      AppLog.info('conversation not read while the stylist answers: ${f.describe()}');
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) {
        // Deleted meanwhile (another device): nothing more to wait for.
        state = state.copyWith(status: ChatStatus.notFound, failure: () => f);
        _schedule();
        return;
      }
      // Signed out, refused for good, or a fault of this app: reading again
      // would not help. The user refreshes; a failure worth trying again is
      // read again after the next wait.
      if (f is SessionEndedFailure || f is UnexpectedErrorFailure || !f.retryable) {
        state = state.copyWith(followFailure: () => f);
      }
    }
    _schedule();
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
      _version++;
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

  /// The messages shown with [message] in place of the one with its id, or
  /// after them when it is not shown yet.
  List<ChatMessage> _placed(ChatMessage message) => state.messages.any((m) => m.id == message.id)
      ? [for (final m in state.messages) m.id == message.id ? message : m]
      : [...state.messages, message];

  /// [next], without the reason a retry was refused once the message it was
  /// for is no longer the one to retry.
  ChatState _withRetryReason(ChatState next) =>
      next.retriableId == state.retriableId ? next : next.copyWith(retryFailure: () => null);

  List<ChatMessage> _withOutfit(String messageId, AnswerOutfit outfit) => [
    for (final m in state.messages) m.id == messageId ? m.withOutfit(outfit) : m,
  ];

  /// The server answered and stored nothing (or the request never left).
  /// Every refusal below 500 is definite (AI_QUOTA_EXCEEDED, RATE_LIMITED,
  /// CONFLICT: the server checks before it stores), and so is AI_UNAVAILABLE
  /// (503: the AI is not available to this account). IDEMPOTENCY_IN_PROGRESS
  /// is not: the first attempt is still running and may still be stored.
  static bool _definitelyNotStored(ApiFailure f) => definitelyNoEffect(
    f,
    alsoDefinite: const {ApiErrorCode.aiUnavailable},
    neverDefinite: const {ApiErrorCode.idempotencyInProgress},
  );
}
