import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/features/profile/presentation/color_profile_screen.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart' show DioExceptionType;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../wardrobe/wardrobe_fixtures.dart' show FakePicker, photo;
import 'profile_fixtures.dart';
import 'profile_screens_test.dart' show ProfileApp;

/// The colour analysis switched off by the owner (P1.4): the colour profile
/// and the selfie page stay, with the notice and no way to send a selfie.

const _version = '/api/v1/app/version';
const _notice = 'Bu bo‘lim vaqtincha ishlamayapti.';

Finder _key(String k) => find.byKey(Key(k));

/// A picker during whose pick [during] runs (the owner switches the analysis
/// off while the photo is chosen and prepared).
class _PickerWith extends FakePicker {
  _PickerWith() : super(result: photo('selfie.jpg'));
  void Function()? during;

  @override
  Future<PickedPhoto?> pick(PhotoSource source, {bool selfie = false}) async {
    during?.call();
    return super.pick(source, selfie: selfie);
  }
}

class _App {
  _App(this.tester, {FakePicker? picker, bool colorProfile = true})
    : app = ProfileApp(tester, picker: picker, colorProfile: colorProfile);
  final WidgetTester tester;
  final ProfileApp app;
  DateTime clock = DateTime.utc(2026, 12, 7, 10);

  Future<void> start({String at = AtlasRoutes.profileColor, bool versionOn = true}) async {
    app.h.backend.handlers[_version] = (_) => JsonReply(200, {
      'minimumVersion': null,
      'features': {'stylist': true, 'colorProfile': versionOn},
    });
    await app.start(at: at, overrides: [featureSwitchesClockProvider.overrideWithValue(() => clock)]);
  }

  void switchOff() => app.container.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.colorProfile);

  bool enabled(String k) => tester.widget<LooklyPillButton>(_key(k)).onPressed != null;

  /// Scrolls the screen's list until [k] is built (lists build lazily).
  Future<void> reveal(String k) async {
    await tester.scrollUntilVisible(_key(k), 200, scrollable: find.byType(Scrollable).last);
    await tester.pump();
  }

  Future<void> go(String at) async {
    app.router.go(at);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
  }
}

