import 'dart:async';

import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/update/app_update_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('AppUpdateGate', () {
    test('asks the server once at start; an answer that the app is current changes nothing', () async {
      var checks = 0;
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(check: () async => checks++, refusals: refusals.stream);
      addTearDown(gate.dispose);
      var notified = 0;
      gate.addListener(() => notified++);
      await Future<void>.delayed(Duration.zero);
      expect(checks, 1);
      expect(gate.updateRequired, isFalse);
      expect(notified, 0);
    });

    test('an APP_UPDATE_REQUIRED answer of any request turns it on, once, for good', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(check: () async {}, refusals: refusals.stream);
      addTearDown(gate.dispose);
      var notified = 0;
      gate.addListener(() => notified++);
      refusals
        ..add(null)
        ..add(null);
      await Future<void>.delayed(Duration.zero);
      expect(gate.updateRequired, isTrue);
      expect(notified, 1);
    });

    test('the start check refused as too old turns it on (through the refusal the client reports)', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(
        check: () async {
          // What AtlasApiClient does on a 426: report, then throw the failure.
          refusals.add(null);
          throw const ApiHttpFailure(statusCode: 426, code: ApiErrorCode.appUpdateRequired);
        },
        refusals: refusals.stream,
      );
      addTearDown(gate.dispose);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(gate.updateRequired, isTrue);
    });

    test('a failed start check (offline, server error) never blocks the app', () async {
      for (final failure in <Object>[
        const NoNetworkFailure(),
        const ApiHttpFailure(statusCode: 500, code: ApiErrorCode.internal),
        StateError('unexpected'),
      ]) {
        final refusals = StreamController<void>.broadcast();
        addTearDown(refusals.close);
        final gate = AppUpdateGate(check: () async => throw failure, refusals: refusals.stream);
        await Future<void>.delayed(Duration.zero);
        expect(gate.updateRequired, isFalse, reason: '$failure');
        gate.dispose();
      }
    });

    test('a refusal after dispose is ignored', () async {
      final refusals = StreamController<void>.broadcast();
      addTearDown(refusals.close);
      final gate = AppUpdateGate(check: () async {}, refusals: refusals.stream)..dispose();
      refusals.add(null);
      await Future<void>.delayed(Duration.zero);
      expect(gate.updateRequired, isFalse);
    });
  });
}
