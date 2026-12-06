import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/update/app_update_gate.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _settle() async {
  for (var i = 0; i < 5; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  group('AppUpdateGate', () {
    test('at start: an app at or above the minimum, or with no minimum, goes on', () async {
      for (final minimum in [null, '0.1.0', '0.0.9']) {
        final refusals = StreamController<void>.broadcast();
        addTearDown(refusals.close);
        var checks = 0;
        final gate = AppUpdateGate(
          currentVersion: '0.1.0+1',
          check: () async {
            checks++;
            return AppPolicy(minimumVersion: minimum);
          },
          refusals: refusals.stream,
        );
        addTearDown(gate.dispose);
        var notified = 0;
        gate.addListener(() => notified++);
        await _settle();
        expect(checks, 1);
        expect(gate.updateRequired, isFalse, reason: '$minimum');
        expect(notified, 0);
      }
    });

    test('at start: an app below the minimum the server names turns it on, with both versions', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(
        currentVersion: '0.1.0+1',
        check: () async => const AppPolicy(minimumVersion: '1.2.0'),
        refusals: refusals.stream,
      );
      addTearDown(gate.dispose);
      await _settle();
      expect(gate.updateRequired, isTrue);
      expect(gate.currentVersion, '0.1.0');
      expect(gate.minimumVersion, '1.2.0');
    });

    test('an APP_UPDATE_REQUIRED answer of any request turns it on for good and asks for the minimum', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      var checks = 0;
      final answers = [const AppPolicy(), const AppPolicy(minimumVersion: '1.3.0')];
      final gate = AppUpdateGate(
        currentVersion: '0.1.0+1',
        check: () async => answers[checks++],
        refusals: refusals.stream,
      );
      addTearDown(gate.dispose);
      var notified = 0;
      gate.addListener(() => notified++);
      await _settle();
      expect(gate.updateRequired, isFalse);
      refusals
        ..add(null)
        ..add(null);
      await _settle();
      expect(gate.updateRequired, isTrue);
      expect(checks, 2, reason: 'one more check, for the version to show');
      expect(gate.minimumVersion, '1.3.0');
      expect(notified, greaterThanOrEqualTo(1));
    });

    test(
      'a failed check (offline, server error) never blocks; a refusal still shows the screen without the minimum',
      () async {
        for (final failure in <Object>[
          const NoNetworkFailure(),
          const ApiHttpFailure(statusCode: 500, code: ApiErrorCode.internal),
          StateError('unexpected'),
        ]) {
          final refusals = StreamController<void>.broadcast();
          final gate = AppUpdateGate(
            currentVersion: '0.1.0+1',
            check: () async => throw failure,
            refusals: refusals.stream,
          );
          await _settle();
          expect(gate.updateRequired, isFalse, reason: '$failure');
          refusals.add(null);
          await _settle();
          expect(gate.updateRequired, isTrue);
          expect(gate.minimumVersion, isNull);
          gate.dispose();
          await refusals.close();
        }
      },
    );

    test('a minimum that is not a version is ignored', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(
        currentVersion: '0.1.0+1',
        check: () async => const AppPolicy(minimumVersion: 'latest'),
        refusals: refusals.stream,
      );
      addTearDown(gate.dispose);
      await _settle();
      expect(gate.updateRequired, isFalse);
    });

    group('the released version (the optional update, docs/plan/P0-app-policy.md)', () {
      Future<AppUpdateGate> gateWith(AppPolicy policy, {String current = '1.1.0+12'}) async {
        final refusals = StreamController<void>.broadcast();
        addTearDown(refusals.close);
        final gate = AppUpdateGate(currentVersion: current, check: () async => policy, refusals: refusals.stream);
        addTearDown(gate.dispose);
        await _settle();
        return gate;
      }

      test('a released version newer than this app is offered, with its notes and the server\'s store link', () async {
        var notified = 0;
        final refusals = StreamController<void>.broadcast();
        addTearDown(refusals.close);
        final gate = AppUpdateGate(
          currentVersion: '1.1.0+12',
          check: () async => AppPolicy(
            latestVersion: '1.2.0',
            releaseNotes: 'Yangi obraz tavsiyalari.',
            storeUrl: Uri.parse('https://play.google.com/store/apps/details?id=uz.lookly.app'),
          ),
          refusals: refusals.stream,
        )..addListener(() => notified++);
        addTearDown(gate.dispose);
        await _settle();
        expect(gate.updateRequired, isFalse);
        expect(gate.availableVersion, '1.2.0');
        expect(gate.releaseNotes, 'Yangi obraz tavsiyalari.');
        expect(gate.serverStoreLink, Uri.parse('https://play.google.com/store/apps/details?id=uz.lookly.app'));
        expect(notified, 1, reason: 'the screens learn about the offer');
      });

      test('the same version with another build number, an older one, or none is not offered', () async {
        for (final latest in ['1.1.0', '1.0.9', null]) {
          final gate = await gateWith(AppPolicy(latestVersion: latest, releaseNotes: 'x'));
          expect(gate.availableVersion, isNull, reason: '$latest');
          expect(gate.releaseNotes, isNull, reason: 'notes belong to an offered version only ($latest)');
        }
      });

      test('a released version that is not a version is ignored', () async {
        final gate = await gateWith(const AppPolicy(latestVersion: 'soon'));
        expect(gate.availableVersion, isNull);
      });

      test('an app the server no longer serves gets the update screen, not the offer', () async {
        final gate = await gateWith(const AppPolicy(minimumVersion: '1.2.0', latestVersion: '1.3.0'));
        expect(gate.updateRequired, isTrue);
        expect(gate.availableVersion, isNull);
      });

      test('the server\'s store link is kept while the update screen shows', () async {
        final link = Uri.parse('https://apps.apple.com/app/id123456789');
        final gate = await gateWith(AppPolicy(minimumVersion: '1.2.0', storeUrl: link));
        expect(gate.serverStoreLink, link);
      });
    });

    test('a refusal after dispose is ignored', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(
        currentVersion: '0.1.0+1',
        check: () async => const AppPolicy(),
        refusals: refusals.stream,
      )..dispose();
      refusals.add(null);
      await _settle();
      expect(gate.updateRequired, isFalse);
    });
  });
}
