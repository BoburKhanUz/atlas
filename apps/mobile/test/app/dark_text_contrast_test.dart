import 'package:atlas_mobile/core/design/palette.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/tokens_test.dart' show contrast;
import '../support/main_screens.dart';
import '../support/screens_app.dart';

/// No text in the dark look keeps a light-theme colour (M4): every word on
/// the main screens and the forms reads at least 3:1 against the dark page.
/// A colour baked into a style constant (the light ink, the light grey)
/// fails here; text on the violet cards and pills is white and passes.
void main() {
  final screens = <MainScreen>[
    ...mainScreens,
    (name: 'register', signedIn: false, open: (a) => a.go(AtlasRoutes.register)),
    (name: 'forgot_password', signedIn: false, open: (a) => a.go(AtlasRoutes.forgotPassword)),
    (name: 'phone', signedIn: false, open: (a) => a.go(AtlasRoutes.phoneSignIn)),
    (name: 'password_change', signedIn: true, open: (a) => a.go(AtlasRoutes.profilePassword)),
    (name: 'profile_edit', signedIn: true, open: (a) => a.go(AtlasRoutes.profileEdit)),
    (name: 'stylist', signedIn: true, open: (a) => a.go(AtlasRoutes.stylist)),
    (name: 'stylist_new', signedIn: true, open: (a) => a.go(AtlasRoutes.stylistNew)),
    (name: 'add_item', signedIn: true, open: (a) => a.go(AtlasRoutes.wardrobeAdd)),
    (name: 'edit_item', signedIn: true, open: (a) => a.go(AtlasRoutes.wardrobeItemEdit('top1'))),
    (name: 'delete_account', signedIn: true, open: (a) => a.go(AtlasRoutes.profileDelete)),
    (name: 'about', signedIn: true, open: (a) => a.go(AtlasRoutes.profileAbout)),
  ];

  for (final screen in screens) {
    testWidgets('${screen.name}: every text reads on the dark page', (tester) async {
      final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: Brightness.dark);
      await app.start(signedIn: screen.signedIn);
      await screen.open(app);
      final ground = AtlasPalette.dark.background;
      final faint = <String>[];
      for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>()) {
        void visit(InlineSpan span, Color? inherited) {
          final color = span.style?.color ?? inherited;
          if (span is TextSpan) {
            final words = span.text?.trim() ?? '';
            if (words.isNotEmpty && color != null && color.a > 0) {
              final seen = Color.alphaBlend(color, ground);
              final ratio = contrast(seen, ground);
              if (ratio < 3) faint.add('"$words" ${seen.toARGB32().toRadixString(16)} ${ratio.toStringAsFixed(2)}:1');
            }
            for (final child in span.children ?? const <InlineSpan>[]) {
              visit(child, color);
            }
          }
        }

        visit(paragraph.text, null);
      }
      expect(faint, isEmpty, reason: 'text too faint on the dark page');
    });
  }
}
