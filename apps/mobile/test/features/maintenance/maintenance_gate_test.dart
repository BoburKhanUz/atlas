import 'dart:async';

import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/features/maintenance/maintenance_gate.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _settle() async {
  for (var i = 0; i < 6; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

/// The maintenance mode as the app sees it (docs/plan/P0-app-policy.md):
/// on at the first MAINTENANCE answer, details from GET /api/v1/app/version,
/// checked on demand (the screen: every minute and its button), off when the
/// mode ends.
void main() {
  late StreamController<void> refusals;
  late List<Object> answers; // AppMaintenanceState, or an error to throw
  late int asked;

  MaintenanceGate gate() {
    final g = MaintenanceGate(
      check: () async {
        asked++;
        final next = answers.length > 1 ? answers.removeAt(0) : answers.single;
        if (next is AppMaintenanceState) return next;
        throw next;
      },
      refusals: refusals.stream,
    );
    addTearDown(g.dispose);
    return g;
  }

  setUp(() {
    refusals = StreamController<void>.broadcast();
    addTearDown(refusals.close);
    asked = 0;
    answers = [
      AppMaintenanceState(active: true, message: 'Server yangilanmoqda.', endsAt: DateTime.utc(2026, 12, 6, 9, 30)),
    ];
  });

  test('off until a request is refused with MAINTENANCE; nothing is asked before', () async {
    final g = gate();
    await _settle();
    expect(g.active, isFalse);
    expect(asked, 0);
  });

  test('a MAINTENANCE answer turns it on at once, then the message and the end arrive', () async {
    final g = gate();
    final seen = <bool>[];
    g.addListener(() => seen.add(g.active));
    refusals.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(g.active, isTrue);
    await _settle();
    expect(asked, 1);
    expect(g.message, 'Server yangilanmoqda.');
    expect(g.endsAt, DateTime.utc(2026, 12, 6, 9, 30));
    expect(g.checking, isFalse);
    expect(seen, isNotEmpty);
    expect(seen.every((a) => a), isTrue);
  });

  test('more refusals while on change nothing (one check)', () async {
    final g = gate();
    refusals
      ..add(null)
      ..add(null)
      ..add(null);
    await _settle();
    expect(g.active, isTrue);
    expect(asked, 1);
  });

  test('off, with what it showed cleared, once the server says the mode is over', () async {
    final g = gate();
    refusals.add(null);
    await _settle();
    answers = [const AppMaintenanceState(active: false)];
    var notified = 0;
    g.addListener(() => notified++);
    await g.checkNow();
    expect(g.active, isFalse);
    expect(g.message, isNull);
    expect(g.endsAt, isNull);
    expect(notified, greaterThan(0));
  });

  test('"check now": ongoing, ended, or failed (offline) — a failed check keeps the screen', () async {
    final g = gate();
    refusals.add(null);
    await _settle();
    expect(await g.checkNow(), MaintenanceCheck.ongoing);
    answers = [StateError('offline')];
    expect(await g.checkNow(), MaintenanceCheck.failed);
    expect(g.active, isTrue);
    expect(g.message, 'Server yangilanmoqda.'); // what was known stays
    answers = [const AppMaintenanceState(active: false)];
    expect(await g.checkNow(), MaintenanceCheck.ended);
    expect(g.active, isFalse);
  });

  test('a check already running is shared, and shows as checking', () async {
    final release = Completer<AppMaintenanceState>();
    var calls = 0;
    final g = MaintenanceGate(
      check: () {
        calls++;
        return release.future;
      },
      refusals: refusals.stream,
    );
    addTearDown(g.dispose);
    refusals.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(g.checking, isTrue);
    final a = g.checkNow();
    final b = g.checkNow();
    release.complete(const AppMaintenanceState(active: true));
    expect(await a, MaintenanceCheck.ongoing);
    expect(await b, MaintenanceCheck.ongoing);
    expect(calls, 1);
    expect(g.checking, isFalse);
  });

  test('after the mode ended, a new MAINTENANCE answer turns it on again', () async {
    final g = gate();
    refusals.add(null);
    await _settle();
    answers = [const AppMaintenanceState(active: false)];
    await g.checkNow();
    expect(g.active, isFalse);
    answers = [const AppMaintenanceState(active: true, message: 'Yana.')];
    refusals.add(null);
    await _settle();
    expect(g.active, isTrue);
    expect(g.message, 'Yana.');
    expect(asked, 3);
  });

  test('"check now" while off asks nothing', () async {
    final g = gate();
    expect(await g.checkNow(), MaintenanceCheck.ended);
    expect(asked, 0);
  });
}
