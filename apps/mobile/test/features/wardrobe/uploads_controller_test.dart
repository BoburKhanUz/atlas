import 'dart:async';

import 'package:atlas_mobile/core/media/garment_rejection.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_item.dart';
import 'package:atlas_mobile/features/wardrobe/domain/wardrobe_upload.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_controller.dart' show RejectReason;
import 'package:atlas_mobile/features/wardrobe/presentation/uploads_controller.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_messages.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'wardrobe_fixtures.dart';

JsonReply listed(List<Map<String, Object?>> uploads) => JsonReply(200, {'uploads': uploads, 'hasMore': false});

final analysing = acceptedUploadJson('new-1');

/// The wardrobe's uploads on a fake backend, in the widget tester's fake
/// time: [wait] moves the clock, so the waits between reads are exact.
class Uploads {
  Uploads(this.tester) {
    container = ProviderContainer(overrides: appOverrides(h));
  }

  final WidgetTester tester;
  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer container;
  var _ended = false;

  UploadsController get c => container.read(uploadsProvider.notifier);
  UploadsState get state => container.read(uploadsProvider);
  List<String> get shown => state.uploads.map((u) => u.id).toList();
  List<String> get items => container.read(wardrobeListProvider).items.map((i) => i.id).toList();
  int get reads => h.backend.calls(P.uploads);

  /// Signed in, with the wardrobe watching its uploads (the first read).
  Future<void> start() async {
    unawaited(h.session.restore());
    await flush();
    container.listen(uploadsProvider, (_, _) {});
    container.listen(wardrobeListProvider, (_, _) {});
    await flush();
  }

  /// Lets the pending requests and their answers run. The clock does not
  /// move, but zero-length timers (Dio's) fire.
  Future<void> flush() async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(Duration.zero);
    }
  }

  /// Waits for [f] without moving the clock (its requests need [flush]).
  Future<T> done<T>(Future<T> f) async {
    var finished = false;
    late T value;
    Object? error;
    unawaited(
      f.then(
        (v) {
          value = v;
          finished = true;
        },
        onError: (Object e) {
          error = e;
          finished = true;
        },
      ),
    );
    for (var i = 0; i < 50 && !finished; i++) {
      await tester.pump(Duration.zero);
    }
    if (!finished) fail('did not finish without the clock moving');
    if (error case final e?) throw e;
    return value;
  }

  Future<void> wait(Duration d) async {
    await tester.pump(d);
    await flush();
  }

  /// The app accepted [json] (the 202's upload).
  Future<void> accept([Map<String, Object?>? json]) async {
    c.accepted(uploadOf(json ?? analysing));
    await flush();
  }

  /// Disposes the providers: the test checks that no timer is left after
  /// the tree goes, which runs before tear-downs.
  void end() {
    if (_ended) return;
    _ended = true;
    container.dispose();
  }
}

/// The upload [json] describes, as the app reads it.
WardrobeUpload uploadOf(Map<String, Object?> json) => WardrobeUpload(
  id: json['id']! as String,
  state: UploadState.values.byName(json['state']! as String),
  reason: switch (json['reason']) {
    'ai_unavailable' => UploadReason.aiUnavailable,
    'no_garment' => UploadReason.noGarment,
    null => null,
    final r => throw ArgumentError('no reason $r in these tests'),
  },
  message: json['message'] as String?,
  image: ItemImage(
    id: 'img-${json['id']}',
    url: 'http://api.test/api/v1/media/${json['id']}/display.webp?exp=1&sig=a',
    thumbnailUrl: null,
    urlExpiresAt: DateTime.utc(2099),
    isPrimary: true,
    width: 800,
    height: 1000,
  ),
  createdAt: DateTime.parse(json['createdAt']! as String),
);

