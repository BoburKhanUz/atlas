import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/widgets/illustrated_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/l10n.dart';

/// The owner's illustrations are painted on white (M4): on a light page they
/// stand as they are; on a dark one the white is a rounded picture card.
void main() {
  Future<void> pump(WidgetTester tester, ThemeData theme) => tester.pumpWidget(
    MaterialApp(
      locale: testLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      theme: theme,
      home: const Scaffold(
        body: IllustrationTile(child: SizedBox(key: Key('art'), width: 100, height: 75)),
      ),
    ),
  );

  testWidgets('light page: the picture as it is', (tester) async {
    await pump(tester, AtlasTheme.light());
    expect(find.ancestor(of: find.byKey(const Key('art')), matching: find.byType(ClipRRect)), findsNothing);
  });

  testWidgets('dark page: a rounded picture card', (tester) async {
    await pump(tester, AtlasTheme.dark());
    final clip = tester.widget<ClipRRect>(
      find.ancestor(of: find.byKey(const Key('art')), matching: find.byType(ClipRRect)),
    );
    expect(clip.borderRadius, isNot(BorderRadius.zero));
  });

  testWidgets('an Illustration stands in its tile', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: testLocale,
        localizationsDelegates: testLocalizationsDelegates,
        supportedLocales: testSupportedLocales,
        theme: AtlasTheme.dark(),
        home: const Scaffold(body: Illustration(asset: 'assets/illustrations/intro_outfit.webp')),
      ),
    );
    expect(find.byType(IllustrationTile), findsOneWidget);
    expect(find.descendant(of: find.byType(IllustrationTile), matching: find.byType(ClipRRect)), findsOneWidget);
  });
}
