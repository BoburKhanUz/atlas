import 'dart:async';

import 'package:atlas_mobile/app/sign_in_entry_gate.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pending until the start check ends; then the phone screen while SMS is on', (tester) async {
    final check = Completer<void>();
    var sms = true;
    final gate = SignInEntryGate(firstCheck: check.future, smsOn: () => sms);
    var told = 0;
    gate.addListener(() => told++);
    await tester.pump(const Duration(seconds: 2));
    expect(gate.entry, SignInEntry.pending);
    check.complete();
    await tester.pump();
    expect(gate.entry, SignInEntry.phone);
    expect(told, 1);
    sms = false;
    expect(gate.entry, SignInEntry.email, reason: 'read when asked');
    // The 3 s wait ended with the check: nothing more fires.
    await tester.pump(const Duration(seconds: 5));
    expect(told, 1);
    gate.dispose();
  });

  testWidgets('the check never answers: after 3 s the switches as known (SMS off: the e-mail sign-in)', (tester) async {
    final gate = SignInEntryGate(firstCheck: Completer<void>().future, smsOn: () => false);
    var told = 0;
    gate.addListener(() => told++);
    await tester.pump(const Duration(milliseconds: 2999));
    expect(gate.entry, SignInEntry.pending);
    await tester.pump(const Duration(milliseconds: 1));
    expect(gate.entry, SignInEntry.email);
    expect(told, 1);
    gate.dispose();
  });

  testWidgets('a failed check decides at once', (tester) async {
    final check = Completer<void>();
    final gate = SignInEntryGate(firstCheck: check.future, smsOn: () => false);
    check.completeError(StateError('offline'));
    await tester.pump();
    expect(gate.entry, SignInEntry.email);
    gate.dispose();
  });

  testWidgets('a switch change tells the router only once the choice is made', (tester) async {
    final check = Completer<void>();
    final gate = SignInEntryGate(firstCheck: check.future, smsOn: () => true);
    var told = 0;
    gate.addListener(() => told++);
    gate.featuresChanged();
    expect(told, 0);
    check.complete();
    await tester.pump();
    gate.featuresChanged();
    expect(told, 2);
    gate.dispose();
    gate.featuresChanged();
    expect(told, 2);
  });

  testWidgets('disposed before the check ends: nothing fires, no timer left', (tester) async {
    final check = Completer<void>();
    final gate = SignInEntryGate(firstCheck: check.future, smsOn: () => true);
    var told = 0;
    gate.addListener(() => told++);
    gate.dispose();
    check.complete();
    await tester.pump(const Duration(seconds: 5));
    expect(told, 0);
  });
}
