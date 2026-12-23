import 'dart:math' as math;
import 'dart:typed_data';

import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/tokens_test.dart' show contrast;
import '../support/main_screens.dart';
import '../support/screens_app.dart';

/// No text is hard to read, in either look (M4): every word on the main
/// screens, the forms, the intro pictures and the empty states
/// reads at least 3:1 against what is actually painted behind it — a card, a
/// filled button, a violet pill or the light pill of an illustration — not
/// merely against the page.
///
/// The ground is read from the drawn screen: the most common colour inside
/// the text's box (the glyphs cover the lesser part of it). Text that is
/// covered (under the tab bar, say) or faded on purpose (a disabled control
/// drawn at half opacity, a list fading out at the edge of its area) is not
/// checked.
void main() {
  final screens = <({String name, bool signedIn, bool showIntro, bool emptyOutfits, Opener open})>[
    for (final s in mainScreens) _screen(s.name, s.open, signedIn: s.signedIn),
    _screen('register', (a) => a.go(AtlasRoutes.register), signedIn: false),
    _screen('forgot_password', (a) => a.go(AtlasRoutes.forgotPassword), signedIn: false),
    _screen('phone', (a) => a.go(AtlasRoutes.phoneSignIn), signedIn: false),
    _screen('phone_with_number', (a) async {
      await a.go(AtlasRoutes.phoneSignIn);
      await a.tester.enterText(find.byType(EditableText).first, '901234567');
      await a.settle();
    }, signedIn: false),
    _screen('intro_photo', (a) async {}, signedIn: false, showIntro: true),
    _screen('intro_outfit', (a) => a.tap(find.byKey(const Key('intro.next'))), signedIn: false, showIntro: true),
    _screen(
      'intro_stylist',
      (a) async {
        await a.tap(find.byKey(const Key('intro.next')));
        await a.tap(find.byKey(const Key('intro.next')));
      },
      signedIn: false,
      showIntro: true,
    ),
    _screen('outfits_empty', (a) async {
      await a.go(AtlasRoutes.outfits);
      await a.tap(find.byKey(const Key('outfits.tab.recent')));
    }, emptyOutfits: true),
    _screen('saved_empty', (a) async {
      await a.go(AtlasRoutes.outfits);
      await a.tap(find.byKey(const Key('outfits.tab.saved')));
    }, emptyOutfits: true),
    _screen('terms', (a) => a.go(AtlasRoutes.terms)),
    _screen('password_change', (a) => a.go(AtlasRoutes.profilePassword)),
    _screen('profile_edit', (a) => a.go(AtlasRoutes.profileEdit)),
    _screen('stylist', (a) => a.go(AtlasRoutes.stylist)),
    _screen('stylist_new', (a) => a.go(AtlasRoutes.stylistNew)),
    _screen('add_item', (a) => a.go(AtlasRoutes.wardrobeAdd)),
    _screen('edit_item', (a) => a.go(AtlasRoutes.wardrobeItemEdit('top1'))),
    _screen('delete_account', (a) => a.go(AtlasRoutes.profileDelete)),
    _screen('about', (a) => a.go(AtlasRoutes.profileAbout)),
  ];

  for (final look in Brightness.values) {
    for (final screen in screens) {
      testWidgets('${screen.name}, ${look.name}: every text reads on what is behind it', (tester) async {
        final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: look);
        await app.start(signedIn: screen.signedIn, showIntro: screen.showIntro, emptyOutfits: screen.emptyOutfits);
        await screen.open(app);
        final faint = await faintTexts(tester);
        expect(faint, isEmpty, reason: 'text too faint on its ground');
      });
    }
  }
}

typedef Opener = Future<void> Function(ScreensApp app);

({String name, bool signedIn, bool showIntro, bool emptyOutfits, Opener open}) _screen(
  String name,
  Opener open, {
  bool signedIn = true,
  bool showIntro = false,
  bool emptyOutfits = false,
}) => (name: name, signedIn: signedIn, showIntro: showIntro, emptyOutfits: emptyOutfits, open: open);

