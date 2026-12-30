import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/garments.dart';
import '../support/journey.dart';

/// Journey 2 (docs/plan/M6.md): a photo from the gallery becomes a wardrobe
/// item once the server has analysed it, and its page shows what it found.
void main() {
  testWidgets('a photo from the gallery becomes an analysed wardrobe item', (tester) async {
    final app = JourneyApp(tester);
    await app.start();
    await app.registerNewUser();

    await app.tab('Garderob');
    await app.waitFor(find.byKey(const Key('wardrobe.empty')));
    await app.addGarment(Garment.jeans);

    await app.tap(app.wardrobeItems);
    await app.waitFor(find.byKey(const Key('item.name')));
    // The mock analysis reads "jeans" from the file name and dark blue from
    // the pixels; the app names the item from what it found.
    expect(tester.widget<Text>(find.byKey(const Key('item.name'))).data, 'To‘q ko‘k jinsi');
    await app.finish();
  });
}
