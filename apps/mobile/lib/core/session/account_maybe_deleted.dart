import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'auth_state.dart';
import 'providers.dart';

/// Set when the session ended while an account deletion could not be
/// confirmed: the sign-in screen then says the account may have been
/// deleted. In memory only; cleared on the next sign-in.
final accountMaybeDeletedProvider = NotifierProvider<AccountMaybeDeleted, bool>(AccountMaybeDeleted.new);

class AccountMaybeDeleted extends Notifier<bool> {
  @override
  bool build() {
    // The session itself, not `authStateProvider`: that one is rebuilt
    // lazily, so while the sign-in screen is covered (the phone sign-in
    // above it) it would first be read by the screen the sign-in leads to,
    // and clearing this then would change a provider during that build.
    final session = ref.watch(sessionControllerProvider);
    void changed() {
      if (session.state is Authenticated) state = false;
    }

    session.addListener(changed);
    ref.onDispose(() => session.removeListener(changed));
    return false;
  }

  void mark() => state = true;
}