/// Each visible text whose colour is under 3:1 against its drawn ground.
Future<List<String>> faintTexts(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  final ratio = tester.view.devicePixelRatio;
  final physical = tester.view.physicalSize;
  final layer = view.debugLayer! as OffsetLayer;
  late final ByteData pixels;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & physical);
    pixels = (await image.toByteData())!;
    image.dispose();
  });
  final width = physical.width.round();
  final height = physical.height.round();
  Color pixel(int x, int y) {
    final i = (y * width + x) * 4;
    return Color.fromARGB(255, pixels.getUint8(i), pixels.getUint8(i + 1), pixels.getUint8(i + 2));
  }

  final screen = Offset.zero & (physical / ratio);
  // The fades that stand over a page's last rows above the tab bar and the
  // bottom buttons (a gradient from clear, letting touches through).
  final fades = [
    for (final d in tester.allRenderObjects.whereType<RenderDecoratedBox>())
      if (d.hasSize &&
          d.decoration is BoxDecoration &&
          ((d.decoration as BoxDecoration).gradient?.colors.any((c) => c.a == 0) ?? false) &&
          _underIgnorePointer(d))
        MatrixUtils.transformRect(d.getTransformTo(null), Offset.zero & d.size),
  ];
  final faint = <String>[];
  for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (!paragraph.attached || !paragraph.hasSize || paragraph.size.isEmpty) continue;
    // Where it is drawn (a FittedBox or a transform scales it).
    final box = MatrixUtils.transformRect(
      paragraph.getTransformTo(null),
      Offset.zero & paragraph.size,
    ).intersect(screen);
    if (box.width < 2 || box.height < 2) continue;
    if (_fadedOnPurpose(paragraph, box) || fades.any((f) => f.overlaps(box))) continue;
    // Covered by something else (the tab bar over the list, a sheet): not seen.
    final hit = HitTestResult();
    tester.binding.hitTestInView(hit, box.center, tester.view.viewId);
    if (!hit.path.any((e) => e.target == paragraph)) continue;

    // The text's own colours, opaque (their glyph pixels are not the ground).
    final inks = <(int, int, int)>[];
    void collect(InlineSpan span, Color? inherited) {
      final color = span.style?.color ?? inherited;
      if (span is TextSpan) {
        if ((span.text?.trim() ?? '').isNotEmpty && color != null) {
          inks.add(((color.r * 255).round(), (color.g * 255).round(), (color.b * 255).round()));
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          collect(child, color);
        }
      }
    }

    collect(paragraph.text, null);

    // The ground: the most common colour in the text's box apart from the
    // glyphs' own (a gradient spreads the ground over many shades, the
    // glyphs share one), read in bins of 8 levels per channel and averaged
    // within its bin. Nothing but the text's colour: the text is invisible.
    final counts = <int, (int, int, int, int)>{};
    for (var y = (box.top * ratio).floor(); y < math.min(height, (box.bottom * ratio).ceil()); y++) {
      for (var x = (box.left * ratio).floor(); x < math.min(width, (box.right * ratio).ceil()); x++) {
        final c = pixel(x, y);
        final r = (c.r * 255).round(), g = (c.g * 255).round(), b = (c.b * 255).round();
        if (inks.any((i) => (i.$1 - r).abs() <= 24 && (i.$2 - g).abs() <= 24 && (i.$3 - b).abs() <= 24)) continue;
        final bin = (r >> 3) << 10 | (g >> 3) << 5 | b >> 3;
        final (n, sr, sg, sb) = counts[bin] ?? (0, 0, 0, 0);
        counts[bin] = (n + 1, sr + r, sg + g, sb + b);
      }
    }
    final Color? ground;
    if (counts.isEmpty) {
      ground = null;
    } else {
      final (n, sr, sg, sb) = counts.values.reduce((a, b) => a.$1 >= b.$1 ? a : b);
      ground = Color.fromARGB(255, sr ~/ n, sg ~/ n, sb ~/ n);
    }

    void visit(InlineSpan span, Color? inherited) {
      final color = span.style?.color ?? inherited;
      if (span is TextSpan) {
        final words = span.text?.trim() ?? '';
        if (words.isNotEmpty && color != null && color.a > 0) {
          final seen = ground == null ? color : Color.alphaBlend(color, ground);
          final r = ground == null ? 1.0 : contrast(seen, ground);
          if (r < 3) {
            faint.add(
              '"$words" ${_hex(seen)} on ${ground == null ? 'its own colour' : _hex(ground)}: '
              '${r.toStringAsFixed(2)}:1 at $box (${paragraph.debugCreator})',
            );
          }
        }
        for (final child in span.children ?? const <InlineSpan>[]) {
          visit(child, color);
        }
      }
    }

    visit(paragraph.text, null);
  }
  return faint;
}

/// Drawn faded on purpose: a disabled control at half opacity, or text in
/// the band where a list fades out at the top or bottom of its area
/// ([FadedEdges], [AtlasSpacing.md] high).
bool _fadedOnPurpose(RenderObject o, Rect box) {
  for (RenderObject? p = o.parent; p != null; p = p.parent) {
    if (p is RenderOpacity && p.opacity < 0.99) return true;
    if (p is RenderAnimatedOpacity && p.opacity.value < 0.99) return true;
    if (p is RenderShaderMask && p.hasSize) {
      final area = MatrixUtils.transformRect(p.getTransformTo(null), Offset.zero & p.size);
      if (box.top < area.top + AtlasSpacing.md || box.bottom > area.bottom - AtlasSpacing.md) return true;
    }
  }
  return false;
}

bool _underIgnorePointer(RenderObject o) {
  for (RenderObject? p = o.parent; p != null; p = p.parent) {
    if (p is RenderIgnorePointer && p.ignoring) return true;
  }
  return false;
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
