import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/garments.dart';
import '../support/journey.dart';

/// Journey 5 (docs/plan/M6.md): the account is deleted from the profile
/// after typing the confirmation word; the app signs out, and the same
/// address makes a new, empty account.
void main() {
  testWidgets('the account is deleted: its address opens a new, empty account', (tester) async {
    final app = JourneyApp(tester);
    await app.start();
    final who = await app.registerNewUser();
    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    await app.addGarment(Garment.shirt);

    await app.tapKey('profile.open');
    await app.scrollTo(find.byKey(const Key('profile.delete')));
    await app.tapKey('profile.delete');
    await app.type('delete.typed', 'O‘CHIRISH');
    await app.tapKey('delete.confirm');

    await app.waitFor(find.byKey(const Key('email.address')));
    await app.signIn(who);
    // Asked as a new account is, and nothing of the old one is left.
    await app.waitFor(find.text('Yana bir qadam'));
    await app.passConsentStep();
    await app.tapKey('onboarding.skipAll');
    await app.waitFor(find.byKey(const Key('home.outfits')));
    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    await app.finish();
  });
}
