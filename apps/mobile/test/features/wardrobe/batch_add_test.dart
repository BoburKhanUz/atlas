import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/media/background_remover.dart';
import 'package:atlas_mobile/core/media/garment_photo.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/wardrobe/data/pending_upload_store.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/add_item_controller.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/batch_add_controller.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/upload_steps.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/wardrobe_messages.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import 'wardrobe_fixtures.dart';

/// Background removal on the phone: answers [result], after [hold] when set.
class _Remover implements BackgroundRemover {
  _Remover(this.result, {this.hold});
  final Uint8List? result;
  final Future<void>? hold;
  var calls = 0;

  @override
  Future<Uint8List?> cutout(Uint8List photo) async {
    calls++;
    await hold;
    return result;
  }
}

/// Compresses the remover's cut-out to a different picture than a photo,
/// so a test can tell which of the two was sent.
class _CutoutCompressor implements ImageCompressor {
  _CutoutCompressor(this.cut);
  final Uint8List cut;

  @override
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide}) async =>
      withDeviceMetadata(fixtureBytes(listEquals(source, cut) ? 'selfie_portrait.jpg' : 'plain_landscape.jpg'));
}

class Setup {
  Setup({List<PickedPhoto>? gallery, int dropped = 0, BackgroundRemover? remover, ImageCompressor? compressor})
    : picker = FakePicker()
        ..gallery = gallery
        ..galleryDropped = dropped {
    h = SessionHarness(stored: pair(1));
    container = ProviderContainer(
      overrides: [
        ...appOverrides(
          h,
          uploadSleep: (d) async {
            sleeps.add(d);
            await onSleep?.call(d);
          },
        ),
        photoPickerProvider.overrideWithValue(picker),
        imagePreparerProvider.overrideWithValue(ImagePreparer(compressor ?? StubCompressor())),
        if (remover != null) backgroundRemoverProvider.overrideWithValue(remover),
      ],
    );
    addTearDown(container.dispose);
    // The add screen's holds on both flows.
    container.listen(addItemControllerProvider, (_, _) {});
    container.listen(batchAddProvider, (previous, s) {
      phases.add(s.phase);
      if (s.current case final c? when !identical(c, previous?.current)) sent.add(c);
    });
  }

  late final SessionHarness h;
  late final ProviderContainer container;
  final FakePicker picker;
  final sleeps = <Duration>[];
  final phases = <BatchPhase>[];

  /// The prepared bytes of each photo while it was sent.
  final sent = <Uint8List>[];

  /// Runs inside each wait before a resend.
  Future<void> Function(Duration)? onSleep;

  BatchAddController get c => container.read(batchAddProvider.notifier);
  BatchAddState get state => container.read(batchAddProvider);
  AddItemState get single => container.read(addItemControllerProvider);
  PendingUploadStore get store => container.read(pendingUploadStoreProvider);

  List<SentRequest> get uploads => h.backend.to(P.wardrobe).where((r) => r.method == 'POST').toList();
  List<Object?> get keys => [for (final u in uploads) u.header('Idempotency-Key')];
  List<String> get following => container.read(uploadsProvider).uploads.map((u) => u.id).toList();
  List<BatchItemStatus> get statuses => [for (final i in state.items) i.status];

  /// The file name each upload carried, in order.
  List<String?> get filenames => [
    for (final u in uploads)
      RegExp(r'filename="([^"]+)"').firstMatch(latin1.decode(u.body.sublist(0, 600), allowInvalid: true))?.group(1),
  ];

  /// Upload replies, in order (the last one repeats).
  void replies(List<FakeReply> list) {
    var n = 0;
    h.backend.handlers[P.wardrobe] = (r) {
      if (r.method == 'GET') return JsonReply(200, pageJson(const []));
      final reply = list[n.clamp(0, list.length - 1)];
      n++;
      return reply;
    };
  }

