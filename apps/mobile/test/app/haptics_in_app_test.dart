import 'package:atlas_mobile/core/design/theme_preference.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/screens_app.dart';

/// Haptics on the screens (M4, `references/ui-checklist.md`): a selection
/// tick when the outfits section or the look changes, none for opening a
/// sheet or tapping what is already chosen.
void main() {
  late List<String> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
        return null;
      },
    );
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );

  Future<ScreensApp> open(WidgetTester tester, String location) async {
    final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: Brightness.light);
    await app.start();
    await app.go(location);
    haptics.clear();
    return app;
  }

  testWidgets('the outfits sections: a tick for another section, none for the open one', (tester) async {
    final app = await open(tester, AtlasRoutes.outfits);
    await app.tap(find.byKey(const Key('outfits.tab.suggest')));
    expect(haptics, isEmpty, reason: 'already open');
    await app.tap(find.byKey(const Key('outfits.tab.saved')));
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('the look: opening the choices is silent; a new look ticks; the same look does not', (tester) async {
    final app = await open(tester, AtlasRoutes.profile);
    final row = find.byKey(const Key('profile.theme'));
    await tester.scrollUntilVisible(row, 200, scrollable: find.byType(Scrollable).first);
    await app.tap(row);
    expect(find.byKey(const Key('profile.themeSheet')), findsOneWidget);
    expect(haptics, isEmpty, reason: 'opening the sheet is not a choice');
    await app.tap(find.byKey(const Key('profile.theme.dark')));
    expect(app.preference, ThemePreference.dark);
    expect(haptics, ['HapticFeedbackType.selectionClick']);

    await app.tap(row);
    await app.tap(find.byKey(const Key('profile.theme.dark')));
    expect(find.byKey(const Key('profile.themeSheet')), findsNothing);
    expect(haptics, hasLength(1), reason: 'the look did not change');
  });
}