void main() {
  testWidgets(
    'a selfie refused FEATURE_DISABLED: back at the consent with the notice, nothing more sent, the photo dropped',
    (tester) async {
      final t = _App(tester);
      t.app.h.backend.script(P.analyze, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      await t.start();
      await t.app.open(_key('color.analyze'));
      await t.app.reveal(_key('selfie.gallery'));
      expect(_key('selfie.consent'), findsOneWidget);
      expect(_key('selfie.disabled'), findsOneWidget);
      expect(find.text(_notice), findsOneWidget);
      expect(_key('selfie.failed'), findsNothing);
      await t.reveal('selfie.camera');
      expect(t.enabled('selfie.camera'), isFalse);
      await t.reveal('selfie.gallery');
      expect(t.enabled('selfie.gallery'), isFalse);
      expect(t.app.h.backend.calls(P.analyze), 1);
      expect(t.app.container.read(featureSwitchesProvider), const AppFeatures(emailSignIn: true));

      await t.app.open(_key('selfie.back'));
      expect(find.byType(ColorProfileScreen), findsOneWidget);
      expect(_key('color.disabled'), findsOneWidget);
      expect(_key('color.analyze'), findsNothing);
    },
  );

  testWidgets('an analysed profile while off: nothing of it is shown, and it can be deleted', (tester) async {
    final t = _App(tester);
    t.app.h.backend.handlers[P.colorProfile] = (r) =>
        r.method == 'GET' ? JsonReply(200, analysedJson()) : JsonReply(200, {'ok': true});
    await t.start();
    expect(_key('color.analysed'), findsOneWidget);
    t.switchOff();
    await t.app.settle();
    expect(_key('color.analysed'), findsNothing);
    expect(_key('color.reanalyze'), findsNothing);
    expect(_key('color.disabled'), findsOneWidget);
    expect(find.text(_notice), findsOneWidget);
    await t.app.open(_key('color.delete'));
    await t.app.open(_key('color.confirmDelete'));
    expect(t.app.h.backend.to(P.colorProfile).map((r) => r.method), ['GET', 'DELETE']);
    expect(find.text('Rang profili o‘chirildi.'), findsOneWidget, reason: 'no new analysis is promised');
    expect(_key('color.disabled'), findsOneWidget);
  });

  testWidgets('switched off while the delete runs: its outcome is said only when it is known', (tester) async {
    for (final fails in [false, true]) {
      final t = _App(tester);
      final gate = Completer<void>();
      t.app.h.backend.handlers[P.colorProfile] = (r) async {
        if (r.method == 'GET') return JsonReply(200, analysedJson());
        await gate.future;
        return fails ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'ok': true});
      };
      await t.start();
      await t.app.open(_key('color.delete'));
      await tester.tap(_key('color.confirmDelete'));
      await tester.pump(const Duration(seconds: 1));
      t.switchOff();
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SnackBar), findsNothing, reason: 'the server has not answered');
      expect(t.app.container.read(colorProfileProvider).deleting, isTrue);
      gate.complete();
      await t.app.settle();
      expect(find.text('Rang profili o‘chirildi.'), fails ? findsNothing : findsOneWidget);
      expect(find.byType(SnackBar), findsOneWidget);
      expect(_key('color.disabled'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 10));
    }
  });

  testWidgets('a failed delete while off says so', (tester) async {
    final t = _App(tester, colorProfile: false);
    t.app.h.backend.script(P.colorProfile, [JsonReply(500, errorBody('INTERNAL'))]);
    await t.start(versionOn: false);
    await t.app.open(_key('color.delete'));
    await t.app.open(_key('color.confirmDelete'));
    expect(t.app.h.backend.to(P.colorProfile).map((r) => r.method), ['DELETE']);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(find.text('Rang profili o‘chirildi.'), findsNothing);
  });

  testWidgets('as the app ships: the profile page reads no colour profile, and its card and hint promise none', (
    tester,
  ) async {
    final t = _App(tester, colorProfile: false);
    await t.start(at: AtlasRoutes.profile, versionOn: false);
    expect(t.app.h.backend.calls(P.colorProfile), 0);
    final completion = _key('profile.completion');
    await tester.scrollUntilVisible(completion, 200, scrollable: find.byType(Scrollable).first);
    expect(find.descendant(of: completion, matching: find.textContaining('/ 4')), findsOneWidget);
    expect(find.descendant(of: completion, matching: find.textContaining('rang profili')), findsNothing);
    await t.reveal('profile.color');
    expect(find.descendant(of: _key('profile.color'), matching: find.text(_notice)), findsOneWidget);
    await t.go(AtlasRoutes.profileColor);
    expect(_key('color.disabled'), findsOneWidget);
    expect(find.textContaining('selfi'), findsNothing);
    expect(t.app.h.backend.calls(P.colorProfile), 0);
  });

  testWidgets('switched on again: opening the colour profile asks the server (at most every 30 s), the pill is back', (
    tester,
  ) async {
    final t = _App(tester);
    await t.start(at: AtlasRoutes.profile);
    await t.go(AtlasRoutes.profileColor);
    expect(t.app.h.backend.calls(_version), 0, reason: 'nothing is asked while it is on');
    expect(t.enabled('color.analyze'), isTrue);

    t.switchOff();
    await t.go(AtlasRoutes.profile);
    await t.go(AtlasRoutes.profileColor);
    expect(t.app.h.backend.calls(_version), 0, reason: 'just learned: not asked again within 30 s');
    expect(_key('color.analyze'), findsNothing);
    expect(_key('color.disabled'), findsOneWidget);

    t.clock = t.clock.add(const Duration(seconds: 30));
    await t.go(AtlasRoutes.profile);
    await t.go(AtlasRoutes.profileColor);
    expect(t.app.h.backend.calls(_version), 1);
    expect(_key('color.disabled'), findsNothing);
    expect(t.enabled('color.analyze'), isTrue);
  });

  testWidgets('a pull-to-refresh of the colour profile asks again (after 30 s) and the pill is back', (tester) async {
    final t = _App(tester);
    t.app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson())]);
    await t.start();
    t.switchOff();
    t.clock = t.clock.add(const Duration(seconds: 30));
    unawaited(t.app.container.read(colorProfileProvider.notifier).refresh());
    await t.app.settle();
    expect(t.app.h.backend.calls(_version), 1);
    await t.reveal('color.reanalyze');
    expect(_key('color.disabled'), findsNothing);
    expect(t.enabled('color.reanalyze'), isTrue);
  });

  testWidgets('the selfie page showing while off: it comes back by itself (asked every 30 s)', (tester) async {
    final t = _App(tester);
    await t.start(at: AtlasRoutes.profile);
    t.switchOff();
    await t.go(AtlasRoutes.profileColorAnalyze);
    await t.reveal('selfie.gallery');
    expect(_key('selfie.disabled'), findsOneWidget);
    expect(t.app.h.backend.calls(_version), 0);
    t.clock = t.clock.add(const Duration(seconds: 30));
    await tester.pump(const Duration(seconds: 30));
    await t.app.settle();
    expect(t.app.h.backend.calls(_version), 1);
    expect(_key('selfie.disabled'), findsNothing);
    expect(t.enabled('selfie.gallery'), isTrue);
  });

  testWidgets('a failed analysis while the section goes off: the notice says why "Qayta urinish" is disabled', (
    tester,
  ) async {
    final t = _App(tester);
    t.app.h.backend.script(P.analyze, [JsonReply(503, errorBody('ANALYSIS_UNAVAILABLE'))]);
    await t.start(at: AtlasRoutes.profileColorAnalyze);
    await t.app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.failed'), findsOneWidget);
    t.switchOff();
    await t.app.settle();
    expect(_key('selfie.disabled'), findsOneWidget);
    expect(t.enabled('selfie.retry'), isFalse);
  });

  testWidgets('a lost analysis while the section goes off: the notice says why "Qayta tahlil qilish" is disabled', (
    tester,
  ) async {
    final t = _App(tester);
    t.app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await t.start(at: AtlasRoutes.profileColorAnalyze);
    await t.app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.unknown'), findsOneWidget);
    t.switchOff();
    await t.app.settle();
    await t.reveal('selfie.analyseAgain');
    expect(_key('selfie.disabled'), findsOneWidget);
    expect(t.enabled('selfie.analyseAgain'), isFalse);
    expect(t.app.h.backend.calls(P.analyze), 1);
  });

  testWidgets('switched off while the photo is prepared: nothing sent, back at the start under the notice', (
    tester,
  ) async {
    final picker = _PickerWith();
    final t = _App(tester, picker: picker);
    await t.start(at: AtlasRoutes.profileColorAnalyze);
    picker.during = t.switchOff;
    await t.app.reveal(_key('selfie.gallery'));
    expect(_key('selfie.consent'), findsOneWidget, reason: 'not stuck on "preparing" with back blocked');
    expect(_key('selfie.disabled'), findsOneWidget);
    expect(t.app.h.backend.calls(P.analyze), 0);
    expect(tester.widget<RoundIconButton>(_key('selfie.back')).onPressed, isNotNull, reason: 'back works');
  });

  testWidgets('the selfie page opened while off: the notice, both pills disabled, nothing sent', (tester) async {
    final t = _App(tester);
    await t.start(at: AtlasRoutes.profile);
    t.switchOff();
    await t.go(AtlasRoutes.profileColorAnalyze);
    await t.reveal('selfie.gallery');
    expect(_key('selfie.disabled'), findsOneWidget);
    await t.reveal('selfie.camera');
    expect(t.enabled('selfie.camera'), isFalse);
    await t.reveal('selfie.gallery');
    expect(t.enabled('selfie.gallery'), isFalse);
    expect(t.app.h.backend.calls(P.analyze), 0);
  });

  for (final (w, h, scale) in [(320.0, 568.0, 1.0), (320.0, 568.0, 1.6)]) {
    testWidgets(
      '$w×$h at text $scale while off: the notice and the delete are in view, the hint in reach; the selfie page holds',
      (tester) async {
        tester.view.physicalSize = Size(w * 3, h * 3);
        tester.view.devicePixelRatio = 3;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final t = _App(tester);
        await t.start(at: AtlasRoutes.profile);
        t.switchOff();
        await t.go(AtlasRoutes.profileColor);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.text(_notice)).top, greaterThanOrEqualTo(0));
        await tester.ensureVisible(find.textContaining('ishlatilmaydi'));
        await tester.pump();
        expect(tester.getRect(find.textContaining('ishlatilmaydi')).bottom, lessThanOrEqualTo(h + 0.5));
        expect(_key('color.delete').hitTestable(), findsOneWidget);
        await t.go(AtlasRoutes.profileColorAnalyze);
        expect(tester.takeException(), isNull);
        await t.reveal('selfie.gallery');
        expect(tester.takeException(), isNull);
      },
    );
  }
}
