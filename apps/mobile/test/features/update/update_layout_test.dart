import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/faded_edges.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import 'update_screen_test.dart' show path, pumpApp;

/// The update screen with the app's real font: on a small phone with large
/// text the page is taller than the screen, so its cut edge fades (the sign
/// that it scrolls, as on the intro slides) and its end — "Yangilash" and the
/// version — scrolls into view whole, clear of the fade.
void main() {
  setUpAll(loadAppFonts);

  Future<void> open(WidgetTester tester, double w, double h, double top, double bottom, double scale) async {
    tester.view.physicalSize = Size(w * 3, h * 3);
    tester.view.devicePixelRatio = 3;
    tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final (_, c, _) = await pumpApp(tester, version: JsonReply(200, {'minimumVersion': '1.2.0'}));
    expect(path(c), AtlasRoutes.update);
    expect(tester.takeException(), isNull);
  }

  Finder page() => find.byType(Scrollable).first;

  for (final (w, h, top, bottom) in [(360.0, 740.0, 24.0, 16.0), (320.0, 568.0, 20.0, 0.0)]) {
    testWidgets('$w×$h at text 1.6: the cut edge fades; "Yangilash" and the version scroll into view whole', (
      tester,
    ) async {
      await open(tester, w, h, top, bottom, 1.6);
      // The page is taller than the screen here, and inside a fade.
      final area = tester.getRect(page());
      expect(tester.state<ScrollableState>(page()).position.maxScrollExtent, greaterThan(0));
      expect(find.ancestor(of: page(), matching: find.byType(FadedEdges)), findsOneWidget);
      // At the end, the button and the version end above the fade.
      await tester.drag(page(), const Offset(0, -3000));
      await tester.pump(const Duration(seconds: 1));
      final button = tester.getRect(find.byKey(const Key('update.store')));
      final version = tester.getRect(find.byKey(const Key('update.version')));
      expect(button.top, greaterThanOrEqualTo(area.top + AtlasSpacing.md), reason: 'the button clear of the top fade');
      expect(version.top, greaterThan(button.bottom));
      expect(version.bottom, lessThanOrEqualTo(area.bottom - AtlasSpacing.md + 0.5), reason: 'clear of the fade');
      expect(area.bottom, lessThanOrEqualTo(h - bottom + 0.5), reason: 'above the home indicator');
    });
  }

  testWidgets('390×844 at text 1.0: everything fits, nothing scrolls and nothing sits under the fade', (tester) async {
    await open(tester, 390, 844, 47, 34, 1.0);
    final area = tester.getRect(page());
    expect(tester.state<ScrollableState>(page()).position.maxScrollExtent, 0);
    final illustration = tester.getRect(find.byKey(const Key('update.illustration')));
    final version = tester.getRect(find.byKey(const Key('update.version')));
    expect(illustration.top, greaterThanOrEqualTo(area.top + AtlasSpacing.md));
    expect(version.bottom, lessThanOrEqualTo(area.bottom - AtlasSpacing.md));
  });
}
