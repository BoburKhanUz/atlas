import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart' show PaintingBinding;

import '../share/share_sheet.dart';
import 'auth_state.dart';
import 'providers.dart';

/// Drops the decoded pictures kept in memory: the wardrobe and outfit
/// pictures of whoever was signed in.
void clearDecodedPictures() {
  PaintingBinding.instance.imageCache
    ..clear()
    ..clearLiveImages();
}

/// How the decoded pictures are dropped. Tests override it.
final clearDecodedPicturesProvider = Provider<void Function()>((ref) => clearDecodedPictures);

/// Whenever the session ends (signed out, expired, revoked, the account
/// deleted), the pictures of the account that was signed in are dropped
/// from memory, and a shared outfit picture still on the phone is deleted,
/// so that the next person on this phone never sees them.
/// The tokens are deleted by the session itself; the per-user keys
/// (`LocalUserData`) stay, because they are keyed by the user's id.
final signedOutCleanupProvider = Provider<void>((ref) {
  final session = ref.watch(sessionControllerProvider);
  final clear = ref.watch(clearDecodedPicturesProvider);
  final clearShared = ref.watch(clearSharedPicturesProvider);
  bool signedOut(AuthState s) => s is Unauthenticated || s is SessionExpired;
  var wasSignedOut = signedOut(session.state);
  void heard() {
    final now = signedOut(session.state);
    if (now && !wasSignedOut) {
      clear();
      unawaited(clearShared());
    }
    wasSignedOut = now;
  }

  session.addListener(heard);
  ref.onDispose(() => session.removeListener(heard));
});
