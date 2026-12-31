import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/media/garment_photo.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/foreground_poll.dart';
import '../../../core/session/providers.dart';
import '../domain/wardrobe_upload.dart';
import '../providers.dart';

@immutable
class UploadsState {
  const UploadsState({this.uploads = const [], this.notice, this.working = const {}});

  /// The photos the server accepted that are not items yet and that the
  /// wardrobe shows: analysing or failed, newest first.
  final List<WardrobeUpload> uploads;

  /// A photo whose analysis found no garment (owner decision 2,
  /// docs/plan/B12.md): the upload is removed and the wardrobe says so once,
  /// until the notice is closed. Null when there is nothing to say.
  final RejectReason? notice;

  /// Uploads whose "Qayta urinish" or delete is running.
  final Set<String> working;

  bool get analysing => uploads.any((u) => u.state == UploadState.analysing);

  UploadsState copyWith({List<WardrobeUpload>? uploads, RejectReason? Function()? notice, Set<String>? working}) =>
      UploadsState(
        uploads: uploads ?? this.uploads,
        notice: notice != null ? notice() : this.notice,
        working: working ?? this.working,
      );
}

/// The user's uploads that are not items yet (docs/plan/B12.md). While one
/// is analysing, the list is read again after growing waits; an upload that
/// leaves the list is read as its item and put in the wardrobe; one found to
/// be no garment is removed with a notice; a failed one waits for
/// "Qayta urinish". Rebuilt per signed-in user.
class UploadsController extends Notifier<UploadsState> {
  /// The waits between reads while an upload is analysing: doubling from the
  /// first to the last, then the last.
  static const firstWait = Duration(seconds: 2);
  static const lastWait = Duration(seconds: 30);

  /// The reads while an upload is analysing; none while the app is not in
  /// front (a worker that is down must not keep a phone in a pocket busy).
  late final _poll = ForegroundPoll(first: firstWait, last: lastWait, read: () => unawaited(_read()));

  /// Counts the changes made here (an accepted upload, a retry, a delete): a
  /// read that started before the latest one is not applied.
  int _version = 0;

  /// Uploads already read as items, or being read (each only once).
  final _done = <String>{};

  /// No-garment uploads whose notice was given (a failed delete never gives
  /// it again in this run).
  final _noticed = <String>{};

  @override
  UploadsState build() {
    final userId = ref.watch(authStateProvider.select((s) => s.user?.id));
    ref.watch(userDataReloadsProvider); // read again after the maintenance mode
    // A new user (or a reload) starts afresh; a read of the earlier one is
    // not applied (its ref is no longer mounted).
    _poll.stop();
    _version++;
    _done.clear();
    _noticed.clear();
    ref.onDispose(_poll.stop);
    if (userId != null) Future.microtask(_read);
    return const UploadsState();
  }

  /// Reads the list now (pull-to-refresh, an expired picture, a cancelled
  /// upload that may have reached the server).
  Future<void> refresh() => _read();

  /// An upload the server accepted (POST /wardrobe/items), in its state now.
  void accepted(WardrobeUpload upload) {
    _version++;
    _take(upload);
    _poll.restart();
    _schedule();
  }

  /// "Qayta urinish" on a failed upload: its analysis starts again (and
  /// takes a unit of the day's quota). Returns the failure to show, or null.
  Future<ApiFailure?> retry(String id) => _work(id, () async {
    final WardrobeUpload next;
    try {
      next = await ref.read(wardrobeRepositoryProvider).retryUpload(id);
    } on ApiHttpFailure catch (f) {
      // CONFLICT: an earlier retry whose answer was lost already started
      // it. NOT_FOUND: it became an item, or was deleted, meanwhile (on
      // another device). Either way the list says what it is now.
      if (f.code != ApiErrorCode.conflict && f.code != ApiErrorCode.notFound) rethrow;
      if (ref.mounted) unawaited(_read());
      return;
    }
    if (ref.mounted) accepted(next);
  });

  /// Removes an upload (analysing or failed): it never becomes an item.
  Future<ApiFailure?> delete(String id) => _work(id, () async {
    try {
      await ref.read(wardrobeRepositoryProvider).delete(id);
    } on ApiHttpFailure catch (f) {
      if (f.code != ApiErrorCode.notFound) rethrow; // already gone
    }
    if (!ref.mounted) return;
    _version++;
    state = state.copyWith(
      uploads: [
        for (final u in state.uploads)
          if (u.id != id) u,
      ],
    );
    _schedule(); // no more reads when nothing else is analysing
  });

