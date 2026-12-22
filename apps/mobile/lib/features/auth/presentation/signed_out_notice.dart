import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/network/user_messages.dart';
import '../../../core/session/account_maybe_deleted.dart';
import '../../../core/session/auth_state.dart';
import '../../../core/session/providers.dart';
import '../../../core/support/support_contacts.dart';
import '../../../core/widgets/form_scaffold.dart';

/// Why the user is signed out, for the first sign-in screen (the e-mail
/// sign-in, or the phone screen while SMS sign-in is on, R3): the session
/// expired, the account was blocked (with the support contacts, keyed under
/// [supportKeyPrefix]), an account deletion that could not be confirmed
/// ended the session, or the password was reset (in the success tone: done,
/// not a warning). Null when there is nothing to say.
Widget? signedOutNotice(WidgetRef ref, {required String supportKeyPrefix}) {
  final state = ref.watch(authStateProvider);
  final reason = switch (state) {
    SessionExpired(:final reason) || Unauthenticated(:final reason) => reason,
    _ => SignedOutReason.none,
  };
  // After an account deletion that could not be confirmed, the session
  // ended: say honestly that the account may be gone.
  final maybeDeleted = ref.watch(accountMaybeDeletedProvider);
  final message = maybeDeleted
      ? 'Hisobingiz o‘chirilgan bo‘lishi mumkin. Kira olmasangiz, u o‘chirilgan.'
      : UserMessages.forSignedOut(reason);
  if (message == null) return null;
  return AuthNotice(
    key: const Key('auth.signedOutNotice'),
    message: message,
    tone: !maybeDeleted && reason == SignedOutReason.passwordReset ? AuthNoticeTone.success : AuthNoticeTone.info,
    footer: !maybeDeleted && reason == SignedOutReason.blocked ? supportContacts(supportKeyPrefix) : null,
  );
}

/// How to reach support, under the notice of a blocked account.
Widget supportContacts(String keyPrefix) => Padding(
  padding: const EdgeInsets.only(top: AtlasSpacing.xxs),
  child: SupportContactLinks(keyPrefix: keyPrefix),
);
