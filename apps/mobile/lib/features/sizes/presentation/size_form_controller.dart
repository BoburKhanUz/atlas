import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../domain/size_person.dart';
import '../providers.dart';

@immutable
class SizeFormState {
  const SizeFormState({
    required this.draft,
    this.person,
    this.selfTaken = false,
    this.busy = false,
    this.showProblems = false,
  });

  final SizeDraft draft;

  /// The person being changed; null while adding.
  final SizePerson? person;

  /// Another person of the passport is already the user ("Men").
  final bool selfTaken;

  /// A save or a deletion is being sent.
  final bool busy;

  /// Saving was tried with a wrong field: the fields say what is wrong.
  final bool showProblems;

  SizeFormState copyWith({SizeDraft? draft, bool? busy, bool? showProblems}) => SizeFormState(
    draft: draft ?? this.draft,
    person: person,
    selfTaken: selfTaken,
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

/// The form of one person of the size passport. Opened from the passport,
/// so the people are already read: the person being changed and whether
/// "Men" is taken come from them. A save or a deletion is ONE request,
/// never retried automatically.
class SizeFormController extends Notifier<SizeFormState> {
  SizeFormController(this.personId);
  final String? personId;

  @override
  SizeFormState build() {
    final people = ref.read(sizePeopleProvider).value ?? const <SizePerson>[];
    final person = personId == null ? null : people.where((p) => p.id == personId).firstOrNull;
    final selfTaken = people.any((p) => p.relation == SizeRelation.self && p.id != personId);
    return SizeFormState(
      draft: person == null ? SizeDraft(relation: selfTaken ? null : SizeRelation.self) : SizeDraft.of(person),
      person: person,
      selfTaken: selfTaken,
    );
  }

  void setName(String name) => state = state.copyWith(draft: state.draft.copyWith(name: name));

  void setRelation(SizeRelation relation) {
    if (relation == SizeRelation.self && state.selfTaken) return;
    state = state.copyWith(draft: state.draft.copyWith(relation: relation));
  }

  void setBody(SizeBody body) => state = state.copyWith(draft: state.draft.copyWith(body: body));

  void setMeasure(Measure m, String text) => state = state.copyWith(draft: state.draft.withText(m, text));

  Future<SizeFormOutcome> save() async {
    if (state.busy) return const SizeFormInvalid();
    if (!state.draft.isValid) {
      state = state.copyWith(showProblems: true);
      return const SizeFormInvalid();
    }
    state = state.copyWith(busy: true);
    final repository = ref.read(sizesRepositoryProvider);
    try {
      final person = state.person;
      if (person == null) {
        await repository.add(state.draft);
      } else {
        await repository.update(person.id, state.draft);
      }
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('size passport person not saved: ${f.describe()}');
      if (ref.mounted) state = state.copyWith(busy: false);
      return SizeFormFailed(f);
    }
    // The form may be gone (a redirect after the request); the passport
    // is then read again when it is next opened.
    if (!ref.mounted) return const SizeFormDone();
    ref.invalidate(sizePeopleProvider);
    state = state.copyWith(busy: false);
    return const SizeFormDone();
  }

  Future<SizeFormOutcome> delete() async {
    final person = state.person;
    if (person == null || state.busy) return const SizeFormInvalid();
    state = state.copyWith(busy: true);
    try {
      await ref.read(sizesRepositoryProvider).delete(person.id);
    } catch (error, stack) {
      final f = failureOf(error, stack);
      AppLog.info('size passport person not deleted: ${f.describe()}');
      if (ref.mounted) state = state.copyWith(busy: false);
      return SizeFormFailed(f);
    }
    if (!ref.mounted) return const SizeFormDone();
    ref.invalidate(sizePeopleProvider);
    state = state.copyWith(busy: false);
    return const SizeFormDone();
  }
}
