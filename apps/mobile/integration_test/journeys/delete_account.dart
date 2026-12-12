import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/garments.dart';
import '../support/journey.dart';

/// Journey 5 (docs/plan/M6.md): the account is deleted from the profile
/// after typing the confirmation word; the app signs out and the old
/// password no longer opens it.
void main() {
  testWidgets('the account is deleted and can no longer be signed in to', (tester) async {
    final app = JourneyApp(tester);
    await app.start();
    final who = await app.registerNewUser();
    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    await app.addGarment(Garment.shirt);

    await app.tab('Profil');
    await app.scrollTo(find.byKey(const Key('profile.delete')));
    await app.tapKey('profile.delete');
    await app.type('delete.typed', 'O‘CHIRISH');
    await app.tapKey('delete.confirm');

    await app.waitFor(find.byKey(const Key('login.email')));
    await app.signIn(who);
    await app.waitFor(find.text('Email yoki parol noto‘g‘ri.'));
    expect(find.byKey(const Key('home.addItem')), findsNothing);
  });
}
