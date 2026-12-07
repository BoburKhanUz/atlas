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
    ref.listen(authStateProvider, (_, next) {
      if (next is Authenticated) state = false;
    });
    return false;
  }

  void mark() => state = true;
}
