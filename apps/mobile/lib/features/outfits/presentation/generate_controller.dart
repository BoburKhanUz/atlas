import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/request_outcome.dart';
import '../../../core/session/providers.dart';
import '../../../core/weather/domain/weather.dart';
import '../../../core/weather/providers.dart';
import '../data/outfits_repository.dart';
import '../data/save_check.dart';
import '../domain/outfit.dart';
import '../domain/outfit_candidate.dart';
import '../providers.dart';

enum GeneratePhase { idle, generating, ready, failed }

/// Save state of one candidate (generated candidates are not stored until
/// they are saved).
enum SaveStatus {
  none,
  saving,

  /// Stored on the server (`outfitId` is set).
  saved,

  /// The answer was lost; the app is reading the list once to find out.
  checking,

  /// It cannot be told whether the server stored it. Never re-sent
  /// automatically; the user can check again or look at Saved outfits.
  unknown,

  /// The server answered with an error: nothing was stored.
  failed,
}

@immutable
class CandidateState {
  const CandidateState({
    this.outfitId,
    this.isSaved = false,
    this.save = SaveStatus.none,
    this.feedback,
    this.sendingFeedback = false,
    this.feedbackFailed = false,
    this.failure,
    this.pending,
  });

  /// The stored outfit (a save with `isSaved: false` happens first when
  /// feedback is given on a candidate that was never saved).
  final String? outfitId;
  final bool isSaved;
  final SaveStatus save;
  final OutfitFeedback? feedback;
  final bool sendingFeedback;
  final bool feedbackFailed;
  final ApiFailure? failure;

  /// The request whose outcome is unknown (for the check).
  final PendingSave? pending;

  bool get busy => save == SaveStatus.saving || save == SaveStatus.checking || sendingFeedback;

  CandidateState copyWith({
    String? outfitId,
    bool? isSaved,
    SaveStatus? save,
    OutfitFeedback? feedback,
    bool? sendingFeedback,
    bool? feedbackFailed,
    ApiFailure? Function()? failure,
    PendingSave? Function()? pending,
  }) => CandidateState(
    outfitId: outfitId ?? this.outfitId,
    isSaved: isSaved ?? this.isSaved,
    save: save ?? this.save,
    feedback: feedback ?? this.feedback,
    sendingFeedback: sendingFeedback ?? this.sendingFeedback,
    feedbackFailed: feedbackFailed ?? this.feedbackFailed,
    failure: failure == null ? this.failure : failure(),
    pending: pending == null ? this.pending : pending(),
  );
}

/// A POST /outfits whose answer was lost.
@immutable
class PendingSave {
  const PendingSave(this.request, this.attempt);
  final NewOutfit request;
  final Stopwatch attempt;
}

@immutable
class GenerateState {
  const GenerateState({
    this.phase = GeneratePhase.idle,
    this.occasion,
    this.result,
    this.today,
    this.failure,
    this.automatic = false,
    this.candidates = const {},
    this.reportedChoices = const {},
    this.goneChoices = const {},
  });

  final GeneratePhase phase;

  /// The chosen occasion (kept across failures); null = any.
  final String? occasion;
  final GeneratedOutfits? result;

  /// Today's outfit on Home: the latest result asked for without an
  /// occasion (automatically, or by the user).
  final GeneratedOutfits? today;
  final ApiFailure? failure;

  /// The running or last request was Home's automatic one (no user asked).
  final bool automatic;

  /// By `tempId`.
  final Map<String, CandidateState> candidates;

  /// The stylist's choices (by pick id) the user reported: their card shows
  /// "Shikoyat yuborildi". Kept here only: the choice is not read again
  /// once done, and reporting it again gives back the same report.
  final Set<String> reportedChoices;

  /// The choices (by pick id) a report found gone (a day old): their card
  /// offers no report any more.
  final Set<String> goneChoices;

  CandidateState candidate(String tempId) => candidates[tempId] ?? const CandidateState();

