import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../format/wait_text.dart';
import '../../l10n/l10n.dart';
import '../../logging/app_log.dart';
import '../../network/api_error_code.dart';
import '../../network/api_failure.dart';
import '../../network/failure_words.dart';
import '../domain/ai_report.dart';
import '../providers.dart';

/// Where one report stands.
enum AiReportStatus {
  /// The user picks a reason and may write a note.
  editing,

  /// "Yuborish" was pressed; the choices and the note are locked.
  sending,

  /// The server has the report (new, or the one it already had): the sheet
  /// closes and the surface shows "Shikoyat yuborildi".
  sent,

  /// The reported text is gone or was replaced (NOT_FOUND): the sheet
  /// closes and the surface reloads.
  gone,
}

@immutable
class AiReportState {
  const AiReportState({this.reason, this.status = AiReportStatus.editing, this.error, this.noteError});

  /// The reason picked; none at first.
  final AiReportReason? reason;
  final AiReportStatus status;

  /// Why the last "Yuborish" failed, shown in the sheet (no network, too
  /// many reports, …); the reason and the note stay.
  final String? error;

  /// The server's refusal of the note, under the note field.
  final String? noteError;

  bool get sending => status == AiReportStatus.sending;

  /// "Yuborish" is enabled.
  bool get canSend => reason != null && status == AiReportStatus.editing;

  @override
  bool operator ==(Object other) =>
      other is AiReportState &&
      other.reason == reason &&
      other.status == status &&
      other.error == error &&
      other.noteError == noteError;

  @override
  int get hashCode => Object.hash(reason, status, error, noteError);

  @override
  String toString() => 'AiReportState(${status.name}, ${reason?.name})';
}

/// One report of [target], from the sheet: a reason, an optional note and
/// one request per "Yuborish" (a second press while it runs does nothing).
/// Every failure is caught: the sheet stays open with what the user chose
/// and says why, except NOT_FOUND, which ends the report as gone. The
/// session's end, a blocked account, maintenance and an app update are
/// shown by the app's own gates as everywhere else.
class AiReportController extends Notifier<AiReportState> {
  AiReportController(this.target);
  final AiReportTarget target;

  @override
  AiReportState build() => const AiReportState();

  /// Picks [reason] (not while sending or once done).
  void choose(AiReportReason reason) {
    if (state.status != AiReportStatus.editing) return;
    state = AiReportState(reason: reason, error: state.error, noteError: state.noteError);
  }

  /// The user typed in the note: its refusal no longer applies.
  void noteEdited() {
    if (state.noteError == null) return;
    state = AiReportState(reason: state.reason, status: state.status, error: state.error);
  }

  /// Sends the report with [note] (trimmed; empty is none).
  Future<void> send(String note) async {
    final reason = state.reason;
    if (reason == null || state.status != AiReportStatus.editing) return;
    state = AiReportState(reason: reason, status: AiReportStatus.sending);
    try {
      await ref.read(aiReportRepositoryProvider).report(target, reason: reason, note: AiReportNote.toSend(note));
      if (!ref.mounted) return;
      state = AiReportState(reason: reason, status: AiReportStatus.sent);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      // The kind and the failure only: never the note or the reported text.
      AppLog.info('ai report (${target.kind.name}) not sent: ${f.describe()}');
      if (!ref.mounted) return;
      state = _failed(reason, f);
    }
  }

  static AiReportState _failed(AiReportReason reason, ApiFailure f) {
    switch (f) {
      case ApiHttpFailure(code: ApiErrorCode.notFound):
        return AiReportState(reason: reason, status: AiReportStatus.gone);
      case ApiHttpFailure(code: ApiErrorCode.validationError || ApiErrorCode.badRequest, :final fieldErrors):
        final onNote = fieldErrors.where((e) => e.path == 'note').firstOrNull?.message;
        if (onNote != null) return AiReportState(reason: reason, noteError: onNote);
        return AiReportState(reason: reason, error: fieldErrors.firstOrNull?.message ?? f.userMessage);
      case ApiHttpFailure(code: ApiErrorCode.rateLimited):
        return AiReportState(reason: reason, error: tooManyReportsText(f.rateLimitWait));
      default:
        return AiReportState(reason: reason, error: f.userMessage);
    }
  }
}

/// "Shikoyatlar juda ko‘p yuborildi. 40 daqiqadan so‘ng qayta urinib
/// ko‘ring." for the wait the server named, "Birozdan so‘ng" without one.
String tooManyReportsText(Duration? wait) =>
    wait == null ? AppStrings.current.aiReportTooManySoon : AppStrings.current.aiReportTooMany(waitText(wait));
