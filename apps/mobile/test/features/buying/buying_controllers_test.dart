import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/media/garment_photo.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/buying/domain/garment_correction.dart';
import 'package:atlas_mobile/features/buying/domain/purchase_check.dart';
import 'package:atlas_mobile/features/buying/presentation/check_controller.dart';
import 'package:atlas_mobile/features/buying/presentation/new_check_controller.dart';
import 'package:atlas_mobile/features/buying/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../wardrobe/wardrobe_fixtures.dart' show FakePicker, StubCompressor, inPlace, itemJson, photo;
import 'buying_fixtures.dart';

/// The buying controllers on a fake backend, in the widget tester's fake
/// time.
class Buying {
  Buying(this.tester, {FakePicker? picker}) : picker = picker ?? FakePicker(result: photo()) {
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        photoPickerProvider.overrideWithValue(this.picker),
        imagePreparerProvider.overrideWithValue(ImagePreparer(StubCompressor(), run: inPlace)),
      ],
    );
  }

  final WidgetTester tester;
  final FakePicker picker;
  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer container;
  FakeBackend get b => h.backend;

  Future<void> start() async {
    unawaited(h.session.restore());
    await flush();
    container.read(featureSwitchesProvider.notifier).apply(const AppFeatures(buyingAdvisor: true));
  }

  Future<void> flush([Duration first = Duration.zero]) async {
    await tester.pump(first);
    for (var i = 0; i < 20; i++) {
      await tester.pump(Duration.zero);
    }
  }

  NewCheckController openNew() {
    container.listen(recentChecksProvider, (_, _) {});
    container.listen(newCheckProvider, (_, _) {});
    return container.read(newCheckProvider.notifier);
  }

  NewCheckState get fresh => container.read(newCheckProvider);

  late ProviderSubscription<CheckViewState> page;
  Future<CheckController> open() async {
    page = container.listen(checkProvider(checkId), (_, _) {});
    await flush();
    return container.read(checkProvider(checkId).notifier);
  }

  CheckViewState get shown => container.read(checkProvider(checkId));

  /// Starts [f] and lets its requests run.
  Future<ApiFailure?> run(Future<ApiFailure?> f) async {
    ApiFailure? out;
    var ended = false;
    unawaited(
      f.then((v) {
        out = v;
        ended = true;
      }),
    );
    await flush();
    expect(ended, isTrue);
    return out;
  }
}

