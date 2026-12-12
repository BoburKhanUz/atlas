import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/garments.dart';
import '../support/journey.dart';

/// Journey 3 (docs/plan/M6.md): with a top, trousers and shoes in the
/// wardrobe, the app suggests outfits; one is saved and opened.
void main() {
  testWidgets('outfits are suggested from the wardrobe, and one is saved and opened', (tester) async {
    final app = JourneyApp(tester);
    await app.start();
    await app.registerNewUser();

    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    for (final garment in Garment.values) {
      await app.addGarment(garment);
    }

    await app.tab('Obrazlar');
    await app.tapKey('outfits.generate');
    final save = keyed(RegExp(r'^candidate\.[^.]+\.save$'));
    await app.tap(save);
    final open = keyed(RegExp(r'^candidate\.[^.]+\.open$'));
    await app.tap(open);

    // The saved outfit's page lists its garments: a top, trousers, shoes.
    await app.waitFor(find.byKey(const Key('outfitDetail.name')));
    final items = keyed(RegExp(r'^outfitDetail\.item\.[^.]+$'));
    await app.scrollTo(items.last);
    expect(items, findsNWidgets(3));
  });
}