void main() {
  testWidgets('waits 2, 4, 8, 16, 30, 30 s between reads while analysing; then reads the item and stops', (
    tester,
  ) async {
    final u = Uploads(tester);
    await u.start();
    expect(u.reads, 1, reason: 'read when the wardrobe opened');
    u.h.backend.script(P.uploads, [
      for (var i = 0; i < 5; i++) listed([analysing]),
      listed(const []),
    ]);
    u.h.backend.script('${P.wardrobe}/new-1', [
      JsonReply(200, {'item': itemJson('new-1')}),
    ]);
    await u.accept();
    expect(u.shown, ['new-1']);
    expect(u.state.analysing, isTrue);
    for (final (n, s) in [(2, 2), (3, 4), (4, 8), (5, 16), (6, 30), (7, 30)]) {
      await u.wait(Duration(seconds: s) - const Duration(milliseconds: 1));
      expect(u.reads, n - 1, reason: 'read $n not before ${s}s');
      await u.wait(const Duration(milliseconds: 1));
      expect(u.reads, n, reason: 'read $n after ${s}s');
    }
    expect(u.shown, isEmpty);
    expect(u.items, contains('new-1'));
    expect(u.h.backend.to('${P.wardrobe}/new-1').single.method, 'GET');
    await u.wait(const Duration(minutes: 5));
    expect(u.reads, 7, reason: 'nothing analysing: no more reads');
    u.end();
  });

  testWidgets('a replayed upload that is already its item is read at once, without a wait', (tester) async {
    final u = Uploads(tester);
    await u.start();
    u.h.backend.script('${P.wardrobe}/new-1', [
      JsonReply(200, {'item': itemJson('new-1')}),
    ]);
    await u.accept(acceptedUploadJson('new-1', state: 'done'));
    expect(u.items, contains('new-1'));
    expect(u.shown, isEmpty);
    await u.wait(const Duration(minutes: 1));
    expect(u.reads, 1, reason: 'only the read on opening');
    u.end();
  });

  testWidgets('an item that was deleted meanwhile (404) is not shown; another failure reloads the wardrobe', (
    tester,
  ) async {
    final u = Uploads(tester);
    await u.start();
    u.h.backend.script(P.uploads, [listed(const [])]);
    u.h.backend.script('${P.wardrobe}/new-1', [JsonReply(404, errorBody('NOT_FOUND'))]);
    u.h.backend.script('${P.wardrobe}/new-2', [JsonReply(500, errorBody('INTERNAL'))]);
    await u.accept();
    await u.accept(acceptedUploadJson('new-2'));
    final lists = u.h.backend.to(P.wardrobe).length;
    await u.wait(UploadsController.firstWait);
    expect(u.items, isNot(contains('new-1')));
    expect(u.h.backend.to(P.wardrobe).length, lists + 1, reason: 'new-2 is read with the whole list');
    u.end();
  });

  testWidgets('a failed analysis stays with the server\'s text (or the app\'s own), and no more reads', (tester) async {
    final u = Uploads(tester);
    await u.start();
    const text = 'Kiyimni hozir tahlil qilib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.';
    u.h.backend.script(P.uploads, [
      listed([
        acceptedUploadJson('new-1', state: 'failed', reason: 'ai_unavailable', message: text),
        acceptedUploadJson('new-2', state: 'failed', reason: 'ai_unavailable'),
      ]),
    ]);
    await u.accept();
    await u.wait(UploadsController.firstWait);
    expect(u.state.uploads.map((x) => (x.id, x.state, x.message)), [
      ('new-1', UploadState.failed, text),
      ('new-2', UploadState.failed, null),
    ]);
    expect(u.state.analysing, isFalse);
    expect(WardrobeMessages.analysisFailed, isNot(isEmpty), reason: 'the tile\'s text when the server sent none');
    final reads = u.reads;
    await u.wait(const Duration(minutes: 5));
    expect(u.reads, reads, reason: 'a failed upload waits for "Qayta urinish"');
    u.end();
  });

  group('"Qayta urinish"', () {
    Future<Uploads> failed(WidgetTester tester) async {
      final u = Uploads(tester);
      await u.start();
      u.h.backend.script(P.uploads, [
        listed([acceptedUploadJson('new-1', state: 'failed', reason: 'ai_unavailable')]),
      ]);
      await u.done(u.c.refresh());
      await u.flush();
      expect(u.state.uploads.single.state, UploadState.failed);
      return u;
    }

    testWidgets('analyses it again (no second upload) and follows it to the item', (tester) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [
        JsonReply(202, {'upload': analysing}),
      ]);
      u.h.backend.script(P.uploads, [listed(const [])]);
      u.h.backend.script('${P.wardrobe}/new-1', [
        JsonReply(200, {'item': itemJson('new-1')}),
      ]);
      final f = await u.done(u.c.retry('new-1'));
      expect(f, isNull);
      expect(u.state.uploads.single.state, UploadState.analysing);
      await u.wait(UploadsController.firstWait);
      expect(u.items, contains('new-1'));
      expect(u.h.backend.to(P.retryUpload('new-1')).single.method, 'POST');
      expect(u.h.backend.to(P.wardrobe).where((r) => r.method == 'POST'), isEmpty);
      u.end();
    });

    testWidgets('marks the upload as working while it runs; a second tap sends nothing', (tester) async {
      final u = await failed(tester);
      final gate = Gate();
      u.h.backend.gates[P.retryUpload('new-1')] = gate;
      u.h.backend.script(P.retryUpload('new-1'), [
        JsonReply(202, {'upload': analysing}),
      ]);
      final first = u.c.retry('new-1');
      await u.flush();
      expect(u.state.working, {'new-1'});
      expect(await u.done(u.c.retry('new-1')), isNull);
      gate.open();
      await u.done(first);
      expect(u.state.working, isEmpty);
      expect(u.h.backend.calls(P.retryUpload('new-1')), 1);
      u.end();
    });

    testWidgets('refused as already started (CONFLICT: an earlier answer was lost): read again', (tester) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [JsonReply(409, errorBody('CONFLICT'))]);
      u.h.backend.script(P.uploads, [
        listed([analysing]),
      ]);
      final reads = u.reads;
      expect(await u.done(u.c.retry('new-1')), isNull, reason: 'not a failure to show');
      await u.flush();
      expect(u.reads, reads + 1);
      expect(u.state.uploads.single.state, UploadState.analysing);
      u.end();
    });

    testWidgets('refused as gone (NOT_FOUND: an item now, or deleted on another device): read again, no dead tile', (
      tester,
    ) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [JsonReply(404, errorBody('NOT_FOUND'))]);
      u.h.backend.script(P.uploads, [listed(const [])]);
      final reads = u.reads;
      expect(await u.done(u.c.retry('new-1')), isNull, reason: 'not a failure to show');
      await u.flush();
      expect(u.reads, reads + 1);
      expect(u.state.uploads, isEmpty);
      u.end();
    });

    testWidgets('fails on the network: the failure to show; the upload stays failed; the next one works', (
      tester,
    ) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [
        TransportFailure(DioExceptionType.connectionError),
        JsonReply(202, {'upload': analysing}),
      ]);
      final f = await u.done(u.c.retry('new-1'));
      expect(f, isA<ApiUnreachableFailure>());
      expect(u.state.uploads.single.state, UploadState.failed);
      expect(u.state.working, isEmpty);
      expect(await u.done(u.c.retry('new-1')), isNull);
      expect(u.state.uploads.single.state, UploadState.analysing);
      u.end();
    });

    testWidgets('at the day\'s analysis limit: the daily-limit text', (tester) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [
        JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'), headers: {'Retry-After': '3600'}),
      ]);
      final f = await u.done(u.c.retry('new-1'));
      expect(f, isA<ApiHttpFailure>().having((x) => x.code, 'code', ApiErrorCode.aiQuotaExceeded));
      expect(WardrobeMessages.uploadFailed(f), garmentRejection(RejectReason.aiQuota));
      expect(u.state.uploads.single.state, UploadState.failed);
      u.end();
    });

    testWidgets('with ten photos already being analysed: says so, not "too many attempts"', (tester) async {
      final u = await failed(tester);
      u.h.backend.script(P.retryUpload('new-1'), [
        JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': '30'}),
      ]);
      final f = await u.done(u.c.retry('new-1'));
      expect(f, isA<ApiHttpFailure>().having((x) => x.code, 'code', ApiErrorCode.rateLimited));
      expect(
        WardrobeMessages.uploadFailed(f),
        'Oldingi rasmlaringiz hali tahlil qilinmoqda. Ulardan biri tugagach, yana urinib ko‘ring.',
      );
      expect(u.state.uploads.single.state, UploadState.failed);
      u.end();
    });
  });

  for (final (reason, notice) in [
    ('no_garment', RejectReason.notAGarment),
    ('multiple_garments', RejectReason.multipleGarments),
    ('unclear', RejectReason.unclearPhoto),
    ('image_rejected', RejectReason.imageRejected),
    ('a_new_reason', RejectReason.notAGarment),
  ]) {
    testWidgets('not one garment ($reason): removed, deleted on the server once, the notice once', (tester) async {
      final u = Uploads(tester);
      await u.start();
      final rejected = acceptedUploadJson('new-1', state: 'rejected', reason: reason, message: 'Rasm kiyim emas.');
      u.h.backend.script(P.uploads, [
        listed([rejected]),
      ]);
      u.h.backend.script('${P.wardrobe}/new-1', [
        JsonReply(200, {'ok': true}),
      ]);
      await u.accept();
      await u.wait(UploadsController.firstWait);
      expect(u.shown, isEmpty);
      expect(u.state.notice, notice);
      expect(u.h.backend.to('${P.wardrobe}/new-1').single.method, 'DELETE');
      u.c.dismissNotice();
      expect(u.state.notice, isNull);
      await u.done(u.c.refresh()); // still listed (the delete was not seen yet)
      await u.flush();
      expect(u.state.notice, isNull, reason: 'told once');
      expect(u.h.backend.calls('${P.wardrobe}/new-1'), 1, reason: 'deleted once');
      u.end();
    });
  }

  testWidgets('a rejected upload that cannot be deleted now still gives the notice (the server removes it later)', (
    tester,
  ) async {
    final u = Uploads(tester);
    await u.start();
    u.h.backend.script(P.uploads, [
      listed([acceptedUploadJson('new-1', state: 'rejected', reason: 'no_garment')]),
    ]);
    u.h.backend.script('${P.wardrobe}/new-1', [TransportFailure(DioExceptionType.connectionError)]);
    await u.done(u.c.refresh());
    await u.flush();
    expect(u.state.notice, RejectReason.notAGarment);
    expect(u.shown, isEmpty);
    u.end();
  });

  group('delete', () {
    testWidgets('an analysing upload: DELETE, removed, the reads stop', (tester) async {
      final u = Uploads(tester);
      await u.start();
      u.h.backend.script('${P.wardrobe}/new-1', [
        JsonReply(200, {'ok': true}),
      ]);
      await u.accept();
      expect(await u.done(u.c.delete('new-1')), isNull);
      expect(u.shown, isEmpty);
      expect(u.h.backend.to('${P.wardrobe}/new-1').single.method, 'DELETE');
      final reads = u.reads;
      await u.wait(const Duration(minutes: 1));
      expect(u.reads, reads, reason: 'nothing is analysing: no more reads');
      u.end();
    });

    testWidgets('already gone (404) counts as deleted', (tester) async {
      final u = Uploads(tester);
      await u.start();
      u.h.backend.script('${P.wardrobe}/new-1', [JsonReply(404, errorBody('NOT_FOUND'))]);
      await u.accept();
      expect(await u.done(u.c.delete('new-1')), isNull);
      expect(u.shown, isEmpty);
      u.end();
    });

    testWidgets('fails on the network: the failure to show, the upload stays', (tester) async {
      final u = Uploads(tester);
      await u.start();
      u.h.backend.script('${P.wardrobe}/new-1', [TransportFailure(DioExceptionType.connectionError)]);
      await u.accept();
      expect(await u.done(u.c.delete('new-1')), isA<ApiUnreachableFailure>());
      expect(u.shown, ['new-1']);
      expect(u.state.working, isEmpty);
      u.end();
    });
  });

  testWidgets('a read that started before an accepted upload is not applied', (tester) async {
    final u = Uploads(tester);
    await u.start();
    final gate = Gate();
    u.h.backend.gates[P.uploads] = gate;
    u.h.backend.script(P.uploads, [listed(const [])]);
    unawaited(u.c.refresh()); // pull to refresh: the server's list before the upload
    await u.flush();
    await u.accept();
    gate.open();
    await u.flush();
    expect(u.shown, ['new-1'], reason: 'the older read does not hide it');
    expect(u.h.backend.to('${P.wardrobe}/new-1'), isEmpty, reason: 'nor is it read as an item');
    u.end();
  });

  testWidgets('a read that fails on the network keeps what is shown and reads again after the next wait', (
    tester,
  ) async {
    final u = Uploads(tester);
    await u.start();
    u.h.backend.script(P.uploads, [
      TransportFailure(DioExceptionType.connectionError),
      listed([analysing]),
    ]);
    await u.accept();
    await u.wait(UploadsController.firstWait);
    expect(u.shown, ['new-1']);
    final reads = u.reads;
    await u.wait(UploadsController.firstWait * 2);
    expect(u.reads, reads + 1);
    expect(u.shown, ['new-1']);
    u.end();
  });

  group('while the app is not in front', () {
    void away(WidgetTester tester) {
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    void back(WidgetTester tester) {
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
    }

    testWidgets('nothing is read, however long; back in front, one read at once, then the waits from the first', (
      tester,
    ) async {
      final u = Uploads(tester);
      addTearDown(() => back(tester));
      await u.start();
      u.h.backend.script(P.uploads, [
        for (var i = 0; i < 4; i++) listed([analysing]),
      ]);
      await u.accept();
      await u.wait(UploadsController.firstWait);
      expect(u.reads, 2, reason: 'read while in front');
      away(tester);
      await u.wait(const Duration(hours: 1));
      expect(u.reads, 2, reason: 'a phone in a pocket asks nothing');
      back(tester);
      await u.flush();
      expect(u.reads, 3, reason: 'back in front: read at once');
      await u.wait(UploadsController.firstWait);
      expect(u.reads, 4, reason: 'the waits start again from the first');
      u.end();
    });

    testWidgets('a photo accepted while the app is already not in front is read only once it is back', (tester) async {
      final u = Uploads(tester);
      addTearDown(() => back(tester));
      await u.start();
      away(tester);
      u.h.backend.script(P.uploads, [listed(const [])]);
      u.h.backend.script('${P.wardrobe}/new-1', [
        JsonReply(200, {'item': itemJson('new-1')}),
      ]);
      await u.accept();
      await u.wait(const Duration(minutes: 10));
      expect(u.reads, 1, reason: 'only the first read, when the wardrobe opened');
      back(tester);
      await u.flush();
      expect(u.reads, 2);
      expect(u.items, contains('new-1'));
      await u.wait(const Duration(minutes: 5));
      expect(u.reads, 2, reason: 'nothing analysing: no more reads');
      u.end();
    });
  });

  testWidgets('sign-out: nothing is shown and nothing more is read', (tester) async {
    final u = Uploads(tester);
    await u.start();
    u.h.backend.script(P.uploads, [
      listed([analysing]),
    ]);
    await u.accept();
    await u.h.session.endAfterAccountDeletion();
    await u.flush();
    expect(u.shown, isEmpty);
    expect(u.state.notice, isNull);
    final reads = u.reads;
    await u.wait(const Duration(minutes: 2));
    expect(u.reads, reads, reason: 'the signed-out wardrobe reads nothing');
    u.end();
  });
}
