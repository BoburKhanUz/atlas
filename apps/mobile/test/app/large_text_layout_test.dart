import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/fake_session.dart';
import '../support/main_screens.dart';
import '../support/screens_app.dart';

/// Every main screen lays out at the largest text the app follows (2.0) on
/// the smallest phone (320×568) and a common one (360×800), in both looks:
/// scrolled from top to bottom, nothing overflows (M4). Text that wraps or
/// a page that scrolls is fine; a RenderFlex overflow fails the test.
void main() {
  final screens = [
    ...mainScreens,
    // The longest name of a city beside its label.
    (
      name: 'telegram_samarkand',
      signedIn: true,
      open: (ScreensApp a) => a.openTelegram(
        profileTelegramJson(settings: telegramNoticesJson(morningOutfit: true, morningCity: 'samarkand')),
      ),
    ),
  ];
  for (final size in const [Size(320, 568), Size(360, 800)]) {
    for (final screen in screens) {
      for (final brightness in Brightness.values) {
        final look = brightness == Brightness.dark ? 'dark' : 'light';
        testWidgets('${screen.name}, ${size.width.toInt()}×${size.height.toInt()}, $look, text 2.0', (tester) async {
          final app = ScreensApp(tester, size: size, textScale: 2.0, brightness: brightness);
          await app.start(signedIn: screen.signedIn);
          await screen.open(app);
          expect(tester.takeException(), isNull);
          final scrollables = find.byType(Scrollable);
          if (scrollables.evaluate().isEmpty) return app.close();
          // Down to the end, then back up (a chat starts at its end).
          for (final dy in [-300.0, 300.0]) {
            for (var i = 0; i < 8; i++) {
              await tester.dragFrom(Offset(size.width / 2, size.height / 2), Offset(0, dy));
              await tester.pump(const Duration(milliseconds: 300));
              await app.settle();
              expect(tester.takeException(), isNull);
            }
          }
          await app.close();
        });
      }
    }
  }
}