void main() {
  group('a new check', () {
    testWidgets('sends the photo once with its key and hands over the check', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.checks(create: (_) => checkReply(checkJson(state: 'analysing'), 202));
      final c = t.openNew();
      unawaited(c.pick(PhotoSource.camera));
      await t.flush();
      expect(t.fresh.phase, NewCheckPhase.choose);
      expect(t.fresh.sentId, checkId);
      expect(t.fresh.job, isNotNull, reason: 'the check’s page shows it at once');
      final sent = t.b.to(P.checks).where((r) => r.method == 'POST').single;
      expect(sent.header('Idempotency-Key'), t.fresh.job!.idempotencyKey);
      t.container.dispose();
    });

    testWidgets('without a network keeps the photo; sending again uses the same key', (tester) async {
      final t = Buying(tester);
      await t.start();
      var posts = 0;
      t.b.checks(
        create: (_) => ++posts == 1
            ? TransportFailure(DioExceptionType.connectionError)
            : checkReply(checkJson(state: 'analysing'), 202),
      );
      final c = t.openNew();
      unawaited(c.pick(PhotoSource.gallery));
      await t.flush();
      expect(t.fresh.phase, NewCheckPhase.failed);
      unawaited(c.resend());
      await t.flush();
      expect(t.fresh.sentId, checkId);
      final keys = {for (final r in t.b.to(P.checks).where((r) => r.method == 'POST')) r.header('Idempotency-Key')};
      expect((posts, keys.length), (2, 1));
      t.container.dispose();
    });

    testWidgets('cancelled while sending: back to choosing, the answer is dropped and the list is read again', (
      tester,
    ) async {
      final t = Buying(tester);
      await t.start();
      t.b.checks(create: (_) => checkReply(checkJson(state: 'analysing'), 202));
      final c = t.openNew();
      await t.flush();
      final reads = t.b.calls(P.checks);
      final gate = t.b.gates[P.checks] = Gate();
      unawaited(c.pick(PhotoSource.camera));
      await t.flush();
      expect(t.fresh.phase, NewCheckPhase.sending);
      t.b.gates.remove(P.checks);
      c.cancel();
      gate.open();
      await t.flush();
      expect((t.fresh.phase, t.fresh.sentId, t.fresh.failure), (NewCheckPhase.choose, null, null));
      expect(t.b.calls(P.checks), reads + 2, reason: 'the upload, then the list');
      t.container.dispose();
    });

    for (final (status, code, expected) in [
      (409, 'WARDROBE_TOO_SMALL', ApiErrorCode.wardrobeTooSmall),
      (403, 'PREMIUM_REQUIRED', ApiErrorCode.premiumRequired),
    ]) {
      testWidgets('$code: back to choosing with the refusal; the photo is not kept', (tester) async {
        final t = Buying(tester);
        await t.start();
        t.b.checks(create: (_) => refusal(status, code));
        unawaited(t.openNew().pick(PhotoSource.camera));
        await t.flush();
        expect(t.fresh.phase, NewCheckPhase.choose);
        expect((t.fresh.failure! as ApiHttpFailure).code, expected);
        expect(t.fresh.job, isNull);
        t.container.dispose();
      });
    }

    testWidgets('AI_QUOTA_EXCEEDED: today’s checks are used up', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.checks(create: (_) => refusal(429, 'AI_QUOTA_EXCEEDED', headers: {'Retry-After': '3600'}));
      unawaited(t.openNew().pick(PhotoSource.camera));
      await t.flush();
      expect(t.fresh.reject, RejectReason.aiQuota);
      t.container.dispose();
    });

    testWidgets('FEATURE_DISABLED switches the entry points off', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.checks(create: (_) => refusal(403, 'FEATURE_DISABLED'));
      unawaited(t.openNew().pick(PhotoSource.camera));
      await t.flush();
      expect(t.container.read(buyingOnProvider), isFalse);
      expect(t.fresh.phase, NewCheckPhase.choose);
      t.container.dispose();
    });

    testWidgets('a refused camera names the camera', (tester) async {
      final t = Buying(tester, picker: FakePicker(denied: true));
      await t.start();
      unawaited(t.openNew().pick(PhotoSource.camera));
      await t.flush();
      expect((t.fresh.reject, t.fresh.deniedSource), (RejectReason.accessDenied, PhotoSource.camera));
      t.container.dispose();
    });
  });

  group('a check', () {
    testWidgets('is read after 2, 4 and 8 s while analysing, then no more', (tester) async {
      final t = Buying(tester);
      await t.start();
      final waiting = checkReply(checkJson(state: 'analysing'));
      t.b.check([waiting, waiting, waiting, checkReply(checkJson())]);
      await t.open();
      int reads() => t.b.calls(P.check(checkId));
      expect(reads(), 1);
      for (final (seconds, count) in [(2, 2), (4, 3), (8, 4)]) {
        await t.flush(Duration(seconds: seconds));
        expect(reads(), count);
      }
      expect(t.shown.check!.state, CheckState.ready);
      await t.flush(const Duration(minutes: 5));
      expect(reads(), 4);
      t.container.dispose();
    });

    testWidgets('with a pending text is shown and read until the text is written', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([
        checkReply(checkJson(result: resultJson(textState: 'pending'))),
        checkReply(
          checkJson(
            result: resultJson(textState: 'done', textSource: 'ai', text: 'Yangi matn'),
          ),
        ),
      ]);
      await t.open();
      expect(t.shown.check!.state, CheckState.ready);
      await t.flush(const Duration(seconds: 2));
      expect(t.shown.check!.result!.text, 'Yangi matn');
      t.container.dispose();
    });

    testWidgets('not one clear garment: removed once its page closes', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson(state: 'rejected', reason: 'multiple_garments'))]);
      await t.open();
      Iterable<SentRequest> deletes() => t.b.to(P.check(checkId)).where((r) => r.method == 'DELETE');
      expect(deletes(), isEmpty);
      t.page.close();
      await t.flush();
      expect(deletes(), hasLength(1));
      t.container.dispose();
    });

    testWidgets('failed: analysed again on request, and waited for', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson(state: 'failed')), checkReply(checkJson())]);
      t.b.script(P.checkRetry(checkId), [checkReply(checkJson(state: 'analysing'), 202)]);
      final c = await t.open();
      expect(await t.run(c.retry()), isNull);
      expect(t.shown.check!.state, CheckState.analysing);
      await t.flush(const Duration(seconds: 2));
      expect(t.shown.check!.state, CheckState.ready);
      t.container.dispose();
    });

    testWidgets('a correction sends what changed and shows the new result; no change sends nothing', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson())], on: (_) => checkReply(thinkJson()));
      final c = await t.open();
      final same = GarmentCorrection.of(t.shown.check!.garment!);
      Iterable<SentRequest> patches() => t.b.to(P.check(checkId)).where((r) => r.method == 'PATCH');
      expect(await t.run(c.correct(same)), isNull);
      expect(patches(), isEmpty);
      expect(await t.run(c.correct(same.withColor('navy'))), isNull);
      expect(jsonDecode(patches().single.bodyText), {
        'colors': ['navy'],
      });
      expect(t.shown.check!.result!.level, VerdictLevel.think);
      t.container.dispose();
    });

    testWidgets('bought: hands over the item; a full free wardrobe keeps the check', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson())]);
      t.b.script(P.checkAdd(checkId), [
        refusal(403, 'WARDROBE_LIMIT_REACHED'),
        JsonReply(201, {'item': itemJson('item-9')}),
      ]);
      final c = await t.open();
      final added = <String>[];
      final refused = await t.run(c.addToWardrobe(added.add));
      expect((refused! as ApiHttpFailure).code, ApiErrorCode.wardrobeLimitReached);
      expect(added, isEmpty);
      expect((t.shown.check!.state, t.shown.working), (CheckState.ready, null));
      expect(await t.run(c.addToWardrobe(added.add)), isNull);
      expect(added, ['item-9']);
      t.container.dispose();
    });

    testWidgets('changed on another device (CONFLICT): shown as it is now', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson()), checkReply(checkJson(addedItemId: 'item-9'))]);
      t.b.script(P.checkAdd(checkId), [refusal(409, 'CONFLICT')]);
      final c = await t.open();
      await t.run(c.addToWardrobe((_) {}));
      await t.flush();
      expect(t.shown.check!.addedItemId, 'item-9');
      t.container.dispose();
    });

    testWidgets('deleted: its page closes; one already gone counts as deleted', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([checkReply(checkJson())], on: (_) => refusal(404, 'NOT_FOUND'));
      final c = await t.open();
      expect(await t.run(c.delete()), isNull);
      expect(t.shown.deleted, isTrue);
      t.container.dispose();
    });

    testWidgets('that no longer exists says so', (tester) async {
      final t = Buying(tester);
      await t.start();
      t.b.check([refusal(404, 'NOT_FOUND')]);
      await t.open();
      expect((t.shown.failure! as ApiHttpFailure).code, ApiErrorCode.notFound);
      t.container.dispose();
    });
  });

  testWidgets('the recent checks are read again while one is analysing, and kept when a repeat fails', (tester) async {
    final t = Buying(tester);
    await t.start();
    t.b.script(P.checks, [
      checksReply([summaryJson('chk-1', state: 'analysing')]),
      checksReply([summaryJson('chk-1')], left: 2),
      refusal(500, 'INTERNAL'),
    ]);
    t.container.listen(recentChecksProvider, (_, _) {});
    await t.flush();
    await t.flush(const Duration(seconds: 3));
    RecentChecks now() => t.container.read(recentChecksProvider).requireValue;
    expect((now().checks.single.state, now().remainingToday), (CheckState.ready, 2));
    unawaited(t.container.read(recentChecksProvider.notifier).refresh());
    await t.flush(const Duration(seconds: 10));
    expect(now().checks, hasLength(1));
    t.container.dispose();
  });
}
