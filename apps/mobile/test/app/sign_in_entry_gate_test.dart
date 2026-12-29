import 'dart:async';

import 'package:atlas_mobile/app/sign_in_entry_gate.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('pending until the start check ends; then the phone screen while SMS is on', (tester) async {
    final check = Completer<void>();
    var features = const AppFeatures(smsSignIn: true, emailSignIn: true);
    final gate = SignInEntryGate(firstCheck: check.future, features: () => features);
    var told = 0;
    gate.addListener(() => told++);
    await tester.pump(const Duration(seconds: 2));
    expect(gate.entry, SignInEntry.pending);
    check.complete();
    await tester.pump();
    expect(gate.entry, SignInEntry.phone);
    expect(told, 1);
    features = const AppFeatures(emailSignIn: true);
    expect(gate.entry, SignInEntry.email, reason: 'read when asked');
    features = const AppFeatures();
    expect(gate.entry, SignInEntry.none, reason: 'no way is on');
    // The 3 s wait ended with the check: nothing more fires.
    await tester.pump(const Duration(seconds: 5));
    expect(told, 1);
    gate.dispose();
  });

  testWidgets('Telegram comes after the number and the address; alone, it is the first screen (TG2)', (tester) async {
    var features = const AppFeatures(smsSignIn: true, emailSignIn: true, telegramSignIn: true);
    final gate = SignInEntryGate(firstCheck: Future.value(), features: () => features);
    await tester.pump();
    expect(gate.entry, SignInEntry.phone);
    features = const AppFeatures(emailSignIn: true, telegramSignIn: true);
    expect(gate.entry, SignInEntry.email);
    features = const AppFeatures(telegramSignIn: true);
    expect(gate.entry, SignInEntry.telegram);
    gate.dispose();
  });

  testWidgets('a sign-in under way in Telegram comes before every first screen, while Telegram is on (TG2)', (
    tester,
  ) async {
    var waiting = true;
    var features = const AppFeatures(smsSignIn: true, emailSignIn: true, telegramSignIn: true);
    final gate = SignInEntryGate(firstCheck: Future.value(), features: () => features, telegramWaiting: () => waiting);
    expect(gate.entry, SignInEntry.pending);
    await tester.pump();
    expect(gate.entry, SignInEntry.telegramAttempt);
    features = const AppFeatures(smsSignIn: true);
    expect(gate.entry, SignInEntry.phone);
    features = const AppFeatures(telegramSignIn: true);
    waiting = false;
    expect(gate.entry, SignInEntry.telegram);
    gate.dispose();
  });

  testWidgets('the check never answers: after 3 s the switches as known (none: the closed screen)', (tester) async {
    final gate = SignInEntryGate(firstCheck: Completer<void>().future, features: () => const AppFeatures());
    var told = 0;
    gate.addListener(() => told++);
    await tester.pump(const Duration(milliseconds: 2999));
    expect(gate.entry, SignInEntry.pending);
    await tester.pump(const Duration(milliseconds: 1));
    expect(gate.entry, SignInEntry.none);
    expect(told, 1);
    gate.dispose();
  });

  testWidgets('a failed check decides at once', (tester) async {
    final check = Completer<void>();
    final gate = SignInEntryGate(firstCheck: check.future, features: () => const AppFeatures());
    check.completeError(StateError('offline'));
    await tester.pump();
    expect(gate.entry, SignInEntry.none);
    gate.dispose();
  });

  testWidgets('a switch change tells the router only once the choice is made', (tester) async {
    final check = Completer<void>();
    final gate = SignInEntryGate(firstCheck: check.future, features: () => const AppFeatures(smsSignIn: true));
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
    final gate = SignInEntryGate(firstCheck: check.future, features: () => const AppFeatures(smsSignIn: true));
    var told = 0;
    gate.addListener(() => told++);
    gate.dispose();
    check.complete();
    await tester.pump(const Duration(seconds: 5));
    expect(told, 0);
  });
}
