import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/journey.dart';

/// Journey 1 (docs/plan/M6.md): a new user's first steps, signing out and
/// signing in again, on a device against the journey server.
void main() {
  testWidgets('a new user signs in with a new address, skips onboarding, signs out and signs in again', (tester) async {
    final app = JourneyApp(tester);
    await app.start();

    final who = await app.registerNewUser();

    await app.tapKey('profile.open');
    // The email is drawn with break points after '@' and '.'; its
    // accessible label is the address itself.
    await app.waitFor(find.byWidgetPredicate((w) => w is Text && w.semanticsLabel == who.email));
    await app.scrollTo(find.byKey(const Key('profile.logout')));
    await app.tapKey('profile.logout');
    await app.waitFor(find.byKey(const Key('email.address')));

    // The account is known now: straight home, with no consent step.
    await app.signIn(who);
    await app.waitFor(find.byKey(const Key('home.outfits')));
    await app.finish();
  });
}
