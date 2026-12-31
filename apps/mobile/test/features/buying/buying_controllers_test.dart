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
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../wardrobe/wardrobe_fixtures.dart' show FakePicker, StubCompressor, inPlace, itemJson, photo;
import 'buying_fixtures.dart';

/// The buying controllers on a fake backend, in the widget tester's fake
/// time.
class Buying {
  Buying(this.tester, {FakePicker? picker, DateTime Function()? clock})
    : picker = picker ?? FakePicker(result: photo()) {
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        photoPickerProvider.overrideWithValue(this.picker),
        imagePreparerProvider.overrideWithValue(ImagePreparer(StubCompressor(), run: inPlace)),
        if (clock != null) buyingClockProvider.overrideWithValue(clock),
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
      expect(t.fresh.phase, NewCheckPhase.sent);
      expect(t.fresh.sentId, checkId);
      expect(t.fresh.photo, isNotNull, reason: 'the check’s page shows it at once');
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

    for (final left in [false, true]) {
      testWidgets('cancelled while sending${left ? ', then the page left' : ''}: the check the late answer names is '
          'deleted', (tester) async {
        final t = Buying(tester);
        await t.start();
        t.b.checks(create: (_) => checkReply(checkJson(state: 'analysing'), 202));
        t.b.check([checkReply(checkJson(state: 'analysing'))]);
        final list = t.container.listen(recentChecksProvider, (_, _) {});
        final page = t.container.listen(newCheckProvider, (_, _) {});
        final c = t.container.read(newCheckProvider.notifier);
        await t.flush();
        final gate = t.b.gates[P.checks] = Gate();
        unawaited(c.pick(PhotoSource.camera));
        await t.flush();
        expect(t.fresh.phase, NewCheckPhase.sending);
        c.cancel();
        expect((t.fresh.phase, t.fresh.photo), (NewCheckPhase.choose, null));
        if (left) {
          page.close();
          list.close();
        }
        await t.flush(const Duration(seconds: 5));
        t.b.gates.remove(P.checks);
        gate.open();
        await t.flush();
        final calls = [
          for (final r in t.b.sent)
            if (r.uri.path.startsWith(P.checks)) '${r.method} ${r.uri.path}',
        ];
        expect(calls.skip(1), [
          'POST ${P.checks}',
          'DELETE ${P.check(checkId)}',
          if (!left) 'GET ${P.checks}',
        ], reason: 'the first call read the list when the page opened');
        if (!left) expect((t.fresh.phase, t.fresh.sentId, t.fresh.failure), (NewCheckPhase.choose, null, null));
        t.container.dispose();
      });
    }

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
      t.b.checks(create: (_) => refusal(503, 'FEATURE_DISABLED'));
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

  group('the list', () {
    Future<Buying> opened(WidgetTester tester, List<FakeReply> script, {DateTime Function()? clock}) async {
      final t = Buying(tester, clock: clock);
      await t.start();
      t.b.script(P.checks, script);
      t.container.listen(recentChecksProvider, (_, _) {});
      await t.flush();
      return t;
    }

    int? left(Buying t) => t.container.read(recentChecksProvider).value?.remainingToday;

    testWidgets('a late first read does not overwrite a newer one', (tester) async {
      final t = Buying(tester);
      await t.start();
      final first = Gate();
      var reads = 0;
      t.b.handlers[P.checks] = (_) async {
        if (++reads > 1) return checksReply([summaryJson('chk-new')], left: 1);
        await first.future;
        return checksReply(const [], left: 5);
      };
      t.container.listen(recentChecksProvider, (_, _) {});
      await t.flush();
      unawaited(t.container.read(recentChecksProvider.notifier).refresh());
      await t.flush();
      expect(left(t), 1);
      first.open();
      await t.flush();
      expect(left(t), 1);
      t.container.dispose();
    });

    testWidgets('is read again when the app comes back', (tester) async {
      final t = await opened(tester, [checksReply(const [], left: 0), checksReply(const [], left: 5)]);
      expect(left(t), 0);
      for (final s in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await t.flush();
      expect((left(t), t.b.calls(P.checks)), (5, 2));
      t.container.dispose();
    });

    testWidgets('is read again at midnight in Tashkent (19:00 UTC)', (tester) async {
      final t = await opened(tester, [
        checksReply(const [], left: 0),
        checksReply(const [], left: 5),
      ], clock: () => DateTime.utc(2026, 10, 5, 18, 50));
      await t.flush(const Duration(minutes: 9));
      expect(t.b.calls(P.checks), 1);
      await t.flush(const Duration(minutes: 2));
      expect(left(t), 5);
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
