import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_error_code.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/request_outcome.dart';
import '../data/account_protection_repository.dart';
import '../providers.dart';

/// Holds a change of the ways to sign in that the server refused for want of
/// a proof (`METHOD_PROOF_REQUIRED`, docs/plan/AP-account-protection.md)
/// until the user gave one. The state is the change that waits; the page on
/// screen opens the proof's page for it ([openMethodProof]).
class MethodProofGate extends Notifier<Completer<bool>?> {
  @override
  Completer<bool>? build() => null;

  bool _opened = false;

  /// Runs [change]; when a proof is asked for, runs it again after the user
  /// gave one. Not given, or no page of the change is on screen any more: the
  /// refusal stands.
  Future<T> proven<T>(Future<T> Function() change) async {
    try {
      return await change();
    } on ApiHttpFailure catch (f) {
      if (f.code != ApiErrorCode.methodProofRequired || !ref.mounted) rethrow;
      answer(proven: false); // one change waits at a time
      final waits = Completer<bool>();
      _opened = false;
      state = waits; // the page that listens opens the proof now
      if (!_opened) answer(proven: false);
      if (!await waits.future) rethrow;
      return change();
    }
  }

  void opened() => _opened = true;

  /// The proof's page is over: [proven] or left.
  void answer({required bool proven}) {
    final waits = state;
    if (waits == null) return;
    state = null;
    waits.complete(proven);
  }
}

/// On a page with such a change: opens the proof when one is asked for. Of
/// the pages that listen, the one on top does.
void openMethodProof(BuildContext context, WidgetRef ref) {
  ref.listen(methodProofGateProvider, (_, waits) {
    if (waits == null || !(ModalRoute.isCurrentOf(context) ?? true)) return;
    ref.read(methodProofGateProvider.notifier).opened();
    unawaited(context.push(AtlasRoutes.profileMethodProof));
  });
}

/// The code to the account's own number or address that proves it.
class MethodProofFlow extends ContactCodeFlow {
  MethodProofFlow(this.channel);

  @override
  final ContactChannel channel;

  Future<CodeRequestOutcome> ask() => requestShared();

  @override
  Future<ContactCodeSent> sendCode(String contact) =>
      ref.read(accountProtectionRepositoryProvider).requestCode(channel);

  @override
  Future<bool> checkCode(String contact, String code) async {
    final repository = ref.read(accountProtectionRepositoryProvider);
    try {
      await repository.verify(channel, code);
    } on ApiFailure catch (f) {
      // The code may have been taken and its answer lost, now or at the last
      // try: a used one is gone like an expired one. The server says.
      final gone = f is ApiHttpFailure && f.code == channel.expiredCode;
      if (definitelyNoEffect(f) && !gone) rethrow;
      final now = await _options(repository);
      if (now == null || now.required) rethrow;
    }
    return true;
  }

  static Future<MethodProofOptions?> _options(AccountProtectionRepository repository) async {
    try {
      return await repository.proof();
    } on ApiFailure {
      return null;
    }
  }

  @override
  String get switchedOffText => AppStrings.current.methodProofOff;
}