  GenerateState copyWith({
    GeneratePhase? phase,
    String? Function()? occasion,
    GeneratedOutfits? Function()? result,
    GeneratedOutfits? Function()? today,
    ApiFailure? Function()? failure,
    bool? automatic,
    Map<String, CandidateState>? candidates,
    Set<String>? reportedChoices,
    Set<String>? goneChoices,
  }) => GenerateState(
    phase: phase ?? this.phase,
    occasion: occasion == null ? this.occasion : occasion(),
    result: result == null ? this.result : result(),
    today: today == null ? this.today : today(),
    failure: failure == null ? this.failure : failure(),
    automatic: automatic ?? this.automatic,
    candidates: candidates ?? this.candidates,
    reportedChoices: reportedChoices ?? this.reportedChoices,
    goneChoices: goneChoices ?? this.goneChoices,
  );
}

/// Reading one stylist's choice: its timer, stopped when the outfits it is
/// for are no longer shown, and the time it gives up at.
class _PickPoll {
  _PickPoll(this.deadline);
  final DateTime deadline;
  Timer? timer;
  bool stopped = false;

  void stop() {
    stopped = true;
    timer?.cancel();
  }
}

/// Generation and the actions on its candidates. The backend makes the
/// candidates; nothing is scored here. Generation, save and feedback are
/// never retried automatically, and each tap is one request at most.
///
/// After a generation the stylist's choice among its outfits is read
/// (`pickId`): from a second after the answer, each wait twice the last up
/// to 8 s, until a minute has passed (by [outfitPickClockProvider], reads
/// included). It stops when the choice is here, when none will come, when
/// those outfits are no longer shown (another generation replaced them, the
/// user changed) and when the app leaves the screen; an ended choice is not
/// read again.
class GenerateController extends Notifier<GenerateState> {
  static const _pickFirstWait = Duration(seconds: 1);
  static const _pickLongestWait = Duration(seconds: 8);
  static const _pickGiveUpAfter = Duration(minutes: 1);

  OutfitsRepository get _repo => ref.read(outfitsRepositoryProvider);

  /// The latest request; an older one's answer is dropped (a user's request
  /// replaces Home's automatic one that is still running).
  int _request = 0;

  /// The wardrobe size when today's outfit was last asked for automatically
  /// (null: not yet in this run of the app).
  int? _todayAskedAt;

  /// The choices being read, by pick id.
  final _polls = <String, _PickPoll>{};

  /// The choices whose reading ended (chosen, none, gone, given up, the app
  /// left the screen): never read again.
  final _ended = <String>{};

  /// Ends the reads when the app leaves the screen; only while one runs.
  AppLifecycleListener? _lifecycle;

  @override
  GenerateState build() {
    ref.watch(authStateProvider.select((s) => s.user?.id));
    // Also before every rebuild (the user changed).
    ref.onDispose(_stopPolls);
    // After the maintenance mode nothing here is thrown away: what the user
    // has (today's outfit, candidates, their marks) may have cost AI calls
    // (a user's request asks for the stylist's choice). Only an automatic
    // request for today's outfit that met the mode may run again.
    ref.listen(userDataReloadsProvider, (_, _) => _afterMaintenance());
    _request++;
    _todayAskedAt = null;
    return const GenerateState();
  }

  void _afterMaintenance() {
    if (state.today == null && state.phase != GeneratePhase.generating) _todayAskedAt = null;
  }

  bool get _userRequestRunning => state.phase == GeneratePhase.generating && !state.automatic;

  void chooseOccasion(String? occasion) {
    if (_userRequestRunning) return;
    state = state.copyWith(occasion: () => occasion);
  }

