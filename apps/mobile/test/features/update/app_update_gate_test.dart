import 'dart:async';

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
            return minimum;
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
      final gate = AppUpdateGate(currentVersion: '0.1.0+1', check: () async => '1.2.0', refusals: refusals.stream);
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
      final answers = [null, '1.3.0'];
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
      final gate = AppUpdateGate(currentVersion: '0.1.0+1', check: () async => 'latest', refusals: refusals.stream);
      addTearDown(gate.dispose);
      await _settle();
      expect(gate.updateRequired, isFalse);
    });

    test('a refusal after dispose is ignored', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(currentVersion: '0.1.0+1', check: () async => null, refusals: refusals.stream)
        ..dispose();
      refusals.add(null);
      await _settle();
      expect(gate.updateRequired, isFalse);
    });
  });
}
