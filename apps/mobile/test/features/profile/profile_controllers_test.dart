import 'dart:async';
import 'dart:convert';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/language/app_language_controller.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/jpeg_sanitizer.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/profile/options.dart';
import 'package:atlas_mobile/core/profile/providers.dart';
import 'package:atlas_mobile/core/session/account_maybe_deleted.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/core/weather/data/city_store.dart';
import 'package:atlas_mobile/features/onboarding/data/onboarding_marker_store.dart';
import 'package:atlas_mobile/features/profile/data/color_profile_repository.dart';
import 'package:atlas_mobile/features/profile/domain/color_profile.dart';
import 'package:atlas_mobile/features/profile/presentation/color_profile_controller.dart';
import 'package:atlas_mobile/features/profile/presentation/delete_account_controller.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_edit_controller.dart';
import 'package:atlas_mobile/features/profile/presentation/selfie_analysis_controller.dart';
import 'package:atlas_mobile/features/profile/providers.dart';
import 'package:atlas_mobile/features/wardrobe/data/pending_upload_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import '../wardrobe/wardrobe_fixtures.dart';
import 'profile_fixtures.dart';

/// A compressor that honours the requested size: the output's frame says
/// the scaled dimensions (and carries device metadata to be stripped).
class ScalingCompressor implements ImageCompressor {
  ScalingCompressor(this.width, this.height);
  final int width;
  final int height;
  final requested = <int?>[];

  @override
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide}) async {
    requested.add(targetShortestSide);
    var w = width;
    var h = height;
    if (targetShortestSide != null) {
      final shortest = w < h ? w : h;
      w = (w * targetShortestSide / shortest).round();
      h = (h * targetShortestSide / shortest).round();
    }
    return withDeviceMetadata(withFrameSize(fixtureBytes('plain_landscape.jpg'), w, h));
  }
}

/// Deletes once [answer] is in, whatever happens to the session meanwhile.
class _DeletesWhen extends ColorProfileRepository {
  _DeletesWhen(this.answer, super._client);
  final Future<void> answer;

  @override
  Future<void> delete() => answer;
}

class Profile {
  Profile({ImageCompressor? compressor, FakePicker? picker, bool colorProfile = true, List<Override> extra = const []})
    : picker = picker ?? FakePicker(result: photo('selfie.jpg')) {
    c = ProviderContainer(
      overrides: [
        ...appOverrides(h, colorProfile: colorProfile),
        photoPickerProvider.overrideWithValue(this.picker),
        imagePreparerProvider.overrideWithValue(ImagePreparer(compressor ?? StubCompressor())),
        ...extra,
      ],
    );
    addTearDown(c.dispose);
    h.backend.handlers[P.profile] = (r) =>
        r.method == 'GET' ? profileReply : patchReplies[(patches++).clamp(0, patchReplies.length - 1)];
    h.backend.script(P.colorProfile, [JsonReply(200, notAnalysedJson())]);
    h.backend.script(P.analyze, [JsonReply(200, analysisJson())]);
    h.backend.script(P.account, [
      JsonReply(200, {'ok': true}),
    ]);
  }

  final h = SessionHarness(stored: pair(1));
  final FakePicker picker;
  late final ProviderContainer c;
  FakeReply profileReply = JsonReply(200, profileJson());
  var patchReplies = <FakeReply>[JsonReply(200, patchResponseJson())];
  var patches = 0;

  List<SentRequest> get patchRequests => h.backend.to(P.profile).where((r) => r.method == 'PATCH').toList();
  List<SentRequest> get profileReads => h.backend.to(P.profile).where((r) => r.method == 'GET').toList();

  Future<void> start() async {
    await h.session.restore();
  }

  Future<ProfileEditController> editor() async {
    c.listen(profileEditControllerProvider, (_, _) {});
    for (var i = 0; i < 20 && c.read(profileEditControllerProvider).status == ProfileEditStatus.loading; i++) {
      await pumpEventQueue();
    }
    return c.read(profileEditControllerProvider.notifier);
  }

  ProfileEditState get edit => c.read(profileEditControllerProvider);
}

