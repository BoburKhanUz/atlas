import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/rendering.dart' show RenderRepaintBoundary;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// The Lucide icons of the tab bar (owner, 2026-12-02) and the small SVG
/// path reader that draws them. Expected bounds are worked out by hand from
/// the path data.
/// The drawn extent of [p], sampled along the curve ([Path.getBounds] also
/// counts the curves' control points).
Rect tight(Path p) {
  var r = Rect.zero;
  var first = true;
  for (final m in p.computeMetrics()) {
    for (var i = 0; i <= 400; i++) {
      final at = m.getTangentForOffset(m.length * i / 400)!.position;
      r = first ? Rect.fromPoints(at, at) : r.expandToInclude(Rect.fromPoints(at, at));
      first = false;
    }
  }
  return r;
}

void main() {
  group('svgPath', () {
    void expectRect(Rect actual, Rect expected) {
      for (final (a, e) in [
        (actual.left, expected.left),
        (actual.top, expected.top),
        (actual.right, expected.right),
        (actual.bottom, expected.bottom),
      ]) {
        expect(a, moreOrLessEquals(e, epsilon: 0.01), reason: '$actual vs $expected');
      }
    }

    test('absolute and relative lines, H/V/h/v and close', () {
      expectRect(tight(svgPath('M2 2h4v4H2z')), const Rect.fromLTRB(2, 2, 6, 6));
      expectRect(tight(svgPath('M10 10L14 12V16l-6 0')), const Rect.fromLTRB(8, 10, 14, 16));
    });

    test('numbers without separators: ".5", "-1.5", "1-1"', () {
      expectRect(tight(svgPath('M.5-1.5l1 1')), const Rect.fromLTRB(0.5, -1.5, 1.5, -0.5));
      expectRect(tight(svgPath('M0 0l3-4')), const Rect.fromLTRB(0, -4, 3, 0));
    });

    test('a repeated command keeps going (implicit lineto after moveto)', () {
      expectRect(tight(svgPath('M1 1 5 1 5 5')), const Rect.fromLTRB(1, 1, 5, 5));
      expectRect(tight(svgPath('m1 1 2 0 0 2')), const Rect.fromLTRB(1, 1, 3, 3));
    });

    test('arcs: sweep 1 is clockwise on screen (y down), large-arc picks the long way', () {
      // A half circle of radius 1 from (0, 0) to (2, 0): clockwise on screen
      // goes over the top (y = -1), anticlockwise under (y = 1).
      expectRect(tight(svgPath('M0 0A1 1 0 0 1 2 0')), const Rect.fromLTRB(0, -1, 2, 0));
      expectRect(tight(svgPath('M0 0A1 1 0 0 0 2 0')), const Rect.fromLTRB(0, 0, 2, 1));
      // Radius 2 between (0, 0) and (2, 0): the short way bulges 0.27, the
      // long way 3.73 (2 ± √3).
      expectRect(tight(svgPath('M0 0A2 2 0 0 1 2 0')), const Rect.fromLTRB(0, -0.27, 2, 0));
      expectRect(tight(svgPath('M0 0A2 2 0 1 1 2 0')), const Rect.fromLTRB(-1, -3.73, 3, 0));
      // Flags written without spaces ("0 012 2" = 0, 1, 2, 2): a quarter
      // circle around (2, 0).
      expectRect(tight(svgPath('M0 0a2 2 0 012 2')), const Rect.fromLTRB(0, 0, 2, 2));
    });

    test('cubic curves, absolute and relative', () {
      expectRect(tight(svgPath('M0 0C0 4 4 4 4 0')), const Rect.fromLTRB(0, 0, 4, 3));
      expectRect(tight(svgPath('M6 10c0 1.1.9 2 2 2')), const Rect.fromLTRB(6, 10, 8, 12));
    });

    test('an unknown command is refused, not drawn wrong', () {
      expect(() => svgPath('M0 0X1 1'), throwsFormatException);
      // Commands no icon here uses are refused too, not guessed.
      expect(() => svgPath('M0 0S1 1 2 2'), throwsFormatException);
      expect(() => svgPath('M0 0Q1 1 2 2'), throwsFormatException);
      expect(() => svgPath('1 1'), throwsFormatException);
    });
  });

  group('the five tab icons', () {
    // Each drawing's extent in the 24×24 box, read off the official SVGs.
    final expected = {
      // The roof's peak: chord 2.582 under a radius-2 arc, 0.47 above y = 2.47.
      LucideGlyph.house: const Rect.fromLTRB(3, 2, 21, 21),
      LucideGlyph.shirt: const Rect.fromLTRB(2.25, 2, 21.75, 22),
      LucideGlyph.layers: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.sparkles: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.userRound: const Rect.fromLTRB(4, 3, 20, 21),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the outfit page icons', () {
    // Each drawing's extent in the 24×24 box, measured on the official SVGs
    // (Lucide 1.87.0) with the browser's getBBox.
    final expected = {
      LucideGlyph.bookmarkPlus: const Rect.fromLTRB(5, 3, 19, 21),
      LucideGlyph.bookmarkMinus: const Rect.fromLTRB(5, 3, 19, 21),
      LucideGlyph.gem: const Rect.fromLTRB(2, 3, 22, 22),
      LucideGlyph.heart: const Rect.fromLTRB(2, 3.98, 22, 21),
      LucideGlyph.plane: const Rect.fromLTRB(3, 2.81, 21.19, 21),
      LucideGlyph.sun: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.cloudSun: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.cloud: const Rect.fromLTRB(2, 5, 22, 19),
      LucideGlyph.cloudRain: const Rect.fromLTRB(2, 3, 22, 22),
      LucideGlyph.cloudLightning: const Rect.fromLTRB(2, 3, 22.01, 22),
      LucideGlyph.snowflake: const Rect.fromLTRB(2, 3, 22, 21),
      LucideGlyph.cloudFog: const Rect.fromLTRB(2, 3, 22, 21),
      LucideGlyph.thermometer: const Rect.fromLTRB(8, 2, 16, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the colour profile, legal and delete account page icons', () {
    // Measured on the official SVGs (Lucide 1.87.0) with the browser's getBBox.
    final expected = {
      LucideGlyph.contrast: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.wind: const Rect.fromLTRB(2, 4, 22, 20),
      LucideGlyph.fileWarning: const Rect.fromLTRB(4, 2, 20, 22),
      LucideGlyph.slidersHorizontal: const Rect.fromLTRB(3, 3, 21, 21),
      LucideGlyph.sparkles: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.palette: const Rect.fromLTRB(2, 2, 22, 22),
      LucideGlyph.smartphone: const Rect.fromLTRB(6, 2, 18, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });

      group('the shared state and banner icons', () {
        // Measured on the official SVGs (Lucide 1.87.0) with the browser's getBBox.
        final expected = {
          LucideGlyph.fileQuestionMark: const Rect.fromLTRB(4, 2, 20, 22),
          LucideGlyph.searchX: const Rect.fromLTRB(3, 3, 21, 21),
          LucideGlyph.wifiOff: const Rect.fromLTRB(2, 2, 22, 22),
          LucideGlyph.cloudOff: const Rect.fromLTRB(2, 2, 22, 22),
        };
        for (final MapEntry(key: glyph, value: rect) in expected.entries) {
          test('${glyph.name} sits where the SVG puts it', () {
            final bounds = tight(glyph.outline);
            expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
            expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
            expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
            expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
          });
        }
      });
    }
  });

  group('the icons that replace the last Material ones (M5.20)', () {
    // Measured on the official SVGs (Lucide 1.87.0) with the browser's getBBox.
    final expected = {
      LucideGlyph.mapPin: const Rect.fromLTRB(4, 2, 20, 22),
      LucideGlyph.chevronUp: const Rect.fromLTRB(6, 9, 18, 15),
      LucideGlyph.umbrella: const Rect.fromLTRB(2, 2, 22, 22),
      // M5.21.1: the phone's own location on the weather card's pills.
      LucideGlyph.locateFixed: const Rect.fromLTRB(2, 2, 22, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }

    // A chosen state ("Yoqdi" pressed, an outfit saved) fills the shape.
    // Points are in Lucide's 24 box; drawn at 48 px for a clean sample.
    Future<Color> colourAt(WidgetTester tester, LucideGlyph g, Offset p) async {
      final key = GlobalKey();
      await tester.pumpWidget(
        Center(
          child: RepaintBoundary(
            key: key,
            child: ColoredBox(
              color: const Color(0xFFFFFFFF),
              child: LucideIcon(g, size: 48, color: const Color(0xFF000000)),
            ),
          ),
        ),
      );
      final image = await tester.runAsync(
        () => (tester.renderObject(find.byKey(key)) as RenderRepaintBoundary).toImage(),
      );
      final bytes = await tester.runAsync(() => image!.toByteData());
      final i = ((p.dy * 2).floor() * image!.width + (p.dx * 2).floor()) * 4;
      return Color.fromARGB(255, bytes!.getUint8(i), bytes.getUint8(i + 1), bytes.getUint8(i + 2));
    }

    const ink = Color(0xFF000000);
    const paper = Color(0xFFFFFFFF);
    for (final (outline, filled, inside) in [
      (LucideGlyph.bookmark, LucideGlyph.bookmarkFilled, const Offset(12, 10)),
      (LucideGlyph.thumbsUp, LucideGlyph.thumbsUpFilled, const Offset(15, 16)),
      (LucideGlyph.thumbsDown, LucideGlyph.thumbsDownFilled, const Offset(9, 8)),
    ]) {
      testWidgets('${filled.name}: the same outline, filled inside', (tester) async {
        expect(filled.paths, outline.paths);
        expect(await colourAt(tester, outline, inside), paper, reason: 'the outline is hollow');
        expect(await colourAt(tester, filled, inside), ink, reason: 'the chosen state is filled');
      });
    }

    // A filled thumb keeps its cuff apart from the hand, as a filled thumb
    // icon does: the cuff is solid, then a thin gap beside the cuff's line
    // (x 7 up, x 17 down; stroke 2), then the solid hand.
    for (final (glyph, cuff, gap, hand) in [
      (LucideGlyph.thumbsUpFilled, const Offset(4, 16), const Offset(8.75, 16), const Offset(15, 16)),
      (LucideGlyph.thumbsDownFilled, const Offset(20, 8), const Offset(15.25, 8), const Offset(9, 8)),
    ]) {
      testWidgets('${glyph.name}, filled: the cuff stays apart from the hand', (tester) async {
        expect(await colourAt(tester, glyph, cuff), ink, reason: 'the cuff is solid');
        expect(await colourAt(tester, glyph, gap), paper, reason: 'a gap beside the cuff line');
        expect(await colourAt(tester, glyph, hand), ink, reason: 'the hand is solid');
      });
    }
  });

  group('the sign-in icons', () {
    // Worked out by hand from the Lucide data.
    final expected = {
      // The shackle: a radius-5 half circle on y = 7 reaches y = 2; the body 3..21 × 11..22.
      LucideGlyph.lock: const Rect.fromLTRB(3, 2, 21, 22),
      // Two radius-10.75 arcs over a 19.876 chord: 10.75 − √(10.75² − 9.938²) = 6.65, above
      // y = 11.652 and below y = 12.348.
      LucideGlyph.eye: const Rect.fromLTRB(2, 5, 22, 19),
      // The slash runs from (2, 2) to (22, 22).
      LucideGlyph.eyeOff: const Rect.fromLTRB(2, 2, 22, 22),
      // The tick: from (4, 12) down to (9, 17), up to (20, 6).
      LucideGlyph.check: const Rect.fromLTRB(4, 6, 20, 17),
      // Two diagonals of the square 6..18.
      LucideGlyph.x: const Rect.fromLTRB(6, 6, 18, 18),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
    test('key-round: the head at the top right, the shaft down to the bottom left corner', () {
      final bounds = tight(LucideGlyph.keyRound.outline);
      expect(bounds.left, moreOrLessEquals(2, epsilon: 0.3));
      expect(bounds.bottom, moreOrLessEquals(22, epsilon: 0.3));
      expect(bounds.right, greaterThan(20));
      expect(bounds.top, lessThan(4));
    });
  });

  group('the add-item icons', () {
    // Worked out by hand from the Lucide data.
    final expected = {
      // The body 2..22 × 7..20; the bump's top edge at y = 4.
      LucideGlyph.camera: const Rect.fromLTRB(2, 4, 22, 20),
      // The frame, a square 3..21.
      LucideGlyph.image: const Rect.fromLTRB(3, 3, 21, 21),
      // The slash runs from (2, 2) to (22, 22).
      LucideGlyph.imageOff: const Rect.fromLTRB(2, 2, 22, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the wardrobe statistics icons', () {
    // Worked out by hand from the Lucide data.
    final expected = {
      // The axis from (3, 3) down and along to (21, 21).
      LucideGlyph.chartColumn: const Rect.fromLTRB(3, 3, 21, 21),
      // The bulb, a circle of radius 6 about (12, 8), from x = 6 to 18 and
      // y = 2; the base line at y = 22.
      LucideGlyph.lightbulb: const Rect.fromLTRB(6, 2, 18, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the morning reminder icons', () {
    // Worked out by hand from the Lucide data.
    final expected = {
      // The dome, an arc of radius 6 about (12, 8), tops out at y = 2; the
      // rim's corners are arcs of radius 1 about (4, 16) and (20, 16), so
      // they reach x = 3 and 21; the clapper, an arc of radius 2 about
      // (12, 20), hangs down to y = 22.
      LucideGlyph.bell: const Rect.fromLTRB(3, 2, 21, 22),
      // The face, a circle of radius 10 about (12, 12).
      LucideGlyph.clock: const Rect.fromLTRB(2, 2, 22, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the size passport icons', () {
    // Worked out by hand from the Lucide data.
    final expected = {
      // The ruler's four corners are arcs of radius 2.4 about (4.4, 7),
      // (7, 4.4), (19.6, 17) and (17, 19.6): they reach 2 and 22 both ways.
      LucideGlyph.ruler: const Rect.fromLTRB(2, 2, 22, 22),
      // The front sheet is the 14 box at (8, 8); the back one's corner arc
      // of radius 2 about (4, 4) reaches x = 2 and y = 2.
      LucideGlyph.copy: const Rect.fromLTRB(2, 2, 22, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  group('the onboarding icons', () {
    // Worked out by hand from the Lucide data: thumbs-up's palm box runs from
    // x = 2 to the rounded corner at x ≈ 21.85 (the curve from (19.83, 10) to
    // (21.75, 12.56)), from the thumb's tip at y = 2 to the base at y = 22;
    // thumbs-down is the same shape turned half a turn about (12, 12).
    final expected = {
      LucideGlyph.thumbsUp: const Rect.fromLTRB(2, 2, 21.85, 22),
      LucideGlyph.thumbsDown: const Rect.fromLTRB(2.15, 2, 22, 22),
    };
    for (final MapEntry(key: glyph, value: rect) in expected.entries) {
      test('${glyph.name} sits where the SVG puts it', () {
        final bounds = tight(glyph.outline);
        expect(bounds.left, moreOrLessEquals(rect.left, epsilon: 0.3), reason: '$bounds');
        expect(bounds.top, moreOrLessEquals(rect.top, epsilon: 0.3), reason: '$bounds');
        expect(bounds.right, moreOrLessEquals(rect.right, epsilon: 0.3), reason: '$bounds');
        expect(bounds.bottom, moreOrLessEquals(rect.bottom, epsilon: 0.3), reason: '$bounds');
      });
    }
  });

  test('triangle-alert sits where the SVG puts it', () {
    // The sides end in corners of radius 2: the bottom edge at y = 21, the top
    // corner (centre y ≈ 4.99) reaches y ≈ 3, the side corners x ≈ 1.98 and 22.02.
    final bounds = tight(LucideGlyph.triangleAlert.outline);
    expect(bounds.left, moreOrLessEquals(2, epsilon: 0.3), reason: '$bounds');
    expect(bounds.top, moreOrLessEquals(3, epsilon: 0.3), reason: '$bounds');
    expect(bounds.right, moreOrLessEquals(22, epsilon: 0.3), reason: '$bounds');
    expect(bounds.bottom, moreOrLessEquals(21, epsilon: 0.3), reason: '$bounds');
  });

  test('wrench sits where the SVG puts it', () {
    // Worked out by hand: the head's two arcs are one circle of radius 6
    // about (16, 8), reaching y = 2 at the top and x = 22 on the right; the
    // handle ends in a half circle of radius 2.12 about (5.12, 18.88),
    // reaching x = 3 and y = 21.
    final bounds = tight(LucideGlyph.wrench.outline);
    expect(bounds.left, moreOrLessEquals(3, epsilon: 0.3), reason: '$bounds');
    expect(bounds.top, moreOrLessEquals(2, epsilon: 0.3), reason: '$bounds');
    expect(bounds.right, moreOrLessEquals(22, epsilon: 0.3), reason: '$bounds');
    expect(bounds.bottom, moreOrLessEquals(21, epsilon: 0.3), reason: '$bounds');
  });

  testWidgets('LucideIcon is a 24 pt square, hidden from screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: LucideIcon(LucideGlyph.house, color: AtlasColors.accent)),
      ),
    );
    expect(tester.getSize(find.byType(LucideIcon)), const Size(24, 24));
    expect(find.semantics.byPredicate((n) => n.label.isNotEmpty), findsNothing);
    semantics.dispose();
  });

  testWidgets('tab bar: the current tab a lavender pill with a violet icon and label; the rest grey-violet', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: LooklyTabBar(
            items: const [
              LooklyTab(label: 'Bosh sahifa', icon: LucideGlyph.house),
              LooklyTab(label: 'Garderob', icon: LucideGlyph.shirt),
            ],
            selectedIndex: 0,
            onSelected: (_) {},
          ),
        ),
      ),
    );
    final icons = tester.widgetList<LucideIcon>(find.byType(LucideIcon)).toList();
    expect(icons.map((i) => i.glyph), [LucideGlyph.house, LucideGlyph.shirt]);
    expect(icons.map((i) => i.size), [24, 24]);
    expect(icons.map((i) => i.color), [AtlasColors.accent, AtlasColors.tabInactive]);
    expect(tester.widget<Text>(find.text('Bosh sahifa')).style?.color, AtlasColors.accent);
    expect(tester.widget<Text>(find.text('Garderob')).style?.color, AtlasColors.tabInactive);
    final pills = tester
        .widgetList<AnimatedContainer>(find.byType(AnimatedContainer))
        .map((c) => (c.decoration! as BoxDecoration).color)
        .toList();
    expect(pills, [AtlasColors.accentSoft, null]);
  });
}