  Future<void> ready() async {
    h.backend.handlers[P.uploads] = (_) => JsonReply(200, {
      'uploads': [for (final id in h.backend.analysed.keys) acceptedUploadJson(id)],
      'hasMore': false,
    });
    await h.session.restore();
  }

  /// "Galereyadan tanlash" on the add screen; the batch runs to its end.
  Future<void> pick() async {
    await container.read(addItemControllerProvider.notifier).pick(PhotoSource.gallery);
    await settled();
  }

  /// Until the batch stops sending. Photos are prepared off the event queue
  /// (isolates), so this waits in real time, and fails rather than going on
  /// with a batch still running.
  Future<void> settled() async {
    await pumpEventQueue();
    await until(() => !state.busy, 'the batch to end');
    await pumpEventQueue();
  }

  /// Until [n] uploads have reached the (fake) server.
  Future<void> untilSent(int n) => until(() => uploads.length >= n, '$n uploads');

  Future<void> until(bool Function() done, String what) async {
    for (var i = 0; i < 2000 && !done(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    if (!done()) fail('timed out waiting for $what');
  }
}

/// Stores the recovery record of an interrupted upload of [p] (the bytes and
/// file name the batch makes of it) under [key]; returns the record.
Future<PendingUpload> interrupted(Setup s, PickedPhoto p, String key) async {
  final steps = UploadSteps(
    preparer: s.container.read(imagePreparerProvider),
    remover: s.container.read(backgroundRemoverProvider),
    hasher: s.container.read(contentHasherProvider),
    store: s.store,
    userId: 'u1',
  );
  final prepared = await steps.prepare(p);
  final (_, _, hash) = await steps.jobAgainst(prepared.preferred, null);
  final record = PendingUpload(
    userId: 'u1',
    idempotencyKey: key,
    sha256: hash,
    filename: prepared.preferred.filename,
    createdAt: DateTime.now().toUtc().subtract(const Duration(hours: 2)),
  );
  await s.store.save(record);
  return record;
}

List<PickedPhoto> photos(int n) => [for (var i = 1; i <= n; i++) photo('IMG_$i.HEIC')];

JsonReply rateLimited([String? seconds]) =>
    JsonReply(429, errorBody('RATE_LIMITED'), headers: {'Retry-After': ?seconds});

void main() {
  // The wardrobe follows an analysing upload only while the app is in front
  // (`ForegroundPoll` listens to the app's state): the app always has a
  // binding, and so do these tests.
  TestWidgetsFlutterBinding.ensureInitialized();
  group('choosing', () {
    test('several photos: sent in order, one at a time, each with its own key and record', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([accepted('a'), accepted('b'), accepted('c')]);
      await s.pick();
      expect(s.picker.limits, [10]);
      expect(s.single.phase, AddPhase.choose, reason: 'no preview for a batch');
      expect(s.statuses, everyElement(BatchItemStatus.added));
      expect(s.state.allAdded, isTrue);
      expect(s.filenames, ['IMG_1.jpg', 'IMG_2.jpg', 'IMG_3.jpg']);
      expect(s.keys.toSet(), hasLength(3), reason: 'one key per photo');
      expect(s.following, ['c', 'b', 'a'], reason: 'the wardrobe follows each analysis, newest first');
      expect(s.picker.chosen.map((p) => p.reads), [1, 1, 1]);
      expect(await s.store.read('u1'), isNull, reason: 'cleared after each 202');
      expect(s.phases.first, BatchPhase.running);
      expect(s.phases.last, BatchPhase.done);
    });

    test('the recovery record is written before a photo is sent, under its key', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      final gate = Gate();
      s.h.backend.gates[P.wardrobe] = gate;
      s.replies([accepted('a'), accepted('b')]);
      final picking = s.pick();
      await s.untilSent(1);
      expect((await s.store.read('u1'))?.idempotencyKey, s.keys.single);
      expect(s.picker.chosen.map((p) => p.reads), [1, 0], reason: 'a photo is read only when its turn comes');
      expect(s.state.position, 1);
      expect(s.state.current, isNotNull, reason: 'the screen shows the photo being sent');
      gate.open();
      await picking;
      expect(s.state.current, isNull);
      expect(s.statuses, everyElement(BatchItemStatus.added));
    });

    test('one photo from the gallery takes the single flow with its preview', () async {
      final s = Setup(gallery: photos(1));
      await s.ready();
      await s.pick();
      expect(s.single.phase, AddPhase.preview);
      expect(s.state.active, isFalse);
      expect(s.uploads, isEmpty);
    });

    test('nothing chosen: back to choosing, no batch', () async {
      final s = Setup(gallery: const []);
      await s.ready();
      await s.pick();
      expect(s.single.phase, AddPhase.choose);
      expect(s.state.active, isFalse);
    });

    test('gallery access refused: the single flow explains it, no batch', () async {
      final s = Setup(gallery: photos(3));
      s.picker.denied = true;
      await s.ready();
      await s.pick();
      expect(
        (s.single.phase, s.single.reject, s.single.deniedSource),
        (AddPhase.rejected, RejectReason.accessDenied, PhotoSource.gallery),
      );
      expect(s.state.active, isFalse);
    });

    test('more than ten: ten are sent, the rest dropped (their copies deleted) and counted', () async {
      final s = Setup();
      await s.ready();
      s.replies([for (var i = 0; i < 10; i++) accepted('u$i')]);
      final chosen = [for (final p in photos(12)) FakeGalleryPhoto(p)];
      await s.c.start(GalleryChoice(chosen, dropped: 3));
      expect(s.state.items, hasLength(10));
      expect(s.state.dropped, 5);
      expect(s.uploads, hasLength(10));
      expect(chosen.skip(10).map((p) => (p.reads, p.discarded)), [(0, true), (0, true)]);
      expect(s.state.allAdded, isFalse, reason: 'the summary names the dropped photos');
    });

    test('the background is removed where the phone can: the cut-out is sent', () async {
      final cut = fixtureBytes('selfie_portrait.jpg');
      final remover = _Remover(cut);
      final s = Setup(gallery: photos(2), remover: remover, compressor: _CutoutCompressor(cut));
      await s.ready();
      s.replies([accepted('a')]);
      await s.pick();
      expect(remover.calls, 2);
      final plain = await ImagePreparer(_CutoutCompressor(cut)).prepare(fixtureBytes('plain_landscape.jpg'));
      final cutout = await ImagePreparer(_CutoutCompressor(cut)).prepare(cut);
      expect(s.sent.map((b) => listEquals(b, cutout.bytes)), [true, true], reason: 'the cut-out, not the photo');
      expect(s.sent.map((b) => listEquals(b, plain.bytes)), [false, false]);
      for (final (i, u) in s.uploads.indexed) {
        expect(containsBytes(u.body, s.sent[i]), isTrue);
      }
    });
  });

