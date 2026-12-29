import 'package:atlas_mobile/core/session/account_maybe_deleted.dart';
import 'package:atlas_mobile/core/session/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The regression this guards in the full app (clearing it while the next
/// screen builds, after a sign-in from above the covered sign-in screen) is
/// covered by `test/features/auth/sign_in_test.dart`.
void main() {
  test('"may be deleted" lasts until the next sign-in, which ends it', () async {
    final h = SessionHarness();
    final c = ProviderContainer(overrides: [sessionControllerProvider.overrideWithValue(h.session)]);
    addTearDown(c.dispose);
    c.listen(accountMaybeDeletedProvider, (_, _) {});
    await h.session.restore();
    c.read(accountMaybeDeletedProvider.notifier).mark();
    expect(c.read(accountMaybeDeletedProvider), isTrue);
    h.backend.script(P.emailVerify, [JsonReply(400, errorBody('EMAIL_CODE_INVALID'))]);
    await expectLater(h.session.signInWithEmail(email: 'a@test.local', code: '123456'), throwsA(anything));
    expect(c.read(accountMaybeDeletedProvider), isTrue, reason: 'a refused sign-in is no sign-in');
    h.backend.script(P.emailVerify, [JsonReply(200, pairJson(1))]);
    await h.session.signInWithEmail(email: 'a@test.local', code: '123456');
    expect(c.read(accountMaybeDeletedProvider), isFalse);
  });
}
