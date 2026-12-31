import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/widgets/empty_picture_card.dart';
import 'package:atlas_mobile/core/widgets/illustrated_page.dart';
import 'package:atlas_mobile/l10n/app_localizations.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';

void main() {
  setUpAll(loadAppFonts);

  for (final (width, scale) in [(320.0, 1.0), (320.0, 2.0), (360.0, 1.6), (430.0, 1.0)]) {
    for (final theme in [AtlasTheme.light(), AtlasTheme.dark()]) {
      testWidgets('$width pt at text $scale, ${theme.brightness.name}: the picture keeps its shape, no word is split, '
          'the title is a heading', (tester) async {
        final semantics = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            theme: theme,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: MediaQuery(
              data: MediaQueryData(textScaler: TextScaler.linear(scale)),
              child: Scaffold(
                body: SingleChildScrollView(
                  child: Center(
                    child: SizedBox(
                      width: width - 40,
                      child: const EmptyPictureCard(
                        illustration: 'assets/illustrations/empty_saved.webp',
                        title: 'Нет сохранённых образов',
                        message: 'Выберите образ и сохраните его.',
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        final picture = tester.getSize(find.byType(AspectRatio));
        expect(picture.width / picture.height, closeTo(Illustration.aspectRatio, 0.01));
        expect(picture.height, lessThanOrEqualTo(220));
        final title = find.text('Нет сохранённых образов');
        expect(tester.getSemantics(title), isSemantics(isHeader: true));
        final paragraph = tester.renderObject<RenderParagraph>(title);
        const word = 'сохранённых';
        final start = 'Нет сохранённых образов'.indexOf(word);
        final boxes = paragraph.getBoxesForSelection(
          TextSelection(baseOffset: start, extentOffset: start + word.length),
        );
        expect(boxes.map((b) => b.top).toSet(), hasLength(1), reason: 'the word stays on one line');
        semantics.dispose();
      });
    }
  }
}