  group('an upload the app could not finish (story 10)', () {
    test('the same photo chosen again, not first: sent under its earlier key', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      // What the batch makes of IMG_3: the same bytes and file name.
      final steps = UploadSteps(
        preparer: s.container.read(imagePreparerProvider),
        remover: s.container.read(backgroundRemoverProvider),
        hasher: s.container.read(contentHasherProvider),
        store: s.store,
        userId: 'u1',
      );
      final prepared = await steps.prepare(photo('IMG_3.HEIC'));
      final (_, _, hash) = await steps.jobAgainst(prepared.preferred, null);
      final at = DateTime.now().toUtc().subtract(const Duration(hours: 2));
      await s.store.save(
        PendingUpload(
          userId: 'u1',
          idempotencyKey: 'recovered-key-0003',
          sha256: hash,
          filename: prepared.preferred.filename,
          createdAt: at,
        ),
      );
      final gate = Gate();
      s.h.backend.gates[P.wardrobe] = gate;
      s.replies([accepted('a'), accepted('b'), accepted('c')]);
      final picking = s.pick();
      gate.open();
      await picking;
      expect(s.keys[2], 'recovered-key-0003');
      expect(s.keys.take(2), everyElement(isNot('recovered-key-0003')));
      expect(s.statuses, everyElement(BatchItemStatus.added));
      expect(await s.store.read('u1'), isNull);
    });

    test('its record is written back unchanged (the server\'s 24 h window) while it is sent', () async {
      final s = Setup(gallery: [photo('IMG_1.HEIC'), photo('IMG_2.HEIC')]);
      await s.ready();
      final steps = UploadSteps(
        preparer: s.container.read(imagePreparerProvider),
        remover: s.container.read(backgroundRemoverProvider),
        hasher: s.container.read(contentHasherProvider),
        store: s.store,
        userId: 'u1',
      );
      final prepared = await steps.prepare(photo('IMG_2.HEIC'));
      final (_, _, hash) = await steps.jobAgainst(prepared.preferred, null);
      final at = DateTime.now().toUtc().subtract(const Duration(hours: 2));
      await s.store.save(
        PendingUpload(
          userId: 'u1',
          idempotencyKey: 'recovered-key-0002',
          sha256: hash,
          filename: prepared.preferred.filename,
          createdAt: at,
        ),
      );
      s.replies([accepted('a'), TransportFailure(DioExceptionType.connectionError)]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.failed]);
      final record = await s.store.read('u1');
      expect((record?.idempotencyKey, record?.createdAt), ('recovered-key-0002', at));
    });
  });

  group('the interrupted upload\'s record outlives a batch that stops before it', () {
    test('the day\'s limit on an earlier photo: the record is put back unchanged', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      final record = await interrupted(s, photo('IMG_3.HEIC'), 'recovered-key-0003');
      s.replies([
        JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'), headers: {'Retry-After': '3600'}),
      ]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.refused, BatchItemStatus.notSent, BatchItemStatus.notSent]);
      final kept = await s.store.read('u1');
      expect(
        (kept?.idempotencyKey, kept?.createdAt, kept?.sha256),
        (record.idempotencyKey, record.createdAt, record.sha256),
      );
    });

    test(
      'a photo failed before it: its own record stays (it may be on the server), retry still uses the key',
      () async {
        final s = Setup(gallery: photos(3));
        await s.ready();
        await interrupted(s, photo('IMG_3.HEIC'), 'recovered-key-0003');
        s.replies([TransportFailure(DioExceptionType.connectionError), accepted('a'), accepted('b')]);
        await s.pick();
        expect(s.statuses, [BatchItemStatus.failed, BatchItemStatus.queued, BatchItemStatus.queued]);
        expect((await s.store.read('u1'))?.idempotencyKey, s.keys.single);
        await s.c.retry();
        expect(s.statuses, everyElement(BatchItemStatus.added));
        expect(s.keys.last, 'recovered-key-0003');
      },
    );

    test('the session ended: nothing is written back for the account that left', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      await interrupted(s, photo('IMG_3.HEIC'), 'recovered-key-0003');
      s.replies([rateLimited('5')]);
      s.onSleep = (_) => s.h.session.endAfterAccountDeletion();
      await s.pick();
      expect(s.state.active, isFalse);
      expect(
        (await s.store.read('u1'))?.idempotencyKey,
        isNot('recovered-key-0003'),
        reason: 'the batch is dropped as it stands',
      );
    });
  });

  group('a photo that cannot be added', () {
    test('refused before the upload (too small): the others are still sent', () async {
      final s = Setup(
        gallery: [photo('IMG_1.HEIC'), PickedPhoto(fixtureBytes('tiny.jpg'), 'tiny.jpg'), photo('IMG_3.HEIC')],
      );
      await s.ready();
      s.replies([accepted('a'), accepted('c')]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.refused, BatchItemStatus.added]);
      expect(s.state.items[1].reject, RejectReason.tooSmall);
      expect(s.uploads, hasLength(2));
    });

    test('refused by the server (no garment): its record is dropped, the others are still sent', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([
        accepted('a'),
        JsonReply(422, errorBody('NOT_A_GARMENT', details: {'subject': 'none'})),
        accepted('c'),
      ]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.refused, BatchItemStatus.added]);
      expect(s.state.items[1].reject, RejectReason.notAGarment);
      expect(await s.store.read('u1'), isNull);
    });

    test("the day's limit: the rest are not sent, read or kept, and say why", () async {
      final s = Setup(gallery: photos(4));
      await s.ready();
      s.replies([
        accepted('a'),
        JsonReply(429, errorBody('AI_QUOTA_EXCEEDED'), headers: {'Retry-After': '3600'}),
      ]);
      await s.pick();
      expect(s.statuses, [
        BatchItemStatus.added,
        BatchItemStatus.refused,
        BatchItemStatus.notSent,
        BatchItemStatus.notSent,
      ]);
      expect(s.state.items[1].reject, RejectReason.aiQuota);
      expect(WardrobeMessages.batchItem(s.state.items[2]), 'Yuborilmadi: bugungi limit tugadi.');
      expect(s.uploads, hasLength(2));
      expect(s.picker.chosen.map((p) => p.reads), [1, 1, 0, 0]);
      expect(s.picker.chosen.skip(2).map((p) => p.discarded), [true, true]);
      expect(s.state.canRetry, isFalse, reason: 'nothing to retry today');
      expect(s.sleeps, isEmpty);
    });

    test('a full free wardrobe (B11): that photo says why, the rest are not sent, nothing to retry', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([
        accepted('a'),
        JsonReply(
          403,
          errorBody(
            'WARDROBE_LIMIT_REACHED',
            details: [
              {'path': 'limit', 'message': '100'},
            ],
          ),
        ),
      ]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.refused, BatchItemStatus.notSent]);
      expect(s.state.items[1].reject, RejectReason.wardrobeFull);
      expect(
        WardrobeMessages.batchItem(s.state.items[1]),
        'Bepul garderobga 100 tagacha kiyim qo‘shish mumkin, Premium’da bu cheklov yo‘q. '
        'Yangi kiyim qo‘shish uchun keraksizlarini o‘chirishingiz mumkin.',
      );
      expect(WardrobeMessages.batchItem(s.state.items[2]), 'Yuborilmadi: bepul garderob to‘ldi.');
      expect(s.uploads, hasLength(2));
      expect(s.picker.chosen.map((p) => p.reads), [1, 1, 0]);
      expect(s.state.canRetry, isFalse);
      expect(s.sleeps, isEmpty);
      expect(await s.store.read('u1'), isNull, reason: 'refused for good: no recovery record');
    });
  });

  group('waiting and retrying', () {
    test('photos still analysing: waits Retry-After, resends the SAME key, goes on', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      s.replies([rateLimited('30'), rateLimited('7'), accepted('a'), accepted('b')]);
      final waiting = <BatchPhase>[];
      s.onSleep = (_) async => waiting.add(s.state.phase);
      await s.pick();
      expect(s.sleeps, [const Duration(seconds: 30), const Duration(seconds: 7)]);
      expect(waiting, [BatchPhase.waiting, BatchPhase.waiting]);
      expect(s.keys.take(3).toSet(), hasLength(1), reason: 'the same photo, the same key');
      expect(s.keys[3], isNot(s.keys[0]));
      expect(s.state.allAdded, isTrue);
    });

    test('a wait is at most 30 s, also without a Retry-After', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      s.replies([rateLimited('3600'), rateLimited(), accepted('a'), accepted('b')]);
      await s.pick();
      expect(s.sleeps, [const Duration(seconds: 30), const Duration(seconds: 30)]);
      expect(s.state.allAdded, isTrue);
    });

    test('ten waits for one photo at most, then it is failed and the rest wait for Retry', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      s.replies([rateLimited('5')]);
      await s.pick();
      expect(s.sleeps, hasLength(BatchAddController.maxRateWaits));
      expect(s.uploads, hasLength(BatchAddController.maxRateWaits + 1));
      expect(s.statuses, [BatchItemStatus.failed, BatchItemStatus.queued]);
      expect(s.state.items[0].failure, isA<ApiHttpFailure>().having((f) => f.code, 'code', ApiErrorCode.rateLimited));
      expect(s.state.canRetry, isTrue);
      expect(s.picker.chosen[1].reads, 0);
    });

    test('a network failure: the batch stops; Retry resends the SAME key, then the rest', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([accepted('a'), TransportFailure(DioExceptionType.connectionError), accepted('b'), accepted('c')]);
      await s.pick();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.failed, BatchItemStatus.queued]);
      expect(s.uploads, hasLength(2), reason: 'never retried automatically');
      expect(await s.store.read('u1'), isNotNull, reason: 'kept for recovery');
      await s.c.retry();
      expect(s.statuses, everyElement(BatchItemStatus.added));
      expect(s.keys[2], s.keys[1]);
      expect(s.picker.chosen[1].reads, 1, reason: 'the kept job is sent, the photo is not read again');
      expect(s.following, ['c', 'b', 'a']);
    });

    test('IDEMPOTENCY_IN_PROGRESS: at most three waits (no "analysing" notice), then failed', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      s.replies([
        JsonReply(409, errorBody('IDEMPOTENCY_IN_PROGRESS'), headers: {'Retry-After': '300'}),
      ]);
      await s.pick();
      expect(s.sleeps, List.filled(maxInProgressWaits, const Duration(seconds: 30)));
      expect(s.phases, isNot(contains(BatchPhase.waiting)));
      expect(s.statuses.first, BatchItemStatus.failed);
    });
  });

  group('leaving', () {
    test('Cancel during an upload: that photo may be stored, the rest are not sent; closing reloads', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.container.listen(wardrobeListProvider, (_, _) {});
      await pumpEventQueue();
      final gate = Gate();
      s.h.backend.gates[P.wardrobe] = gate;
      s.replies([accepted('a')]);
      final picking = s.pick();
      await s.untilSent(1);
      s.c.cancel();
      expect(s.state.stopping, isTrue);
      await picking;
      expect(s.statuses, [BatchItemStatus.cancelled, BatchItemStatus.notSent, BatchItemStatus.notSent]);
      expect(WardrobeMessages.batchItem(s.state.items[1]), 'Yuborilmadi: bekor qildingiz.');
      expect(s.picker.chosen.skip(1).map((p) => p.discarded), [true, true]);
      expect(await s.store.read('u1'), isNotNull, reason: 'the server may have it: the record stays');
      gate.open();
      final reads = s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length;
      s.c.closed();
      await pumpEventQueue();
      expect(s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length, greaterThan(reads));
    });

    test('Cancel during a wait: refused before, so not sent; no record, no reload', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      s.container.listen(wardrobeListProvider, (_, _) {});
      s.replies([rateLimited('10'), accepted('a')]);
      s.onSleep = (_) async => s.c.cancel();
      await s.pick();
      expect(s.uploads, hasLength(1));
      expect(s.statuses, [BatchItemStatus.notSent, BatchItemStatus.notSent]);
      expect(await s.store.read('u1'), isNull);
      final reads = s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length;
      s.c.closed();
      await pumpEventQueue();
      expect(s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length, reads);
    });

    test('Cancel while the first photo is prepared: nothing is sent, the rest are dropped', () async {
      final hold = Completer<void>();
      final remover = _Remover(null, hold: hold.future);
      final s = Setup(gallery: photos(3), remover: remover);
      await s.ready();
      final picking = s.pick();
      await s.until(() => remover.calls == 1, 'the first photo in preparation');
      s.c.cancel();
      hold.complete();
      await picking;
      expect(s.uploads, isEmpty);
      expect(s.statuses, everyElement(BatchItemStatus.notSent));
      expect(s.picker.chosen.map((p) => (p.reads, p.discarded)), [(1, false), (0, true), (0, true)]);
      expect(await s.store.read('u1'), isNull);
    });

    test('Cancel as a failed photo is retried: it may be on the server already, so its record stays', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.container.listen(wardrobeListProvider, (_, _) {});
      s.replies([accepted('a'), TransportFailure(DioExceptionType.connectionError), accepted('b')]);
      await s.pick();
      expect(s.statuses[1], BatchItemStatus.failed);
      final key = s.keys[1];
      // The retry pauses at its first await (writing the record), before any
      // request: the cancel lands there.
      final retrying = s.c.retry();
      s.c.cancel();
      await retrying;
      expect(s.uploads, hasLength(2), reason: 'not sent again');
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.cancelled, BatchItemStatus.notSent]);
      expect((await s.store.read('u1'))?.idempotencyKey, key);
      final reads = s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length;
      s.c.closed();
      await pumpEventQueue();
      expect(s.h.backend.to(P.wardrobe).where((r) => r.method == 'GET').length, greaterThan(reads));
    });

    test('"Qayta urinish" after the flow was closed does nothing', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([accepted('a'), TransportFailure(DioExceptionType.connectionError)]);
      await s.pick();
      s.c.closed();
      await s.c.retry();
      expect(s.statuses, [BatchItemStatus.added, BatchItemStatus.failed, BatchItemStatus.queued]);
      expect(s.state.busy, isFalse);
      expect(s.uploads, hasLength(2));
    });

    test('closing after a batch drops the photos not read', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([accepted('a'), TransportFailure(DioExceptionType.connectionError)]);
      await s.pick();
      expect(s.picker.chosen[2].discarded, isFalse, reason: 'kept for Retry');
      s.c.closed();
      await pumpEventQueue();
      expect(s.picker.chosen[2].discarded, isTrue);
    });

    test('the session ends during a wait: the batch is dropped, nothing more is sent', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      s.replies([rateLimited('5')]);
      s.onSleep = (_) => s.h.session.endAfterAccountDeletion();
      await s.pick();
      expect(s.uploads, hasLength(1));
      expect(s.state.active, isFalse);
      expect(s.picker.chosen.skip(1).map((p) => p.discarded), [true, true]);
    });

    test('the session ends during an upload: its answer is ignored, nothing more is sent', () async {
      final s = Setup(gallery: photos(3));
      await s.ready();
      final gate = Gate();
      s.h.backend.gates[P.wardrobe] = gate;
      s.replies([accepted('a')]);
      final picking = s.pick();
      await s.untilSent(1);
      await s.h.session.endAfterAccountDeletion();
      await picking;
      expect(s.state.active, isFalse);
      gate.open();
      await pumpEventQueue();
      expect(s.uploads, hasLength(1));
      expect(s.following, isEmpty);
    });

    test('a second choice while a batch runs is dropped', () async {
      final s = Setup(gallery: photos(2));
      await s.ready();
      final gate = Gate();
      s.h.backend.gates[P.wardrobe] = gate;
      s.replies([accepted('a'), accepted('b')]);
      final first = s.pick();
      await s.untilSent(1);
      final extra = FakeGalleryPhoto(photo('X.HEIC'));
      await s.c.start(GalleryChoice([extra, FakeGalleryPhoto(photo('Y.HEIC'))]));
      expect(extra.discarded, isTrue);
      expect(s.state.items, hasLength(2));
      gate.open();
      await first;
    });
  });
}
