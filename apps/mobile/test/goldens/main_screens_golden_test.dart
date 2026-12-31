import 'package:atlas_mobile/app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/main_screens.dart';
import '../support/screens_app.dart';

/// A picture of every main screen in the light and the dark look, at the
/// normal text size and at 2.0, on a 360×800 phone (M4). A change of look
/// shows as a changed picture in review: update them with
/// `flutter test --update-goldens test/goldens` only for an intended change,
/// and look at each new picture before committing it.
void main() {
  setUpAll(requireUtc);

  for (final screen in mainScreens) {
    for (final brightness in Brightness.values) {
      for (final scale in [1.0, 2.0]) {
        final look = brightness == Brightness.dark ? 'dark' : 'light';
        final name = '${screen.name}.$look.${scale.toStringAsFixed(0)}x';
        testWidgets('${screen.name}, $look, text ${scale}x', (tester) async {
          final app = ScreensApp(tester, size: const Size(360, 800), textScale: scale, brightness: brightness);
          await app.start(signedIn: screen.signedIn);
          await screen.open(app);
          expect(tester.takeException(), isNull);
          await expectLater(find.byType(AtlasApp), matchesGoldenFile('screens/$name.png'));
          await app.close();
        });
      }
    }
  }
}
