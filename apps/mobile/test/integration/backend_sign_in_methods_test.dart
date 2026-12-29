// Real-backend integration: "Kirish usullari" (AU) against a running Lookly
// backend (apps/api) with its worker. Skipped unless ATLAS_IT_BASE_URL and
// ATLAS_IT_MAIL_OUTBOX are set; see backend_session_test.dart for how to run.
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/legal/consent_gate.dart';
import 'package:atlas_mobile/core/legal/legal_repository.dart';
import 'package:atlas_mobile/core/network/api_error_code.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/profile/profile_repository.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/features/profile/data/contact_link_repository.dart';
import 'package:flutter_test/flutter_test.dart';

import 'backend_session_test.dart';

Matcher _refused(ApiErrorCode why) => throwsA(isA<ApiHttpFailure>().having((f) => f.code, 'code', why));

void main() {
  group('real backend: the sign-in methods', skip: backendSkip, () {
    test('an address changed by its code: the profile has it, confirmed, and it signs in to this account', () async {
      final d = await registered();
      final link = ContactLinkRepository(d.client);
      final email = freshEmail();
      final code = await d.codeFor(email, link.requestCode);
      await expectLater(
        link.verify(ContactChannel.email, email, code == '000000' ? '111111' : '000000'),
        _refused(ApiErrorCode.emailCodeInvalid),
      );
      await link.verify(ContactChannel.email, email, code);
      final profile = await ProfileRepository(d.client).get();
      expect(profile.email, email);
      expect(profile.emailVerified, isTrue);

      // The confirmed one again is refused on its field, before any mail.
      await expectLater(link.requestCode(ContactChannel.email, email), _refused(ApiErrorCode.validationError));

      final other = Device();
      await other.session.restore();
      await other.signIn(email);
      expect(other.stored!.user.id, d.stored!.user.id);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('an address of another account: CONFLICT after the right code, and nothing changes', () async {
      final d = await registered();
      final mine = (await ProfileRepository(d.client).get()).email;
      final other = await registered();
      final theirs = (await ProfileRepository(other.client).get()).email!;
      final link = ContactLinkRepository(d.client);
      final code = await d.codeFor(theirs, link.requestCode);
      await expectLater(link.verify(ContactChannel.email, theirs, code), _refused(ApiErrorCode.conflict));
      expect((await ProfileRepository(d.client).get()).email, mine);
    }, timeout: const Timeout(Duration(minutes: 3)));

    for (final (what, replaced) in [
      ('its own address confirmed takes the number off', false),
      ('another address in its place leaves the number', true),
    ]) {
      test(
        'an address never confirmed: $what; both ask for the consent step again and keep the session',
        () async {
          final d = await registered();
          final phone = '+99890${(DateTime.now().microsecondsSinceEpoch % 10000000).toString().padLeft(7, '0')}';
          await inTestDatabase(
            'UPDATE "User" SET "emailVerifiedAt" = NULL, "phone" = \'$phone\' WHERE "id" = \'${d.stored!.user.id}\'',
          );
          final before = await ProfileRepository(d.client).get();
          expect(before.emailUnconfirmed, isTrue);
          expect(before.phone, phone);

          final link = ContactLinkRepository(d.client);
          final email = replaced ? freshEmail() : before.email!;
          await link.verify(ContactChannel.email, email, await d.codeFor(email, link.requestCode));
          await expectLater(ProfileRepository(d.client).get(), _refused(ApiErrorCode.consentRequired));
          final legal = LegalRepository(d.client);
          final standing = await legal.standing();
          expect(standing.consentRequired, isTrue);
          expect(standing.age, AgeStatus.missing);
          await legal.accept(version: (await legal.get()).version, birthDate: DateTime(1998, 3, 15));

          final after = await ProfileRepository(d.client).get();
          expect(after.email, email);
          expect(after.emailVerified, isTrue);
          expect(after.phone, replaced ? phone : null);
          expect(d.session.state, isA<Authenticated>());
        },
        skip: databaseSkip,
        timeout: const Timeout(Duration(minutes: 3)),
      );
    }
  });
}
