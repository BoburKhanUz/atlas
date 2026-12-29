import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';

@immutable
class SignInClosedState {
  const SignInClosedState({this.asking = true, this.answered = false, this.failure});

  /// The server is being asked.
  final bool asking;

  /// The last ask was answered (with no way to sign in, or the router would
  /// have moved on). With no [failure] and false, nothing is known yet.
  final bool answered;

  /// Why the last ask failed; null when it did not.
  final ApiFailure? failure;
}

/// No way to sign in is known: the version check has not answered (no
/// network, a slow or unreachable server), or it answered that codes can be
/// sent neither by SMS nor by e-mail. Asks again when the screen opens and
/// on [ask]; an answer with a way to sign in reaches the feature switches,
/// and the router then leaves the screen.
class SignInClosedController extends Notifier<SignInClosedState> {
  bool _asking = false;

  @override
  SignInClosedState build() {
    unawaited(Future.microtask(ask));
    return const SignInClosedState();
  }

  Future<void> ask() async {
    if (_asking || !ref.mounted) return;
    _asking = true;
    state = SignInClosedState(answered: state.answered, failure: state.failure);
    try {
      await ref.read(appPolicyRepositoryProvider).get();
      if (ref.mounted) state = const SignInClosedState(asking: false, answered: true);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('ways to sign in not checked: ${f.describe()}');
      if (ref.mounted) state = SignInClosedState(asking: false, failure: f);
    } finally {
      _asking = false;
    }
  }
}