  /// The no-garment notice was read.
  void dismissNotice() => state = state.copyWith(notice: () => null);

  Future<ApiFailure?> _work(String id, Future<void> Function() action) async {
    if (state.working.contains(id)) return null;
    state = state.copyWith(working: {...state.working, id});
    try {
      await action();
      return null;
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('upload action failed: ${f.describe()}');
      return f;
    } finally {
      if (ref.mounted) state = state.copyWith(working: {...state.working}..remove(id));
    }
  }

  Future<void> _read() async {
    _poll.cancel(); // this read replaces the one due; it schedules the next
    final version = _version;
    try {
      final listed = await ref.read(wardrobeRepositoryProvider).uploads();
      if (!ref.mounted) return;
      if (version != _version) return; // a newer change scheduled its own read
      final ids = {for (final u in listed) u.id};
      // An upload shown as analysing that is no longer listed is its item now.
      for (final u in state.uploads) {
        if (u.state == UploadState.analysing && !ids.contains(u.id)) unawaited(_itemOf(u.id));
      }
      state = state.copyWith(uploads: const []);
      // Oldest first, so that uploads made at the same moment keep the
      // server's order.
      for (final u in listed.reversed) {
        _take(u);
      }
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted || version != _version) return;
      AppLog.info('uploads not read: ${f.describe()}');
    }
    _schedule();
  }

  /// Puts [upload] in its place: shown (analysing, failed, newest first),
  /// read as its item (done) or removed with the notice (rejected).
  void _take(WardrobeUpload upload) {
    final others = [
      for (final u in state.uploads)
        if (u.id != upload.id) u,
    ];
    switch (upload.state) {
      case UploadState.analysing || UploadState.failed:
        // Newest first: before the first one that is not newer.
        final at = others.indexWhere((u) => !u.createdAt.isAfter(upload.createdAt));
        state = state.copyWith(uploads: [...others]..insert(at < 0 ? others.length : at, upload));
      case UploadState.done:
        state = state.copyWith(uploads: others);
        unawaited(_itemOf(upload.id));
      case UploadState.rejected:
        state = state.copyWith(uploads: others);
        unawaited(_rejected(upload));
    }
  }

  /// While an upload is analysing, the next read (the poll pauses while the
  /// app is not in front); otherwise none, and the next starts from the
  /// first wait.
  void _schedule() {
    if (!state.analysing) {
      _poll.stop();
      return;
    }
    _poll.next();
  }

  /// Reads the item upload [id] became and puts it in the wardrobe.
  Future<void> _itemOf(String id) async {
    if (!_done.add(id)) return;
    try {
      final item = await ref.read(wardrobeRepositoryProvider).get(id);
      if (ref.mounted) ref.read(wardrobeListProvider.notifier).insert(item);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      if (!ref.mounted) return;
      if (f is ApiHttpFailure && f.code == ApiErrorCode.notFound) return; // deleted meanwhile
      AppLog.info('analysed item not read: ${f.describe()}');
      unawaited(ref.read(wardrobeListProvider.notifier).refresh());
    }
  }

  Future<void> _rejected(WardrobeUpload upload) async {
    if (!_noticed.add(upload.id)) return;
    state = state.copyWith(notice: () => rejectionOf(upload.reason));
    try {
      await ref.read(wardrobeRepositoryProvider).delete(upload.id);
    } catch (error, stack) {
      // The server removes it after a week anyway.
      AppLog.info('rejected upload not deleted: ${failureOf(error, stack).describe()}');
    }
  }

  /// The notice for an upload the analysis found no garment in.
  static RejectReason rejectionOf(UploadReason? reason) => switch (reason) {
    UploadReason.multipleGarments => RejectReason.multipleGarments,
    UploadReason.unclear => RejectReason.unclearPhoto,
    UploadReason.imageRejected => RejectReason.imageRejected,
    UploadReason.noGarment || UploadReason.aiUnavailable || null => RejectReason.notAGarment,
  };
}
