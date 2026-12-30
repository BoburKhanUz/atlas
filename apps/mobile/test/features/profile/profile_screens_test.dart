import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/features/auth/presentation/sign_in_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/delete_account_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_edit_screen.dart';
import 'package:atlas_mobile/features/profile/presentation/selfie_analysis_screen.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../wardrobe/wardrobe_fixtures.dart';
import 'profile_fixtures.dart';

class ProfileApp {
  ProfileApp(this.tester, {FakePicker? picker, this.colorProfile = true})
    : picker = picker ?? FakePicker(result: photo('selfie.jpg'));
  final WidgetTester tester;
  final FakePicker picker;

  /// The colour profile's switch when the app starts (it ships off).
  final bool colorProfile;
  final h = SessionHarness(stored: livePair(1));
  late final ProviderContainer container;
  GoRouter get router => container.read(routerProvider);

  /// Opens the app and goes to [at]; null stays where it opened.
  ///
  /// With [realUpdateCheck], the start check asks the backend
  /// (GET /api/v1/app/version), whose answer sets the feature switches. With
  /// [consentRequired] null the consent check asks it too (GET /api/v1/auth/me).
  Future<void> start({
    String? at = AtlasRoutes.profile,
    List<Override> overrides = const [],
    bool realUpdateCheck = false,
    bool? consentRequired = false,
  }) async {
    h.backend.handlers.putIfAbsent(
      P.profile,
      () =>
          (r) => r.method == 'GET' ? JsonReply(200, profileJson()) : JsonReply(200, patchResponseJson()),
    );
    if (!h.backend.scripts.containsKey(P.colorProfile)) {
      h.backend.script(P.colorProfile, [JsonReply(200, notAnalysedJson())]);
    }
    if (!h.backend.scripts.containsKey(P.analyze)) {
      h.backend.script(P.analyze, [JsonReply(200, analysisJson())]);
    }
    if (!h.backend.scripts.containsKey(P.account)) {
      h.backend.script(P.account, [
        JsonReply(200, {'ok': true}),
      ]);
    }
    container = ProviderContainer(
      overrides: [
        ...appOverrides(
          h,
          realUpdateCheck: realUpdateCheck,
          consentRequired: consentRequired,
          colorProfile: colorProfile,
        ),
        photoPickerProvider.overrideWithValue(picker),
        imagePreparerProvider.overrideWithValue(ImagePreparer(StubCompressor(), run: inPlace)),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
    if (at == null) return;
    // The profile is opened over the tabs, as its round button does.
    if (at == AtlasRoutes.profile) {
      unawaited(router.push(at));
      await tester.pump(const Duration(seconds: 1));
    } else {
      router.go(at);
    }
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  Future<void> open(Finder f) async {
    await tap(f);
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  /// Scrolls the screen's innermost vertical list (not a text field's own
  /// horizontal one) until [f] is built, then taps it.
  Future<void> reveal(Finder f) async {
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
    await tester.scrollUntilVisible(f, 200, scrollable: list);
    await tap(f);
  }
}

void main() {
  testWidgets('profile: a failed refresh keeps the profile and says so, with a retry', (tester) async {
    final app = ProfileApp(tester);
    await app.start();
    expect(find.text('Aziza'), findsOneWidget);
    final ok = app.h.backend.handlers[P.profile]!;
    app.h.backend.handlers[P.profile] = (_) => JsonReply(500, errorBody('INTERNAL'));
    unawaited(app.container.read(profileProvider.notifier).refresh());
    await app.settle();
    expect(find.text('Aziza'), findsOneWidget);
    expect(find.byKey(const Key('refreshFailed')), findsOneWidget);
    app.h.backend.handlers[P.profile] = ok;
    await app.tap(find.byKey(const Key('refreshFailed.retry')));
    expect(find.byKey(const Key('refreshFailed')), findsNothing);
  });

  testWidgets('profile: name, email, how much is filled in, the colour profile, logout and delete entries', (
    tester,
  ) async {
    final app = ProfileApp(tester);
    await app.start();
    expect(find.text('Aziza'), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Text && w.data?.replaceAll('\u200B', '') == 'a@test.local'),
      findsOneWidget,
    );
    final style = find.byKey(const Key('profile.style'));
    await tester.scrollUntilVisible(style, 200, scrollable: find.byType(Scrollable).first);
    expect(find.descendant(of: style, matching: find.textContaining('/ 5')), findsOneWidget);
    expect(find.byKey(const Key('profile.color')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('profile.delete')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const Key('profile.logout')), findsOneWidget);
  });

  testWidgets('edit: change name + a colour → one PATCH → back to the profile with server truth', (tester) async {
    final app = ProfileApp(tester);
    var patched = false;
    app.h.backend.handlers[P.profile] = (r) {
      if (r.method == 'PATCH') {
        patched = true;
        return JsonReply(200, patchResponseJson());
      }
      return JsonReply(200, patched ? profileJson(name: 'Dilnoza') : profileJson());
    };
    await app.start();
    await tester.scrollUntilVisible(
      find.byKey(const Key('profile.edit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.open(find.byKey(const Key('profile.edit')));
    expect(find.byType(ProfileEditScreen), findsOneWidget);
    await tester.enterText(find.byKey(const Key('profileEdit.name')), 'Dilnoza');
    await app.settle();
    await app.reveal(find.byKey(const Key('profileEdit.likedColor.black')));
    await tester.scrollUntilVisible(
      find.byKey(const Key('profileEdit.bodyNote')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const Key('profileEdit.bodyNote')), findsOneWidget, reason: 'body fields: honest note');
    await app.tap(find.byKey(const Key('profileEdit.save')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ProfileEditScreen), findsNothing);
    expect(app.h.backend.to(P.profile).where((r) => r.method == 'PATCH'), hasLength(1));
    // The editor pops once the server's profile was read back.
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await tester.scrollUntilVisible(find.text('Dilnoza'), -200, scrollable: find.byType(Scrollable).first);
    expect(find.text('Dilnoza'), findsOneWidget);
  });

  testWidgets('edit: a failed save keeps the edits and offers Retry', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.handlers[P.profile] = (r) =>
        r.method == 'PATCH' ? TransportFailure(DioExceptionType.connectionError) : JsonReply(200, profileJson());
    await app.start();
    await tester.scrollUntilVisible(
      find.byKey(const Key('profile.edit')),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await app.open(find.byKey(const Key('profile.edit')));
    await tester.enterText(find.byKey(const Key('profileEdit.name')), 'Dilnoza');
    await app.settle();
    await app.tap(find.byKey(const Key('profileEdit.save')));
    expect(find.byKey(const Key('profileEdit.failure')), findsOneWidget);
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(find.text('Dilnoza'), findsOneWidget);
  });

  testWidgets('colour: not analysed → consent (no picker yet) → camera → progress → result', (tester) async {
    final app = ProfileApp(tester);
    await app.start(at: AtlasRoutes.profileColor);
    expect(find.byKey(const Key('color.notAnalysed')), findsOneWidget);
    await app.open(find.text('Selfi orqali aniqlash'));
    expect(find.byType(SelfieAnalysisScreen), findsOneWidget);
    expect(find.byKey(const Key('selfie.consent')), findsOneWidget);
    expect(find.textContaining('serverda saqlanmaydi'), findsOneWidget);
    expect(find.textContaining('«Rang profili» sahifasida o‘chirishingiz mumkin'), findsOneWidget);
    expect(find.textContaining('tashqi AI xizmatiga yuborilmaydi'), findsOneWidget);
    expect(app.picker.calls, isEmpty, reason: 'no permission prompt before consent');
    app.h.backend.gates[P.analyze] = Gate();
    await app.reveal(find.byKey(const Key('selfie.camera')));
    expect(find.byKey(const Key('selfie.progress')), findsOneWidget);
    app.h.backend.gates[P.analyze]!.open();
    await app.settle();
    expect(find.byKey(const Key('selfie.done')), findsOneWidget);
    expect(find.textContaining('Ishonch: 82%'), findsOneWidget);
    expect(find.byKey(const Key('color.disclaimer')), findsOneWidget);
    expect(app.picker.selfies, [true]);
  });

  testWidgets('selfie: a picker failure shows a message, the user can try again or leave', (tester) async {
    final app = ProfileApp(
      tester,
      picker: FakePicker(error: PlatformException(code: 'camera_unavailable')),
    );
    await app.start(at: AtlasRoutes.profileColor);
    await app.open(find.text('Selfi orqali aniqlash'));
    await app.reveal(find.byKey(const Key('selfie.camera')));
    expect(find.byKey(const Key('selfie.pickFailed')), findsOneWidget);
    expect(
      find.ancestor(
        of: find.byKey(const Key('selfie.pickFailed')),
        matching: find.byWidgetPredicate((w) => w is Semantics && w.properties.liveRegion == true),
      ),
      findsOneWidget,
      reason: 'announced to screen readers',
    );
    expect(find.byKey(const Key('selfie.consent')), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(find.byKey(const Key('selfie.gallery'))).onPressed, isNotNull);
    expect(app.h.backend.calls(P.analyze), 0);
    await tester.binding.handlePopRoute(); // the system back button
    await app.settle();
    expect(find.byType(SelfieAnalysisScreen), findsNothing);
  });

  testWidgets('colour: analysed state with palettes; low-confidence warning on a weak result', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson())]);
    app.h.backend.script(P.analyze, [JsonReply(200, analysisJson(confidence: 0.1))]);
    await app.start(at: AtlasRoutes.profileColor);
    expect(find.byKey(const Key('color.analysed')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('color.season'))).data, 'Kuz');
    expect(find.text('Zaytun'), findsOneWidget);
    await app.reveal(find.byKey(const Key('color.reanalyze')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    await app.reveal(find.byKey(const Key('selfie.gallery')));
    expect(find.byKey(const Key('color.lowConfidence')), findsOneWidget);
  });

  testWidgets(
    'colour (4.3): no season → says it could not be determined; delete asks first, then shows "not analysed"',
    (tester) async {
      final app = ProfileApp(tester);
      app.h.backend.script(P.colorProfile, [
        JsonReply(200, {
          'status': 'analyzed',
          'colorProfile': {
            ...colorCore(),
            'season': null,
            'undertone': 'unknown',
            'recommendedColors': <String>[],
            'neutralColors': <String>[],
            'cautionColors': <String>[],
            'confidence': 0.2,
            'undertoneConfidence': 0.1,
            'secondarySeason': null,
            'secondaryConfidence': null,
          },
          'disclaimer': disclaimer,
        }),
        JsonReply(200, {'ok': true}),
      ]);
      await app.start(at: AtlasRoutes.profileColor);
      expect(tester.widget<Text>(find.byKey(const Key('color.season'))).data, 'Aniqlanmadi');
      expect(find.byKey(const Key('color.noSeason')), findsOneWidget);
      expect(find.bySemanticsLabel('Ton: aniqlanmadi'), findsOneWidget);
      await app.tap(find.byKey(const Key('color.delete')));
      expect(find.text('Rang profilini o‘chirasizmi?'), findsOneWidget);
      expect(
        app.h.backend.to(P.colorProfile).where((r) => r.method == 'DELETE'),
        isEmpty,
        reason: 'nothing before confirming',
      );
      await app.tap(find.byKey(const Key('color.confirmDelete')));
      expect(app.h.backend.to(P.colorProfile).where((r) => r.method == 'DELETE'), hasLength(1));
      expect(find.byKey(const Key('color.notAnalysed')), findsOneWidget);
      expect(find.text('Rang profili o‘chirildi. Selfi orqali qayta aniqlashingiz mumkin.'), findsOneWidget);
    },
  );

  testWidgets('colour (4.3): a secondary season is shown as the close alternative', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.colorProfile, [
      JsonReply(200, {
        'status': 'analyzed',
        'colorProfile': {
          ...colorCore(),
          'confidence': 0.6,
          'undertoneConfidence': 0.5,
          'secondarySeason': 'spring',
          'secondaryConfidence': 0.3,
        },
        'disclaimer': disclaimer,
      }),
    ]);
    await app.start(at: AtlasRoutes.profileColor);
    expect(find.text('Yaqin variant: Bahor'), findsOneWidget);
  });

  test('colour (4.3): server rejections become specific advice', () {
    ApiHttpFailure f(String code, [String? reason]) => ApiHttpFailure(
      statusCode: 422,
      code: ApiErrorCode.fromWire(code),
      fieldErrors: [if (reason != null) FieldError('reason', reason)],
    );
    expect(serverRejection(f('PHOTO_QUALITY_TOO_LOW', 'blurry')), contains('xira'));
    expect(serverRejection(f('PHOTO_QUALITY_TOO_LOW', 'too_dark')), contains('qorong‘i'));
    expect(serverRejection(f('PHOTO_QUALITY_TOO_LOW', 'overexposed')), contains('yorug‘'));
    expect(serverRejection(f('PHOTO_QUALITY_TOO_LOW', 'background')), contains('fon'));
    expect(serverRejection(f('PHOTO_QUALITY_TOO_LOW')), contains('sifati'));
    expect(serverRejection(f('SKIN_NOT_VISIBLE')), contains('yuz terisi'));
    expect(serverRejection(f('INVALID_IMAGE')), contains('tahlil qilib bo‘lmadi'));
    expect(serverRejection(null), contains('tahlil qilib bo‘lmadi'));
  });

  testWidgets('colour: a lost answer shows "unknown" with the server\'s current result', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
    await app.start(at: AtlasRoutes.profileColorAnalyze);
    app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson(season: 'winter'))]);
    await app.reveal(find.byKey(const Key('selfie.gallery')));
    expect(find.byKey(const Key('selfie.unknown')), findsOneWidget);
    expect(tester.widget<Text>(find.byKey(const Key('color.season'))).data, 'Qish');
    await tester.scrollUntilVisible(
      find.byKey(const Key('selfie.analyseAgain')),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.byKey(const Key('selfie.analyseAgain')), findsOneWidget);
    expect(app.h.backend.calls(P.analyze), 1);
  });

  testWidgets('delete: typed confirmation enables the button → deleted → sign-in says so', (tester) async {
    final app = ProfileApp(tester);
    await app.start(at: AtlasRoutes.profileDelete);
    expect(find.byKey(const Key('delete.explanation')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('delete.typed')),
      200,
      scrollable: find.descendant(of: find.byType(DeleteAccountScreen), matching: find.byType(Scrollable)).first,
    );
    expect(tester.widget<LooklyPillButton>(find.byKey(const Key('delete.confirm'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('delete.typed')), 'ochir');
    await app.settle();
    expect(tester.widget<LooklyPillButton>(find.byKey(const Key('delete.confirm'))).onPressed, isNull);
    // What a phone keyboard gives: a plain apostrophe, not U+2018.
    await tester.enterText(find.byKey(const Key('delete.typed')), "O'CHIRISH");
    await app.settle();
    await app.tap(find.byKey(const Key('delete.confirm')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(SignInScreen), findsOneWidget);
    expect(find.text('Hisobingiz o‘chirildi.'), findsOneWidget);
    expect(app.h.backend.calls(P.account), 1);
    expect(app.h.backend.calls(P.logout), 0);
  });

  testWidgets('delete: lost answer → unknown + "Tekshirish"; 404 then confirms', (tester) async {
    final app = ProfileApp(tester);
    app.h.backend.script(P.account, [
      TransportFailure(DioExceptionType.receiveTimeout),
      JsonReply(404, errorBody('NOT_FOUND')),
    ]);
    await app.start(at: AtlasRoutes.profileDelete);
    await tester.scrollUntilVisible(
      find.byKey(const Key('delete.typed')),
      200,
      scrollable: find.descendant(of: find.byType(DeleteAccountScreen), matching: find.byType(Scrollable)).first,
    );
    await tester.enterText(find.byKey(const Key('delete.typed')), 'O‘CHIRISH');
    await app.settle();
    await app.tap(find.byKey(const Key('delete.confirm')));
    expect(find.byKey(const Key('delete.unknown')), findsOneWidget);
    expect(app.h.backend.calls(P.account), 1);
    await app.tap(find.byKey(const Key('delete.check')));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('Hisobingiz o‘chirildi.'), findsOneWidget);
  });

  for (final (name, size, scale) in [
    ('small phone', const Size(320, 568), 1.0),
    ('2× text', const Size(375, 667), 2.0),
  ]) {
    testWidgets('layouts hold ($name): profile, edit, colour, consent, result, delete', (tester) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = ProfileApp(tester);
      app.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson())]);
      await app.start();
      expect(tester.takeException(), isNull);
      for (final route in [
        AtlasRoutes.profileEdit,
        AtlasRoutes.profileColor,
        AtlasRoutes.profileColorAnalyze,
        AtlasRoutes.profileDelete,
      ]) {
        app.router.go(route);
        await tester.pump(const Duration(seconds: 1));
        await app.settle();
        expect(tester.takeException(), isNull, reason: route);
      }
      app.router.go(AtlasRoutes.profileColorAnalyze);
      await tester.pump(const Duration(seconds: 1));
      await app.settle();
      await app.reveal(find.byKey(const Key('selfie.gallery')));
      expect(find.byKey(const Key('selfie.done')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