  /// Generate (also "Boshqa variant": always a new seed). A user's request
  /// may ask for the location (the system prompt at most once per session)
  /// and replaces an automatic one still running; an automatic one
  /// ([interactive] false: today's outfit on Home) has no occasion, uses
  /// only what is already known about the weather, and is sent as
  /// automatic: the server answers with the engine's outfits, asks the
  /// stylist for no choice and takes nothing of the day's limit (owner
  /// decision 2026-12-19).
  Future<void> generate({bool interactive = true}) async {
    if (_userRequestRunning || (!interactive && state.phase == GeneratePhase.generating)) return;
    final request = ++_request;
    state = state.copyWith(phase: GeneratePhase.generating, failure: () => null, automatic: !interactive);
    final weather = ref.read(weatherControllerProvider.notifier);
    if (interactive && weather.freshWeather == null) await weather.locate();
    if (!ref.mounted || request != _request) return;
    final current = weather.freshWeather;
    final occasion = interactive ? state.occasion : null;
    try {
      final result = await _repo.generate(
        occasion: occasion,
        weather: current == null ? null : weatherFieldsOf(current),
        location: weather.location, // sent only when there is no weather object
        seed: ref.read(outfitSeedProvider)(),
        automatic: !interactive,
      );
      if (!ref.mounted || request != _request) return;
      state = state.copyWith(
        phase: GeneratePhase.ready,
        result: () => result,
        today: occasion == null ? () => result : null,
        candidates: const {},
      );
      _followPicks();
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || request != _request) return;
      AppLog.info('outfits not generated: ${f.describe()}');
      if (f is SessionEndedFailure) {
        state = const GenerateState(); // sign-in follows
        _stopPolls();
        return;
      }
      // An automatic request's failure is told on Home's card only: the
      // Outfits screen shows no error for a request the user never made.
      state = state.copyWith(phase: interactive ? GeneratePhase.failed : GeneratePhase.idle, failure: () => f);
    }
  }

  /// Today's outfit on Home, asked for without the user: once per run of
  /// the app, when the wardrobe has [wardrobeCount] clothes. Asked again
  /// only when no outfit could be made from fewer clothes than there are
  /// now (an automatic request never costs an AI call). It waits for the weather Home
  /// is loading, never asks for the location, and gives way to the user's
  /// own requests.
  Future<void> requestTodaysOutfit({required int wardrobeCount}) async {
    if (wardrobeCount == 0 || state.phase == GeneratePhase.generating) return;
    final asked = _todayAskedAt;
    if (asked != null) {
      final nothingMade = state.today != null && state.today!.outfits.isEmpty;
      if (!nothingMade || wardrobeCount <= asked) return;
    } else if (state.today != null) {
      return; // the user already asked for one
    }
    _todayAskedAt = wardrobeCount;
    final request = _request;
    // Joins Home's own weather refresh (never a prompt; it keeps its errors).
    await ref.read(weatherControllerProvider.notifier).refreshIfStale();
    // The user asked meanwhile, or signed out.
    if (!ref.mounted || request != _request || state.phase == GeneratePhase.generating) return;
    await generate(interactive: false);
  }

  void _stopPolls() {
    for (final poll in _polls.values) {
      poll.stop();
    }
    _polls.clear();
    _ended.clear();
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  DateTime _now() => ref.read(outfitPickClockProvider)();

  /// Ends reading the choice [id] for good ([why] is logged: reason words
  /// and the state only, never the text).
  void _endPick(String id, [String? why]) {
    _polls.remove(id)?.stop();
    _ended.add(id);
    if (why != null) AppLog.info('outfit pick $id: $why');
    if (_polls.isEmpty) {
      _lifecycle?.dispose();
      _lifecycle = null;
    }
  }

  /// Reads the choices of the outfits shown (the Outfits screen's and
  /// Home's), and stops reading those no longer shown.
  void _followPicks() {
    final shown = {?state.result?.pickId, ?state.today?.pickId};
    for (final id in [..._polls.keys]) {
      if (!shown.contains(id)) _endPick(id);
    }
    for (final id in shown) {
      if (_polls.containsKey(id) || _ended.contains(id)) continue;
      final poll = _polls[id] = _PickPoll(_now().add(_pickGiveUpAfter));
      _lifecycle ??= AppLifecycleListener(onStateChange: _lifecycleChanged);
      _readPick(id, poll, _pickFirstWait);
    }
  }

  void _lifecycleChanged(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed || s == AppLifecycleState.inactive) return;
    // A choice that arrives after the user left is not shown (B12-2).
    for (final id in [..._polls.keys]) {
      _endPick(id, 'not read further: the app left the screen');
    }
  }

  /// Reads the choice [id] after [wait], unless that would pass the poll's
  /// deadline.
  void _readPick(String id, _PickPoll poll, Duration wait) {
    if (_now().add(wait).isAfter(poll.deadline)) {
      _endPick(id, 'still pending after a minute; not read further');
      return;
    }
    poll.timer = Timer(wait, () async {
      final next = wait * 2 > _pickLongestWait ? _pickLongestWait : wait * 2;
      OutfitPick pick;
      try {
        pick = await _repo.pick(id);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        if (!ref.mounted || poll.stopped) return;
        // Gone (404: a day old, or not this user's), signed out, refused for
        // good, or a fault of this app: nothing more will come. A failure
        // worth trying again is read again while time is left.
        if (f is SessionEndedFailure || f is UnexpectedErrorFailure || !f.retryable) {
          _endPick(id, 'not read: ${f.describe()}');
          return;
        }
        AppLog.info('outfit pick $id not read, reading again: ${f.describe()}');
        _readPick(id, poll, next);
        return;
      }
      if (!ref.mounted || poll.stopped) return;
      switch (pick) {
        case OutfitPick(state: OutfitPickState.pending):
          _readPick(id, poll, next);
        case OutfitPick(state: OutfitPickState.done, :final tempId?):
          _endPick(id);
          // An outfit stored, being stored, or perhaps stored keeps the text
          // it was stored with; the label still shows.
          final c = state.candidate(tempId);
          final keepText = c.outfitId != null || c.busy || c.pending != null || c.save == SaveStatus.unknown;
          GeneratedOutfits? chosen(GeneratedOutfits? g) =>
              g != null && g.pickId == id ? g.withChoice(tempId, pick.explanation, keepText: keepText) : g;
          state = state.copyWith(result: () => chosen(state.result), today: () => chosen(state.today));
        case OutfitPick(state: OutfitPickState.done):
          _endPick(id, 'done without an outfit; nothing shown');
        case OutfitPick(state: OutfitPickState.none):
          _endPick(id);
      }
    });
  }

  /// The user reported the stylist's choice [pickId]: its card shows the
  /// mark from now on.
  void choiceReported(String pickId) {
    if (state.reportedChoices.contains(pickId)) return;
    state = state.copyWith(reportedChoices: {...state.reportedChoices, pickId});
  }

  /// A report found the choice [pickId] gone (NOT_FOUND: a day old): its
  /// card drops the button; the outfits stay as they are.
  void choiceGone(String pickId) {
    if (state.goneChoices.contains(pickId)) return;
    state = state.copyWith(goneChoices: {...state.goneChoices, pickId});
  }

  OutfitCandidate? _find(String tempId) => state.result?.outfits.where((o) => o.tempId == tempId).firstOrNull;

  void _put(String tempId, CandidateState c) {
    if (!ref.mounted) return;
    state = state.copyWith(candidates: {...state.candidates, tempId: c});
  }

  /// "Saqlash": one POST (or, for a candidate already stored by feedback,
  /// one PATCH `isSaved: true`).
  Future<void> save(String tempId) async {
    final candidate = _find(tempId);
    final c = state.candidate(tempId);
    if (candidate == null || c.busy || c.isSaved || c.save == SaveStatus.unknown) return;
    final id = c.outfitId;
    if (id != null) {
      _put(tempId, c.copyWith(save: SaveStatus.saving, failure: () => null));
      try {
        await _repo.setSaved(id, saved: true);
        _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.saved, isSaved: true));
        ref.invalidate(outfitListProvider);
      } catch (error, stack) {
        final f = failureOf(error, stack);
        _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.failed, failure: () => f));
      }
      return;
    }
    await _store(tempId, candidate, isSaved: true);
  }

  /// A second, explicit save after an unknown outcome: a NEW action that may
  /// create another record (the UI says so).
  Future<void> saveAgain(String tempId) async {
    final candidate = _find(tempId);
    final c = state.candidate(tempId);
    if (candidate == null || c.busy || c.save != SaveStatus.unknown) return;
    _put(tempId, const CandidateState());
    await _store(tempId, candidate, isSaved: c.pending?.request.isSaved ?? true);
  }

  /// Like / dislike. A candidate that is not stored yet is stored first
  /// (`isSaved: false`); feedback is sent only with a stored outfit id.
  Future<void> feedback(String tempId, OutfitFeedback kind) async {
    final candidate = _find(tempId);
    var c = state.candidate(tempId);
    if (candidate == null || c.busy || c.save == SaveStatus.unknown) return;
    if (c.outfitId == null) {
      final stored = await _store(tempId, candidate, isSaved: false);
      if (!stored) return;
      c = state.candidate(tempId);
    }
    final id = c.outfitId!;
    _put(tempId, c.copyWith(sendingFeedback: true, feedbackFailed: false, failure: () => null));
    try {
      await _repo.feedback(id, kind);
      _put(tempId, state.candidate(tempId).copyWith(sendingFeedback: false, feedback: kind));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('feedback not sent: ${f.describe()}');
      _put(tempId, state.candidate(tempId).copyWith(sendingFeedback: false, feedbackFailed: true, failure: () => f));
    }
  }

  /// "Qayta tekshirish" for an unknown save: reads the list again.
  Future<void> recheck(String tempId) async {
    final c = state.candidate(tempId);
    final pending = c.pending;
    if (c.save != SaveStatus.unknown || pending == null) return;
    await _check(tempId, pending);
  }

  /// One POST /outfits. True when the outfit is (confirmed) stored.
  Future<bool> _store(String tempId, OutfitCandidate candidate, {required bool isSaved}) async {
    final request = newOutfitOf(
      candidate,
      occasion: state.result?.occasion,
      weatherUsed: state.result?.weatherUsed,
      isSaved: isSaved,
      pickId: state.result?.pickId,
    );
    _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.saving, failure: () => null));
    final attempt = Stopwatch()..start();
    try {
      final id = await _repo.save(request);
      _stored(tempId, id, isSaved: isSaved);
      return true;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('outfit save: ${f.describe()}');
      if (_definitelyNotStored(f)) {
        _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.failed, failure: () => f));
        return false;
      }
      // The server may have stored it: never claim failure, never re-send.
      return _check(tempId, PendingSave(request, attempt));
    }
  }

  void _stored(String tempId, String id, {required bool isSaved}) {
    _put(
      tempId,
      state
          .candidate(tempId)
          .copyWith(
            outfitId: id,
            isSaved: isSaved,
            save: isSaved ? SaveStatus.saved : SaveStatus.none,
            pending: () => null,
            failure: () => null,
          ),
    );
    ref.invalidate(outfitListProvider);
  }

  Future<bool> _check(String tempId, PendingSave pending) async {
    _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.checking, pending: () => pending));
    String? id;
    try {
      final list = await _repo.list(savedOnly: pending.request.isSaved ?? false);
      id = SaveCheck.confirmedId(
        sent: pending.request,
        outfits: list.outfits,
        serverNow: list.serverDate,
        sinceAttempt: pending.attempt.elapsed,
        knownIds: {for (final c in state.candidates.values) ?c.outfitId},
      );
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('save check failed: ${f.describe()}');
    }
    if (!ref.mounted) return false;
    if (id == null) {
      _put(tempId, state.candidate(tempId).copyWith(save: SaveStatus.unknown));
      return false;
    }
    _stored(tempId, id, isSaved: pending.request.isSaved ?? false);
    return true;
  }

  /// The server answered and stored nothing (or the request never left).
  static bool _definitelyNotStored(ApiFailure f) => definitelyNoEffect(f);
}
