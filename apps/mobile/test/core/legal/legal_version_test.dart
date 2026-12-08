import 'package:atlas_mobile/core/legal/legal_version.dart';
import 'package:atlas_mobile/core/legal/providers.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// A notifier that uses the helpers the way the registration and consent
/// notifiers do.
class _Probe extends Notifier<int> {
  @override
  int build() => 0;

  Future<String> version() => currentLegalVersion(ref);

  int resetsAfter(ApiFailure failure, int resets) => consentResetsAfter(ref, failure, resets);
}

final _probe = NotifierProvider<_Probe, int>(_Probe.new);

/// The app's providers on a fake backend, with the documents listened to as
/// an open screen does.
class _Legal {
  _Legal() {
    c = ProviderContainer(overrides: appOverrides(h));
    addTearDown(c.dispose);
  }

  final h = SessionHarness();
  late final ProviderContainer c;

  _Probe get probe => c.read(_probe.notifier);

  Future<void> openScreen() async {
    c.listen(legalDocumentsProvider, (_, _) {});
    await pumpEventQueue();
  }
}

const _changed = ApiHttpFailure(
  statusCode: 400,
  code: ApiErrorCode.validationError,
  fieldErrors: [FieldError('acceptedLegalVersion', 'Foydalanish shartlari yangilangan.')],
);

void main() {
  group('currentLegalVersion', () {
    test('the texts not loaded yet: loads them and gives their version', () async {
      final a = _Legal();
      a.h.backend.script(P.legal, [JsonReply(200, legalJson(version: 'v-7'))]);
      expect(await a.probe.version(), 'v-7');
      expect(a.h.backend.calls(P.legal), 1);
    });

    test('the texts already loaded by the screen: their version, nothing loaded again', () async {
      final a = _Legal();
      a.h.backend.script(P.legal, [JsonReply(200, legalJson(version: 'v-7'))]);
      await a.openScreen();
      expect(a.h.backend.calls(P.legal), 1);
      expect(await a.probe.version(), 'v-7');
      expect(a.h.backend.calls(P.legal), 1);
    });

    test('the texts failed to load: they are loaded again first', () async {
      final a = _Legal();
      a.h.backend.script(P.legal, [JsonReply(500, errorBody('INTERNAL')), JsonReply(200, legalJson(version: 'v-8'))]);
      await a.openScreen();
      expect(a.c.read(legalDocumentsProvider).hasError, isTrue);
      expect(await a.probe.version(), 'v-8');
      expect(a.h.backend.calls(P.legal), 2);
    });

    test('the texts cannot be loaded: the load failure is thrown', () async {
      final a = _Legal();
      a.h.backend.script(P.legal, [JsonReply(500, errorBody('INTERNAL'))]);
      await expectLater(a.probe.version(), throwsA(isA<ApiHttpFailure>()));
    });
  });

  group('legalTextsChanged', () {
    test('only a refusal of the accepted version means the texts changed again', () {
      expect(legalTextsChanged(_changed), isTrue);
      expect(
        legalTextsChanged(
          const ApiHttpFailure(
            statusCode: 400,
            code: ApiErrorCode.validationError,
            fieldErrors: [
              FieldError('guardianConsent', 'Vasiy roziligi kerak.'),
              FieldError('acceptedLegalVersion', 'x'),
            ],
          ),
        ),
        isTrue,
        reason: 'any of the field errors',
      );
      expect(
        legalTextsChanged(
          const ApiHttpFailure(
            statusCode: 400,
            code: ApiErrorCode.validationError,
            fieldErrors: [FieldError('guardianConsent', 'Vasiy roziligi kerak.')],
          ),
        ),
        isFalse,
      );
      expect(legalTextsChanged(const ApiHttpFailure(statusCode: 500, code: ApiErrorCode.internal)), isFalse);
      expect(legalTextsChanged(const NoNetworkFailure()), isFalse);
    });
  });

  group('consentResetsAfter', () {
    test('the texts changed again: one more reset, and the screen loads the new texts', () async {
      final a = _Legal();
      await a.openScreen();
      final loads = a.h.backend.calls(P.legal);
      expect(a.probe.resetsAfter(_changed, 2), 3);
      await pumpEventQueue();
      expect(a.h.backend.calls(P.legal), loads + 1);
    });

    test('any other failure: the same count, the loaded texts kept', () async {
      final a = _Legal();
      await a.openScreen();
      final loads = a.h.backend.calls(P.legal);
      expect(a.probe.resetsAfter(const ApiHttpFailure(statusCode: 409, code: ApiErrorCode.conflict), 2), 2);
      expect(a.probe.resetsAfter(const NoNetworkFailure(), 0), 0);
      await pumpEventQueue();
      expect(a.h.backend.calls(P.legal), loads);
    });
  });
}
