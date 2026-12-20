import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../data/sizes_repository.dart';
import '../domain/size_passport.dart';
import '../providers.dart';

@immutable
class SizeFormState {
  const SizeFormState({required this.draft, this.passport, this.busy = false, this.showProblems = false});

  final SizeDraft draft;

  /// The saved passport; null while filling it in for the first time.
  final SizePassport? passport;

  /// A save or a deletion is being sent.
  final bool busy;

  /// Saving was tried with a wrong field: the fields say what is wrong.
  final bool showProblems;

  SizeFormState copyWith({SizeDraft? draft, bool? busy, bool? showProblems}) => SizeFormState(
    draft: draft ?? this.draft,
    passport: passport,
    busy: busy ?? this.busy,
    showProblems: showProblems ?? this.showProblems,
  );
}

/// How a save or a deletion ended.
sealed class SizeFormOutcome {
  const SizeFormOutcome();
}

/// Done: the passport is read again.
final class SizeFormDone extends SizeFormOutcome {
  const SizeFormDone();
}

/// Not sent: a field is wrong (the form shows which).
final class SizeFormInvalid extends SizeFormOutcome {
  const SizeFormInvalid();
}

/// Sent and refused, or not delivered.
final class SizeFormFailed extends SizeFormOutcome {
  const SizeFormFailed(this.failure);
  final ApiFailure failure;
}

/// The form of the user's size passport. It starts from the passport as
/// read. A save or a deletion is ONE request, never retried automatically.
class SizeFormController extends Notifier<SizeFormState> {
  @override
  SizeFormState build() {
    final passport = ref.read(sizePassportProvider).value;
    return SizeFormState(draft: SizeDraft.of(passport), passport: passport);
  }

  void setBody(SizeBody body) => state = state.copyWith(draft: state.draft.withBody(body));

  void setMeasure(Measure m, String text) => state = state.copyWith(draft: state.draft.withText(m, text));

  Future<SizeFormOutcome> save() async {
    if (state.busy) return const SizeFormInvalid();
    if (!state.draft.isValid) {
      state = state.copyWith(showProblems: true);
      return const SizeFormInvalid();
    }
    return _send('saved', (repository) => repository.put(state.draft));
  }

  Future<SizeFormOutcome> delete() async {
    if (state.passport == null || state.busy) return const SizeFormInvalid();
    return _send('deleted', (repository) => repository.delete());
  }

  Future<SizeFormOutcome> _send(String what, Future<void> Function(SizesRepository repository) request) async {
    state = state.copyWith(busy: true);
    try {
      await request(ref.read(sizesRepositoryProvider));
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('size passport not $what: ${f.describe()}');
      if (ref.mounted) state = state.copyWith(busy: false);
      return SizeFormFailed(f);
    }
    // The form may be gone (a redirect after the request); the passport
    // is then read again when it is next opened.
    if (!ref.mounted) return const SizeFormDone();
    ref.invalidate(sizePassportProvider);
    state = state.copyWith(busy: false);
    return const SizeFormDone();
  }
}