void main() {
  // Deletion clears the in-memory image cache (always present in the app).
  TestWidgetsFlutterBinding.ensureInitialized();

  group('profile edit', () {
    test('GET → draft; one PATCH with the exact changes; then GET again (server truth)', () async {
      final p = Profile();
      await p.start();
      final e = await p.editor();
      expect(p.edit.original!.name, 'Aziza');
      expect(p.edit.original!.favoriteColors, {ColorOption.navy, ColorOption.white});
      p.profileReply = JsonReply(200, profileJson(name: 'Dilnoza', favoriteColors: const ['navy']));
      e.edit((d) => d.withName(' Dilnoza ').toggleFavoriteColor(ColorOption.white));
      await e.save();
      expect(p.patchRequests.map((r) => jsonDecode(r.bodyText)), [
        {
          'name': 'Dilnoza',
          'preferences': {
            'favoriteColors': ['navy'],
          },
        },
      ]);
      expect(p.profileReads, hasLength(2), reason: 'load + re-read after the save');
      expect(p.edit.status, ProfileEditStatus.saved);
      expect(p.edit.original!.name, 'Dilnoza');
      expect(p.c.read(profileProvider).profile!.name, 'Dilnoza', reason: 'the profile tab shows server truth');
    });

    test('nothing changed → no request', () async {
      final p = Profile();
      await p.start();
      final e = await p.editor();
      await e.save();
      expect(p.edit.status, ProfileEditStatus.saved);
      expect(p.patchRequests, isEmpty);
    });

    test('invalid draft (name cleared) → nothing sent', () async {
      final p = Profile();
      await p.start();
      final e = await p.editor();
      e.edit((d) => d.withName('  '));
      await e.save();
      expect(p.patchRequests, isEmpty);
    });

    test('failure → edits kept; Retry sends the same body once; never automatically', () async {
      final p = Profile()
        ..patchReplies = [TransportFailure(DioExceptionType.connectionError), JsonReply(200, patchResponseJson())];
      await p.start();
      final e = await p.editor();
      e.edit((d) => d.togglePreferredStyle(StyleOption.minimal));
      await e.save();
      expect(p.edit.status, ProfileEditStatus.failed);
      expect(p.edit.draft!.preferredStyles, contains(StyleOption.minimal));
      expect(p.patchRequests, hasLength(1));
      await e.save();
      expect(p.edit.status, ProfileEditStatus.saved);
      expect(p.patchRequests.map((r) => r.bodyText).toSet(), hasLength(1), reason: 'same body');
    });

    test('double tap → one PATCH', () async {
      final p = Profile();
      await p.start();
      final e = await p.editor();
      e.edit((d) => d.withName('Dilnoza'));
      p.h.backend.gates[P.profile] = Gate();
      final a = e.save();
      final b = e.save();
      await pumpEventQueue();
      p.h.backend.gates[P.profile]!.open();
      await Future.wait([a, b]);
      expect(p.patchRequests, hasLength(1));
    });

    test('401 → refresh → the PATCH is re-sent once', () async {
      final p = Profile()
        ..patchReplies = [JsonReply(401, errorBody('UNAUTHORIZED')), JsonReply(200, patchResponseJson())];
      await p.start();
      final e = await p.editor();
      p.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
      e.edit((d) => d.withName('Dilnoza'));
      await e.save();
      expect(p.edit.status, ProfileEditStatus.saved);
      expect(p.patchRequests.map((r) => r.header('Authorization')), ['Bearer ${access(1)}', 'Bearer ${access(2)}']);
    });

    test('a terminal session error discards the edits', () async {
      final p = Profile()..patchReplies = [JsonReply(401, errorBody('UNAUTHORIZED'))];
      await p.start();
      final e = await p.editor();
      p.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
      e.edit((d) => d.withName('Dilnoza'));
      await e.save();
      expect(p.edit.status, ProfileEditStatus.loadFailed);
      expect(p.edit.draft, isNull);
    });

    test('the generated contract hides the body fields (gender, height, fit): never read, never sent', () async {
      final p = Profile();
      await p.start();
      final e = await p.editor();
      e.edit((d) => d.withName('Dilnoza'));
      await e.save();
      final body = jsonDecode(p.patchRequests.single.bodyText) as Map;
      expect(body.containsKey('profile'), isFalse);
    });

    test('a 200 whose body is not the contract\'s answer is a failure, not "saved"', () async {
      final p = Profile()
        ..patchReplies = [
          JsonReply(200, {'ok': true}),
        ];
      await p.start();
      final e = await p.editor();
      e.edit((d) => d.withName('Dilnoza'));
      await e.save();
      expect(p.edit.status, ProfileEditStatus.failed);
      expect(p.edit.failure, isA<UnexpectedResponseFailure>());
      expect(p.edit.draft!.name, 'Dilnoza');
    });

    group('birth date (M8.4)', () {
      // 8 December 2026, 22:00 in Tashkent (17:00 UTC).
      final clock = birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 8, 17));

      test('read as a calendar date; set, changed and cleared each send only "birthDate"', () async {
        final p = Profile(extra: [clock])..profileReply = JsonReply(200, profileJson(birthDate: '1998-03-15'));
        await p.start();
        final e = await p.editor();
        expect(p.edit.original!.birthDate, DateTime(1998, 3, 15));
        expect(p.edit.draft!.birthDate, DateTime(1998, 3, 15));

        e.edit((d) => d.withBirthDate(DateTime(2000, 1, 2)));
        await e.save();
        e.edit((d) => d.withBirthDate(null));
        await e.save();
        expect(p.patchRequests.map((r) => jsonDecode(r.bodyText)), [
          {'birthDate': '2000-01-02'},
          {'birthDate': null},
        ]);
      });

      test('none before → one picked is sent; the same day again (any time of day) sends nothing', () async {
        final p = Profile(extra: [clock]);
        await p.start();
        final e = await p.editor();
        expect(p.edit.original!.birthDate, isNull);
        e.edit((d) => d.withBirthDate(DateTime(1990, 12, 31)));
        expect(e.state.draft!.patchFrom(p.edit.original!), {'birthDate': '1990-12-31'});

        final q = Profile(extra: [clock])..profileReply = JsonReply(200, profileJson(birthDate: '1990-12-31'));
        await q.start();
        final f = await q.editor();
        f.edit((d) => d.withBirthDate(DateTime(1990, 12, 31, 23, 59)));
        await f.save();
        expect(q.patchRequests, isEmpty);
        expect(q.edit.status, ProfileEditStatus.saved);
      });

      test('under 13 today in Tashkent → nothing sent; 13 today → sent', () async {
        final p = Profile(extra: [clock]);
        await p.start();
        final e = await p.editor();
        // 13 tomorrow (9 December): refused here, as the server would.
        e.edit((d) => d.withBirthDate(DateTime(2013, 12, 9)));
        expect(e.tooYoung(p.edit.draft!), isTrue);
        await e.save();
        expect(p.patchRequests, isEmpty);
        expect(p.edit.status, ProfileEditStatus.editing);

        e.edit((d) => d.withBirthDate(DateTime(2013, 12, 8)));
        expect(e.tooYoung(p.edit.draft!), isFalse);
        await e.save();
        expect(jsonDecode(p.patchRequests.single.bodyText), {'birthDate': '2013-12-08'});
      });

      test('a stored date that reads under 13 (device clock behind) does not block other changes', () async {
        // The server accepted 2013-12-08 (13 on 8 December 2026); the phone's
        // clock says 1 June 2026, so the stored date looks under 13 here.
        final behind = birthDateClockProvider.overrideWithValue(() => DateTime.utc(2026, 6, 1, 7));
        final p = Profile(extra: [behind])..profileReply = JsonReply(200, profileJson(birthDate: '2013-12-08'));
        await p.start();
        final e = await p.editor();
        expect(e.tooYoung(p.edit.draft!), isFalse, reason: 'unchanged: the server already accepted it');
        e.edit((d) => d.withName('Dilnoza'));
        await e.save();
        expect(jsonDecode(p.patchRequests.single.bodyText), {'name': 'Dilnoza'});

        e.edit((d) => d.withBirthDate(DateTime(2013, 12, 9)));
        expect(e.tooYoung(p.edit.draft!), isTrue, reason: 'a changed date is checked');
      });

      test("the server's refusal on birthDate is the field's message; other refusals are not", () async {
        const message = 'Lookly’dan 13 yoshdan boshlab foydalanish mumkin.';
        final p = Profile(extra: [clock])
          ..patchReplies = [
            JsonReply(
              400,
              errorBody(
                'VALIDATION_ERROR',
                details: [
                  {'path': 'birthDate', 'message': message},
                ],
              ),
            ),
            JsonReply(
              400,
              errorBody(
                'VALIDATION_ERROR',
                details: [
                  {'path': 'name', 'message': 'Ism juda uzun.'},
                ],
              ),
            ),
          ];
        await p.start();
        final e = await p.editor();
        e.edit((d) => d.withBirthDate(DateTime(2000, 1, 1)));
        await e.save();
        expect(p.edit.status, ProfileEditStatus.failed);
        expect(p.edit.birthDateError, message);
        expect(p.edit.draft!.birthDate, DateTime(2000, 1, 1), reason: 'the edit is kept');

        await e.save();
        expect(p.edit.birthDateError, isNull);
      });
    });
  });

  group('selfie preparation', () {
    test('a 4000×3000 photo becomes a JPEG ≤ 1024 px with EXIF/GPS stripped', () async {
      final compressor = ScalingCompressor(4000, 3000);
      final source = withFrameSize(fixtureBytes('plain_landscape.jpg'), 4000, 3000);
      final prepared = await ImagePreparer(compressor).prepare(source, maxSide: selfieMaxSide);
      expect(prepared.width, lessThanOrEqualTo(1024));
      expect(prepared.height, lessThanOrEqualTo(1024));
      expect(prepared.width > prepared.height ? prepared.width : prepared.height, 1024);
      expect(prepared.bytes.sublist(0, 2), [0xFF, 0xD8], reason: 'JPEG');
      expect(JpegSanitizer.strip(prepared.bytes), prepared.bytes, reason: 'nothing left to strip');
      expect(containsBytes(prepared.bytes, 'GPS'.codeUnits), isFalse);
      expect(containsBytes(prepared.bytes, 'Exif'.codeUnits), isFalse);
    });

    test('the default (wardrobe) cap stays 4096', () async {
      final compressor = ScalingCompressor(5000, 2500);
      final source = withFrameSize(fixtureBytes('plain_landscape.jpg'), 5000, 2500);
      final prepared = await ImagePreparer(compressor).prepare(source);
      expect(prepared.width, 4096);
      expect(compressor.requested.first, 2048);
    });
  });

  group('selfie analysis', () {
    Future<(Profile, SelfieAnalysisController)> start({FakePicker? picker}) async {
      final p = Profile(picker: picker);
      await p.start();
      p.c.listen(selfieAnalysisControllerProvider, (_, _) {});
      return (p, p.c.read(selfieAnalysisControllerProvider.notifier));
    }

    SelfieAnalysisState of(Profile p) => p.c.read(selfieAnalysisControllerProvider);

    test('consent first: nothing is picked until the user chooses; camera prefers the front camera', () async {
      final (p, s) = await start();
      expect(of(p).phase, SelfiePhase.consent);
      expect(p.picker.calls, isEmpty);
      await s.pick(PhotoSource.camera);
      expect(p.picker.calls, [PhotoSource.camera]);
      expect(p.picker.selfies, [true]);
    });

    test('success: ONE multipart POST of a JPEG; the result (with confidence) is shown and becomes current', () async {
      final (p, s) = await start();
      await s.pick(PhotoSource.gallery);
      expect(p.picker.selfies, [true]);
      expect(of(p).phase, SelfiePhase.done);
      expect(of(p).result!.profile.confidence, 0.82);
      final post = p.h.backend.to(P.analyze).single;
      expect(post.header('Content-Type').toString(), startsWith('multipart/form-data'));
      expect(post.bodyText, contains('image/jpeg'));
      expect(p.c.read(colorProfileProvider).current, isA<Analysed>());
    });

    test('lost answer → UNKNOWN: no re-send; GET /color-profile once; server truth shown as such', () async {
      final (p, s) = await start();
      p.h.backend.script(P.analyze, [TransportFailure(DioExceptionType.receiveTimeout)]);
      p.h.backend.script(P.colorProfile, [
        JsonReply(200, analysedJson(season: 'winter', analyzedAt: '2026-09-01T10:00:00.000Z')),
      ]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.unknown);
      expect(p.h.backend.calls(P.analyze), 1);
      expect(p.h.backend.calls(P.colorProfile), 1);
      final current = of(p).serverCurrent! as Analysed;
      expect(current.profile.season, 'winter');
      expect(of(p).result, isNull, reason: 'never claimed as this attempt');
      expect(of(p).hasImage, isTrue);
      await s.analyse(); // explicit
      expect(p.h.backend.calls(P.analyze), 2);
    });

    test('5xx → unknown; 422 → rejected (new photo); 4xx → failed with an explicit retry', () async {
      final (p, s) = await start();
      p.h.backend.script(P.analyze, [JsonReply(500, errorBody('INTERNAL'))]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.unknown);
      s.restart();
      p.h.backend.script(P.analyze, [JsonReply(422, errorBody('INVALID_IMAGE'))]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.rejected);
      s.restart();
      p.h.backend.script(P.analyze, [JsonReply(400, errorBody('BAD_REQUEST')), JsonReply(200, analysisJson())]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.failed);
      await s.analyse();
      expect(of(p).phase, SelfiePhase.done);
    });

    test('401 → refresh → the analysis is re-sent once', () async {
      final (p, s) = await start();
      p.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
      p.h.backend.script(P.analyze, [JsonReply(401, errorBody('UNAUTHORIZED')), JsonReply(200, analysisJson())]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.done);
      expect(p.h.bearers(P.analyze), ['Bearer ${access(1)}', 'Bearer ${access(2)}']);
    });

    test('double tap → one POST', () async {
      final (p, s) = await start();
      p.h.backend.gates[P.analyze] = Gate();
      final a = s.pick(PhotoSource.gallery);
      final b = s.pick(PhotoSource.gallery);
      await pumpEventQueue();
      p.h.backend.gates[P.analyze]!.open();
      await Future.wait([a, b]);
      expect(p.h.backend.calls(P.analyze), 1);
    });

    test('permission denied → back to consent with an explanation; nothing sent', () async {
      final (p, s) = await start(picker: FakePicker(denied: true));
      await s.pick(PhotoSource.camera);
      expect(of(p).phase, SelfiePhase.consent);
      expect(of(p).denied, PhotoSource.camera);
      expect(p.h.backend.calls(P.analyze), 0);
    });

    test('any other picker failure → back to consent with a message; nothing sent; a new try works', () async {
      final picker = FakePicker(error: PlatformException(code: 'camera_unavailable'));
      final (p, s) = await start(picker: picker);
      await s.pick(PhotoSource.camera);
      expect(of(p).phase, SelfiePhase.consent);
      expect(of(p).pickFailed, isTrue);
      expect(p.h.backend.calls(P.analyze), 0);
      picker
        ..error = null
        ..result = photo('selfie.jpg');
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.done);
      expect(of(p).pickFailed, isFalse);
    });

    test('an unreadable photo → rejected before upload', () async {
      final (p, s) = await start(
        picker: FakePicker(result: PickedPhoto(Uint8List.fromList(List.filled(64, 1)), 'x.jpg')),
      );
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.rejected);
      expect(p.h.backend.calls(P.analyze), 0);
    });
  });

  group('account deletion', () {
    Future<(Profile, DeleteAccountController)> start() async {
      final p = Profile();
      await p.start();
      // Per-user data of u1 and of another user on this device.
      for (final u in ['u1', 'u2']) {
        p.h.kv.values[OnboardingMarkerStore.keyFor(u)] = 'completed';
        p.h.kv.values[PendingUploadStore.keyFor(u)] = 'r';
        p.h.kv.values[CityStore.keyFor(u)] = 'tashkent';
        p.h.kv.values[LocalUserData.reminderKey(u)] = '{"v":1,"enabled":true,"minutes":480,"cardDone":true}';
        p.h.kv.values[LocalUserData.languageSyncedKey(u)] = 'uz';
      }
      p.c.listen(deleteAccountControllerProvider, (_, _) {});
      return (p, p.c.read(deleteAccountControllerProvider.notifier));
    }

    DeleteAccountState of(Profile p) => p.c.read(deleteAccountControllerProvider);

    Map<String, String> left(Profile p) => Map.of(p.h.kv.values);

    /// What a deletion leaves: the other user's data and this phone's
    /// language (it belongs to the install, not to an account).
    Set<String> afterDeletion() => {...LocalUserData.keysFor('u2'), AppLanguageController.storageKey};

    test('the typed confirmation must match; otherwise nothing is sent', () async {
      final (p, d) = await start();
      await d.delete(typed: 'ochirish');
      await d.delete();
      expect(p.h.backend.calls(P.account), 0);
      expect(DeleteAccountController.confirmationMatches(' o‘chirish '), isTrue);
    });

    test('the confirmation accepts every apostrophe a phone keyboard produces', () {
      // ' (U+0027), ’ (U+2019), ‘ (U+2018), ʻ (U+02BB), ʼ (U+02BC), ` and ´.
      for (final apostrophe in ["'", '’', '‘', 'ʻ', 'ʼ', '`', '´']) {
        expect(DeleteAccountController.confirmationMatches('o${apostrophe}chirish'), isTrue, reason: apostrophe);
        expect(DeleteAccountController.confirmationMatches('O${apostrophe}CHIRISH'), isTrue, reason: apostrophe);
      }
      for (final wrong in ['ochirish', 'o chirish', 'o‘chiris', 'o‘‘chirish', '']) {
        expect(DeleteAccountController.confirmationMatches(wrong), isFalse, reason: wrong);
      }
    });

    test(
      '200 → deleted: tokens + this user\'s keys removed, another user\'s kept; signed out WITHOUT /auth/logout',
      () async {
        final (p, d) = await start();
        await d.delete(typed: 'O‘CHIRISH');
        expect(p.h.backend.calls(P.account), 1);
        expect(p.h.backend.calls(P.logout), 0);
        expect(p.h.session.state, const Unauthenticated(SignedOutReason.accountDeleted));
        expect(p.h.kv.stored, isNull, reason: 'tokens gone');
        expect(left(p).keys.toSet(), afterDeletion(), reason: 'only u2 data (and the phone\'s language) remains');
      },
    );

    test('404 → already deleted = deleted', () async {
      final (p, d) = await start();
      p.h.backend.script(P.account, [JsonReply(404, errorBody('NOT_FOUND'))]);
      await d.delete(typed: 'O‘CHIRISH');
      expect(p.h.session.state, const Unauthenticated(SignedOutReason.accountDeleted));
      expect(left(p).keys.toSet(), afterDeletion());
    });

    test('lost answer → UNKNOWN: nothing claimed or cleared; "Tekshirish" re-sends; 404 confirms', () async {
      final (p, d) = await start();
      p.h.backend.script(P.account, [
        TransportFailure(DioExceptionType.receiveTimeout),
        JsonReply(404, errorBody('NOT_FOUND')),
      ]);
      await d.delete(typed: 'O‘CHIRISH');
      expect(of(p).phase, DeletePhase.unknown);
      expect(p.h.session.state, isA<Authenticated>());
      expect(left(p).keys, containsAll(LocalUserData.keysFor('u1')));
      expect(p.h.backend.calls(P.account), 1, reason: 'no automatic retry');
      await d.delete(); // Tekshirish (no typing needed)
      expect(p.h.backend.calls(P.account), 2);
      expect(p.h.session.state, const Unauthenticated(SignedOutReason.accountDeleted));
    });

    test('a delete is marked "checking" only when it re-sends after a lost answer (the page keeps its card)', () async {
      final (p, d) = await start();
      p.h.backend.script(P.account, [
        TransportFailure(DioExceptionType.receiveTimeout),
        TransportFailure(DioExceptionType.receiveTimeout),
      ]);
      final gate = Gate();
      p.h.backend.gates[P.account] = gate;
      final first = d.delete(typed: 'O‘CHIRISH');
      await pumpEventQueue();
      expect((of(p).phase, of(p).checking), (DeletePhase.deleting, false));
      gate.open();
      await first;
      expect((of(p).phase, of(p).checking), (DeletePhase.unknown, false));

      final again = Gate();
      p.h.backend.gates[P.account] = again;
      final check = d.delete();
      await pumpEventQueue();
      expect((of(p).phase, of(p).checking), (DeletePhase.deleting, true));
      again.open();
      await check;
      expect((of(p).phase, of(p).checking), (DeletePhase.unknown, false));
    });

    test('5xx → unknown; 403 → failed (nothing deleted locally)', () async {
      final (p, d) = await start();
      p.h.backend.script(P.account, [JsonReply(500, errorBody('INTERNAL'))]);
      await d.delete(typed: 'O‘CHIRISH');
      expect(of(p).phase, DeletePhase.unknown);
      final (q, e) = await start();
      q.h.backend.script(P.account, [JsonReply(403, errorBody('FORBIDDEN'))]);
      await e.delete(typed: 'O‘CHIRISH');
      expect(of(q).phase, DeletePhase.failed);
      expect(q.h.session.state, isA<Authenticated>());
      expect(left(q).keys, containsAll(LocalUserData.keysFor('u1')));
    });

    // The page can go away while the DELETE is in flight (a maintenance or
    // update screen replaces it): the server's answer must still be acted on.
    for (final (answer, script, deleted) in [
      ('200', (SessionHarness h) {}, true),
      ('404', (SessionHarness h) => h.backend.script(P.account, [JsonReply(404, errorBody('NOT_FOUND'))]), true),
      (
        'a session that cannot be renewed',
        (SessionHarness h) {
          h.backend.script(P.account, [JsonReply(401, errorBody('UNAUTHORIZED'))]);
          h.backend.script(P.refresh, [JsonReply(401, errorBody('INVALID_TOKEN'))]);
        },
        false,
      ),
    ]) {
      test('the page closes during the DELETE, then $answer arrives: still acted on', () async {
        final p = Profile();
        await p.start();
        p.h.kv.values[OnboardingMarkerStore.keyFor('u1')] = 'completed';
        script(p.h);
        final page = p.c.listen(deleteAccountControllerProvider, (_, _) {});
        final d = p.c.read(deleteAccountControllerProvider.notifier);
        final gate = Gate();
        p.h.backend.gates[P.account] = gate;
        final run = d.delete(typed: 'O‘CHIRISH');
        await pumpEventQueue();
        page.close();
        await pumpEventQueue();
        gate.open();
        await run;
        await pumpEventQueue();
        expect(p.c.exists(deleteAccountControllerProvider), isFalse, reason: 'released once the request ended');
        if (deleted) {
          expect(p.h.session.state, const Unauthenticated(SignedOutReason.accountDeleted));
          expect(p.h.kv.values.containsKey(OnboardingMarkerStore.keyFor('u1')), isFalse);
        } else {
          expect(p.c.read(accountMaybeDeletedProvider), isTrue);
          expect(p.h.kv.values.containsKey(OnboardingMarkerStore.keyFor('u1')), isTrue);
        }
      });
    }

    // Busy and maintenance are answered before anything is deleted: a first
    // try says "not deleted" (try again), not "may be deleted". After a lost
    // answer they still leave the outcome unknown.
    // SESSION_BUSY is sent three times (the retry interceptor tries twice more).
    for (final (code, answers) in [('SESSION_BUSY', 3), ('MAINTENANCE', 1)]) {
      test('503 $code → failed (nothing deleted); during "Tekshirish" it stays unknown', () async {
        final (p, d) = await start();
        p.h.backend.script(P.account, [
          for (var i = 0; i < answers; i++) JsonReply(503, errorBody(code), headers: {'Retry-After': '1'}),
          TransportFailure(DioExceptionType.receiveTimeout),
          for (var i = 0; i < answers; i++) JsonReply(503, errorBody(code), headers: {'Retry-After': '1'}),
        ]);
        await d.delete(typed: 'O‘CHIRISH');
        expect(of(p).phase, DeletePhase.failed);
        expect(p.h.session.state, isA<Authenticated>());
        expect(left(p).keys, containsAll(LocalUserData.keysFor('u1')));
        await d.delete(typed: 'O‘CHIRISH');
        expect(of(p).phase, DeletePhase.unknown, reason: 'the answer was lost');
        await d.delete();
        expect(of(p).phase, DeletePhase.unknown, reason: 'a busy check says nothing about the lost one');
      });
    }

    test('double tap → one DELETE', () async {
      final (p, d) = await start();
      p.h.backend.gates[P.account] = Gate();
      final a = d.delete(typed: 'O‘CHIRISH');
      final b = d.delete(typed: 'O‘CHIRISH');
      await pumpEventQueue();
      p.h.backend.gates[P.account]!.open();
      await Future.wait([a, b]);
      expect(p.h.backend.calls(P.account), 1);
    });

    test('the session cannot be renewed during deletion → nothing claimed; sign-in says it may be deleted', () async {
      final (p, d) = await start();
      p.h.backend.script(P.account, [JsonReply(401, errorBody('UNAUTHORIZED'))]);
      p.h.backend.script(P.refresh, [JsonReply(401, errorBody('INVALID_TOKEN'))]);
      await d.delete(typed: 'O‘CHIRISH');
      expect(p.c.read(accountMaybeDeletedProvider), isTrue);
      expect(left(p).keys, containsAll(LocalUserData.keysFor('u1')), reason: 'not confirmed: not cleared');
    });

    for (final (where, script) in [
      ('the delete', (SessionHarness h) => h.backend.script(P.account, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))])),
      (
        'the refresh before it',
        (SessionHarness h) {
          h.backend.script(P.account, [JsonReply(401, errorBody('UNAUTHORIZED'))]);
          h.backend.script(P.refresh, [JsonReply(403, errorBody('ACCOUNT_BLOCKED'))]);
        },
      ),
    ]) {
      test(
        'a blocked account ($where answers ACCOUNT_BLOCKED): refused, not "may be deleted"; signed out as blocked',
        () async {
          final (p, d) = await start();
          script(p.h);
          await d.delete(typed: 'O‘CHIRISH');
          expect(of(p).phase, DeletePhase.failed, reason: 'the account exists: it is blocked');
          expect(p.c.read(accountMaybeDeletedProvider), isFalse);
          expect(p.h.session.state, const SessionExpired(SignedOutReason.blocked));
          expect(left(p).keys, containsAll(LocalUserData.keysFor('u1')), reason: 'nothing was deleted');
        },
      );
    }
  });

  test('session: endAfterAccountDeletion clears the tokens without /auth/logout', () async {
    final h = SessionHarness(stored: pair(1));
    await h.session.restore();
    await h.session.endAfterAccountDeletion();
    expect(h.session.state, const Unauthenticated(SignedOutReason.accountDeleted));
    expect(h.kv.stored, isNull);
    expect(h.backend.calls(P.logout), 0);
  });

  group('Phase 4.3 colour profile', () {
    Future<(Profile, SelfieAnalysisController)> start() async {
      final p = Profile();
      await p.start();
      p.c.listen(selfieAnalysisControllerProvider, (_, _) {});
      p.c.listen(colorProfileProvider, (_, _) {});
      return (p, p.c.read(selfieAnalysisControllerProvider.notifier));
    }

    SelfieAnalysisState of(Profile p) => p.c.read(selfieAnalysisControllerProvider);

    test('the analysis result carries undertone confidence and the secondary season', () async {
      final (p, s) = await start();
      p.h.backend.script(P.analyze, [
        JsonReply(200, {
          'colorProfile': {
            ...colorCore(season: 'spring'),
            'undertone': 'neutral_warm',
            'confidence': 0.62,
            'undertoneConfidence': 0.55,
            'secondarySeason': 'autumn',
            'secondaryConfidence': 0.21,
          },
          'disclaimer': disclaimer,
        }),
      ]);
      await s.pick(PhotoSource.gallery);
      final r = of(p).result!.profile;
      expect((r.season, r.undertone, r.confidence), ('spring', 'neutral_warm', 0.62));
      expect((r.undertoneConfidence, r.secondarySeason, r.secondaryConfidence), (0.55, 'autumn', 0.21));
    });

    test('GET carries the confidences too (null for profiles from before Phase 4.3)', () async {
      final p = Profile();
      p.h.backend.script(P.colorProfile, [
        JsonReply(200, {
          'status': 'analyzed',
          'colorProfile': {
            ...colorCore(),
            'confidence': 0.4,
            'undertoneConfidence': null,
            'secondarySeason': null,
            'secondaryConfidence': null,
          },
          'disclaimer': disclaimer,
        }),
      ]);
      await p.h.session.restore();
      final current = await p.c.read(colorProfileRepositoryProvider).current() as Analysed;
      expect(current.profile.confidence, 0.4);
      expect(current.profile.secondarySeason, isNull);
    });

    for (final (code, reason) in [
      ('PHOTO_QUALITY_TOO_LOW', 'blurry'),
      ('PHOTO_QUALITY_TOO_LOW', 'too_dark'),
      ('SKIN_NOT_VISIBLE', null),
    ]) {
      test('422 $code ${reason ?? ''} → rejected (a new photo is needed), nothing re-sent', () async {
        final (p, s) = await start();
        p.h.backend.script(P.analyze, [
          JsonReply(
            422,
            errorBody(
              code,
              details: reason == null
                  ? null
                  : [
                      {'path': 'reason', 'message': reason},
                    ],
            ),
          ),
        ]);
        await s.pick(PhotoSource.gallery);
        expect(of(p).phase, SelfiePhase.rejected);
        expect(of(p).hasImage, isFalse);
        expect(p.h.backend.calls(P.analyze), 1);
      });
    }

    test('503 ANALYSIS_UNAVAILABLE → failed (nothing was stored): the same photo can be retried explicitly', () async {
      final (p, s) = await start();
      p.h.backend.script(P.analyze, [
        JsonReply(503, errorBody('ANALYSIS_UNAVAILABLE')),
        JsonReply(200, analysisJson()),
      ]);
      await s.pick(PhotoSource.gallery);
      expect(of(p).phase, SelfiePhase.failed);
      expect(of(p).hasImage, isTrue);
      expect(p.h.backend.calls(P.colorProfile), 1, reason: 'no "unknown" check: the server said nothing was stored');
      await s.analyse();
      expect(of(p).phase, SelfiePhase.done);
    });

    test('delete → DELETE /color-profile once; the screen state becomes "not analysed"', () async {
      final p = Profile();
      p.h.backend.script(P.colorProfile, [
        JsonReply(200, analysedJson()),
        JsonReply(200, {'ok': true}),
      ]);
      await p.start();
      p.c.listen(colorProfileProvider, (_, _) {});
      for (var i = 0; i < 20 && p.c.read(colorProfileProvider).current is! Analysed; i++) {
        await pumpEventQueue();
      }
      await p.c.read(colorProfileProvider.notifier).delete();
      final deletes = p.h.backend.to(P.colorProfile).where((r) => r.method == 'DELETE');
      expect(deletes, hasLength(1));
      expect(p.c.read(colorProfileProvider).current, isA<NotAnalysed>());
    });

    test(
      'switched off (as it ships): nothing of it is read, only the delete is sent; switched on it is read',
      () async {
        final p = Profile(colorProfile: false);
        p.h.backend.handlers[P.colorProfile] = (r) =>
            r.method == 'GET' ? JsonReply(200, analysedJson()) : JsonReply(200, {'ok': true});
        await p.start();
        p.c.listen(colorProfileProvider, (_, _) {});
        final colour = p.c.read(colorProfileProvider.notifier);
        ColorProfileViewState now() => p.c.read(colorProfileProvider);
        await pumpEventQueue();
        await colour.refresh();
        expect(now().status, ColorProfileStatus.ready);
        expect(now().current, isNull);
        expect(p.h.backend.calls(P.colorProfile), 0);

        await colour.delete();
        expect(p.h.backend.to(P.colorProfile).map((r) => r.method), ['DELETE']);
        expect(now().status, ColorProfileStatus.ready);
        expect(now().current, isNull);
        expect(now().failure, isNull);

        p.c.read(featureSwitchesProvider.notifier).apply(const AppFeatures(colorProfile: true));
        for (var i = 0; i < 20 && now().current is! Analysed; i++) {
          await pumpEventQueue();
        }
        expect(now().current, isA<Analysed>());

        p.c.read(featureSwitchesProvider.notifier).apply(AppFeatures.defaults);
        expect(now().current, isNull, reason: 'nothing of it is kept');
        expect(now().status, ColorProfileStatus.ready);
      },
    );

    group('while the delete runs', () {
      const on = AppFeatures(colorProfile: true);

      /// The colour profile open, its delete sent and waiting for [answer].
      Future<(Profile, Future<void>)> deleting(
        Future<JsonReply> Function() answer, {
        required bool colorProfile,
        List<Override> extra = const [],
      }) async {
        final p = Profile(colorProfile: colorProfile, extra: extra);
        p.h.backend.handlers[P.colorProfile] = (r) async =>
            r.method == 'GET' ? JsonReply(200, analysedJson()) : await answer();
        await p.start();
        p.c.listen(colorProfileProvider, (_, _) {});
        for (var i = 0; i < 20 && p.c.read(colorProfileProvider).status != ColorProfileStatus.ready; i++) {
          await pumpEventQueue();
        }
        final done = p.c.read(colorProfileProvider.notifier).delete();
        await pumpEventQueue();
        expect(p.c.read(colorProfileProvider).deleting, isTrue);
        return (p, done);
      }

      test(
        'switched on: still being deleted; then "not analysed", or on a failure an error whose retry reads it',
        () async {
          for (final fails in [false, true]) {
            final gate = Completer<JsonReply>();
            final (p, done) = await deleting(() => gate.future, colorProfile: false);
            p.c.read(featureSwitchesProvider.notifier).apply(on);
            await pumpEventQueue();
            expect(p.c.read(colorProfileProvider).deleting, isTrue, reason: 'the server has not answered');
            gate.complete(fails ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'ok': true}));
            await done;
            final s = p.c.read(colorProfileProvider);
            expect(s.deleting, isFalse);
            expect(p.h.backend.to(P.colorProfile).map((r) => r.method), ['DELETE']);
            if (!fails) {
              expect(s.status, ColorProfileStatus.ready);
              expect(s.current, isA<NotAnalysed>());
              continue;
            }
            expect(s.status, ColorProfileStatus.failed);
            expect(s.failure, isNotNull);
            await p.c.read(colorProfileProvider.notifier).refresh();
            expect(p.c.read(colorProfileProvider).current, isA<Analysed>());
          }
        },
      );

      test('another account signs in: the outcome of the first one\'s delete is not shown to it', () async {
        for (final fails in [false, true]) {
          // The answer arrives although the sign-out cancels requests.
          final gate = Completer<void>();
          final (p, done) = await deleting(
            () async => JsonReply(200, {'ok': true}),
            colorProfile: true,
            extra: [
              colorProfileRepositoryProvider.overrideWith(
                (ref) => _DeletesWhen(gate.future, ref.watch(atlasApiClientProvider)),
              ),
            ],
          );
          p.h.backend.script(P.logout, [
            JsonReply(200, {'ok': true}),
          ]);
          p.h.backend.script(P.login, [
            JsonReply(200, {
              ...pairJson(2),
              'user': {...sessionUserJson(), 'id': 'u2'},
            }),
          ]);
          await p.h.session.logout();
          await p.h.session.login(email: 'b@test.local', password: 'password123');
          for (var i = 0; i < 20 && p.c.read(colorProfileProvider).current is! Analysed; i++) {
            await pumpEventQueue();
          }
          fails ? gate.completeError(StateError('late')) : gate.complete();
          await done;
          await pumpEventQueue();
          final s = p.c.read(colorProfileProvider);
          expect(s.current, isA<Analysed>(), reason: 'its own profile');
          expect(s.failure, isNull);
          expect(s.deleting, isFalse);
        }
      });
    });

    test('a read that began before the delete does not bring the profile back', () async {
      final p = Profile();
      final slow = Completer<JsonReply>();
      var reads = 0;
      p.h.backend.handlers[P.colorProfile] = (r) async => switch (r.method) {
        'GET' => ++reads == 1 ? await slow.future : JsonReply(200, analysedJson()),
        _ => JsonReply(200, {'ok': true}),
      };
      await p.start();
      p.c.listen(colorProfileProvider, (_, _) {});
      ColorProfileViewState now() => p.c.read(colorProfileProvider);
      final switches = p.c.read(featureSwitchesProvider.notifier);
      for (var i = 0; i < 20 && reads == 0; i++) {
        await pumpEventQueue();
      }
      switches.apply(AppFeatures.defaults);
      await pumpEventQueue();
      expect(now().status, ColorProfileStatus.ready);
      await p.c.read(colorProfileProvider.notifier).delete();
      switches.apply(const AppFeatures(colorProfile: true));
      for (var i = 0; i < 20 && reads < 2; i++) {
        await pumpEventQueue();
      }
      p.h.backend.handlers[P.colorProfile] = (_) => JsonReply(200, notAnalysedJson());
      await pumpEventQueue();
      await p.c.read(colorProfileProvider.notifier).refresh();
      expect(now().current, isA<NotAnalysed>());
      slow.complete(JsonReply(200, analysedJson()));
      await pumpEventQueue();
      expect(now().current, isA<NotAnalysed>());
    });

    test('a read refused FEATURE_DISABLED switches the section off: no error, nothing asked again', () async {
      final p = Profile();
      p.h.backend.script(P.colorProfile, [JsonReply(503, errorBody('FEATURE_DISABLED'))]);
      await p.start();
      p.c.listen(colorProfileProvider, (_, _) {});
      for (var i = 0; i < 20 && p.c.read(featureSwitchesProvider).colorProfile; i++) {
        await pumpEventQueue();
      }
      expect(p.c.read(featureSwitchesProvider).colorProfile, isFalse);
      expect(p.c.read(colorProfileProvider).status, ColorProfileStatus.ready);
      expect(p.c.read(colorProfileProvider).failure, isNull);
      await p.c.read(colorProfileProvider.notifier).refresh();
      expect(p.h.backend.calls(P.colorProfile), 1);
    });

    test('an answer that arrives after the section went off is dropped', () async {
      final p = Profile();
      p.h.backend.handlers[P.colorProfile] = (_) {
        p.c.read(featureSwitchesProvider.notifier).switchedOff(AppFeature.colorProfile);
        return JsonReply(200, analysedJson());
      };
      await p.start();
      p.c.listen(colorProfileProvider, (_, _) {});
      for (var i = 0; i < 20; i++) {
        await pumpEventQueue();
      }
      expect(p.h.backend.calls(P.colorProfile), 1);
      expect(p.c.read(colorProfileProvider).current, isNull);
    });

    test('a failed delete keeps the profile shown, with the error', () async {
      final p = Profile();
      p.h.backend.script(P.colorProfile, [JsonReply(200, analysedJson()), JsonReply(500, errorBody('INTERNAL'))]);
      await p.start();
      p.c.listen(colorProfileProvider, (_, _) {});
      for (var i = 0; i < 20 && p.c.read(colorProfileProvider).current is! Analysed; i++) {
        await pumpEventQueue();
      }
      await p.c.read(colorProfileProvider.notifier).delete();
      expect(p.c.read(colorProfileProvider).current, isA<Analysed>());
      expect(p.c.read(colorProfileProvider).failure, isNotNull);
    });
  });
}
