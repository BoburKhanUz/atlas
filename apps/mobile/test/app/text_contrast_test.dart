import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../core/design/tokens_test.dart' show contrast;
import '../features/wardrobe/wardrobe_stats_test.dart' show statsJson;
import '../support/fake_http.dart';
import '../support/fake_session.dart';
import '../support/main_screens.dart';
import '../support/premium_fixtures.dart';
import '../support/screens_app.dart';

/// No text is hard to read, in either look (M4): every word on the main
/// screens, the forms, the intro pictures and the empty states
/// reads at least 3:1 against what is actually painted behind it — a card, a
/// filled button, a violet pill or the light pill of an illustration — not
/// merely against the page.
///
/// The ground is read from the drawn screen: the most common colour inside
/// the text's box (the glyphs cover the lesser part of it). What is not
/// painted (offstage, a hidden tab, clipped out of its list) is left out,
/// and so are the parts of a box that something covers (the tab bar over a
/// list, the fade above it) or that a fading mask does not keep whole; the
/// rest is measured. Text dimmed on purpose (a disabled control at half
/// opacity) is not checked.
void main() {
  final screens = <_Screen>[
    for (final s in mainScreens) _screen(s.name, s.open, signedIn: s.signedIn),
    _screen('sign_in_closed', (a) => a.closeSignIn(), signedIn: false),
    _screen('phone_with_number', (a) async {
      await a.openSignIn(ContactChannel.phone);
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
    _screen('link_email', (a) => a.go(AtlasRoutes.profileEmail)),
    _screen('confirm_email', (a) => a.openEmailConfirm()),
    _screen('profile_edit', (a) => a.go(AtlasRoutes.profileEdit)),
    _screen('stylist', (a) => a.go(AtlasRoutes.stylist)),
    _screen('stylist_new', (a) async {
      await a.go(AtlasRoutes.stylist);
      await a.tap(find.byKey(const Key('stylist.new')));
    }),
    _screen('stylist_chats', (a) => a.go(AtlasRoutes.stylistChats)),
    _screen('add_item', (a) => a.go(AtlasRoutes.wardrobeAdd)),
    _screen('edit_item', (a) => a.go(AtlasRoutes.wardrobeItemEdit('top1'))),
    _screen('delete_account', (a) => a.go(AtlasRoutes.profileDelete)),
    _screen('about', (a) => a.go(AtlasRoutes.profileAbout)),
    // B11: the paywall to a Premium user (the violet state line), Premium
    // on the profile, and a Premium-only section offering the paywall.
    _screen('paywall_premium', (a) async {
      await a.enablePayments(premiumJson());
      await a.go(AtlasRoutes.premium);
    }),
    _screen('profile_premium', (a) async {
      await a.enablePayments();
      await a.go(AtlasRoutes.profile);
    }),
    _screen('stats_premium_offer', (a) async {
      final body = statsJson(withBalance: false, itemCount: 40);
      (body['stats']! as Map<String, Object?>)['balanceLocked'] = true;
      a.h.backend.handlers[P.wardrobeStats] = (_) => JsonReply(200, body);
      await a.enablePayments();
      await a.go(AtlasRoutes.profileStats);
    }),
    // M3's language screens: the first launch (the phone in Uzbek) and the
    // profile's picker in Russian.
    _screen('language_first_launch', (a) async {}, signedIn: false, language: null),
    _screen('language_picker_ru', (a) => a.go(AtlasRoutes.profileLanguage), language: AppLanguage.ru),
  ];

  for (final look in Brightness.values) {
    for (final screen in screens) {
      testWidgets('${screen.name}, ${look.name}: every text reads on what is behind it', (tester) async {
        final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: look);
        await app.start(
          signedIn: screen.signedIn,
          showIntro: screen.showIntro,
          emptyOutfits: screen.emptyOutfits,
          language: screen.language,
        );
        await screen.open(app);
        final report = await checkTexts(tester);
        expect(report.faint, isEmpty, reason: 'text too faint on its ground');
        await app.close();
      });
    }
  }

  // The checker itself: the texts that the rules above once skipped by
  // mistake are measured — hints and labels inside text fields, a paragraph
  // whose last line touches the fade above the tab bar, rows near the bottom
  // of a page that fades only at its top, and pills in a row that fades only
  // at its right end.
  final probes = <(String, Opener, bool, List<String>)>[
    ('sign_in', (a) => a.openSignIn(ContactChannel.email), false, ['siz@example.com']),
    ('phone', (a) => a.openSignIn(ContactChannel.phone), false, ['90 123 45 67']),
    ('stylist chat', (a) => a.go(AtlasRoutes.stylist), true, ['Stilistga yozing']),
    ('home', _homeLineIntoTheFade, true, [_homeLine]),
    ('item', (a) => a.go(AtlasRoutes.wardrobeItem('top1')), true, ['Uslub', 'Kundalik']),
    ('wardrobe', (a) => a.go(AtlasRoutes.wardrobe), true, ['Hammasi', 'Ustki kiyim', 'Ko‘ylaklar']),
  ];
  for (final (name, open, signedIn, words) in probes) {
    testWidgets('the checker measures $words on $name', (tester) async {
      final app = ScreensApp(tester, size: const Size(360, 800), textScale: 1, brightness: Brightness.dark);
      await app.start(signedIn: signedIn);
      await open(app);
      final report = await checkTexts(tester);
      for (final w in words) {
        expect(report.measured, contains(w), reason: 'skipped: ${report.skipped[w] ?? 'not found'}');
      }
    });
  }
}

const _homeLine = 'Ertalab salqin, shuning uchun futbolka ustidan kurtka.';

/// Home on a phone just short enough that the last line of the outfit's text
/// stands in the fade right above the tab bar.
Future<void> _homeLineIntoTheFade(ScreensApp app) async {
  await app.go(AtlasRoutes.home);
  double bottom() => app.tester.getRect(find.text(_homeLine)).bottom;
  double bar() => app.tester.getRect(find.byType(LooklyTabBar)).top;
  final view = app.tester.view;
  view.physicalSize = Size(
    view.physicalSize.width,
    view.physicalSize.height - (bar() - bottom()) * view.devicePixelRatio,
  );
  await app.tester.pump(const Duration(seconds: 1));
  expect(bottom(), moreOrLessEquals(bar(), epsilon: 2));
}

typedef Opener = Future<void> Function(ScreensApp app);

typedef _Screen = ({String name, bool signedIn, bool showIntro, bool emptyOutfits, AppLanguage? language, Opener open});

_Screen _screen(
  String name,
  Opener open, {
  bool signedIn = true,
  bool showIntro = false,
  bool emptyOutfits = false,
  AppLanguage? language = AppLanguage.uz,
}) =>
    (name: name, signedIn: signedIn, showIntro: showIntro, emptyOutfits: emptyOutfits, language: language, open: open);

/// What [checkTexts] found: each text under 3:1 against its drawn ground,
/// the words it measured, and why it left the others out.
final class ContrastReport {
  final faint = <String>[];
  final measured = <String>{};
  final skipped = <String, String>{};
}

/// Measures each visible text against the colour drawn behind it.
Future<ContrastReport> checkTexts(WidgetTester tester) async {
  final view = tester.binding.renderViews.first;
  final ratio = tester.view.devicePixelRatio;
  final physical = tester.view.physicalSize;
  final layer = view.debugLayer! as OffsetLayer;
  final masks = <RenderShaderMask, _MaskAlpha>{};
  late final ByteData pixels;
  await tester.runAsync(() async {
    final image = await layer.toImage(Offset.zero & physical);
    pixels = (await image.toByteData())!;
    image.dispose();
    // How much of what is under each fading mask stays: its own picture.
    for (final m in tester.allRenderObjects.whereType<RenderShaderMask>()) {
      if (m.attached && m.hasSize && !m.size.isEmpty) masks[m] = await _MaskAlpha.of(m);
    }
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
  final report = ContrastReport();
  for (final paragraph in tester.allRenderObjects.whereType<RenderParagraph>()) {
    if (!paragraph.attached || !paragraph.hasSize || paragraph.size.isEmpty) continue;
    final words = paragraph.text.toPlainText(includeSemanticsLabels: false).trim();
    void skip(String why) => report.skipped[words] = why;

    // Painted at all, and where: not offstage, not a hidden child of an
    // indexed stack, not on a page under another, and within every clip of
    // its ancestors (a list's viewport, a rounded card).
    final area = _paintedArea(paragraph, screen);
    if (area == null) {
      skip('not painted');
      continue;
    }
    if (!_onTopPage(paragraph)) {
      skip('on a page under another');
      continue;
    }
    // Where it is drawn (a FittedBox or a transform scales it).
    final box = MatrixUtils.transformRect(paragraph.getTransformTo(null), Offset.zero & paragraph.size).intersect(area);
    if (box.width < 2 || box.height < 2) {
      skip('clipped out');
      continue;
    }
    final dimmed = _dimmedOnPurpose(paragraph);
    if (dimmed != null) {
      skip(dimmed);
      continue;
    }

    // What hides part of it: a fade or a surface painted over it (the tab
    // bar over the list), and the parts of a fading mask that are not fully
    // opaque. The rest of the box is measured.
    final covers = [...fades, ..._paintedOver(paragraph, screen)].where((c) => c.overlaps(box)).toList();
    final fading = [
      for (RenderObject? p = paragraph.parent; p != null; p = p.parent)
        if (p is RenderShaderMask && masks[p] != null) masks[p]!,
    ];
    bool shown(Offset at) => !covers.any((c) => c.contains(at)) && fading.every((m) => m.keeps(at));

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

    // The ground: the most common colour in the shown part of the text's box
    // apart from the glyphs' own (a gradient spreads the ground over many
    // shades, the glyphs share one), read in bins of 8 levels per channel
    // and averaged within its bin. Nothing but the text's colour: the text
    // is invisible.
    final counts = <int, (int, int, int, int)>{};
    var all = 0, kept = 0;
    for (var y = (box.top * ratio).floor(); y < math.min(height, (box.bottom * ratio).ceil()); y++) {
      for (var x = (box.left * ratio).floor(); x < math.min(width, (box.right * ratio).ceil()); x++) {
        all++;
        if (!shown(Offset((x + 0.5) / ratio, (y + 0.5) / ratio))) continue;
        kept++;
        final c = pixel(x, y);
        final r = (c.r * 255).round(), g = (c.g * 255).round(), b = (c.b * 255).round();
        if (inks.any((i) => (i.$1 - r).abs() <= 24 && (i.$2 - g).abs() <= 24 && (i.$3 - b).abs() <= 24)) continue;
        final bin = (r >> 3) << 10 | (g >> 3) << 5 | b >> 3;
        final (n, sr, sg, sb) = counts[bin] ?? (0, 0, 0, 0);
        counts[bin] = (n + 1, sr + r, sg + g, sb + b);
      }
    }
    // Too little of it shown in full to read a ground from (most of it under
    // the tab bar or in a fade): it is not what the eye reads either.
    if (kept < all / 4) {
      skip('mostly covered or faded');
      continue;
    }
    report.measured.add(words);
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
            report.faint.add(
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
  return report;
}

/// The part of the screen where [o] can be painted, or null when it is not
/// painted: an ancestor leaves it out (offstage, zero opacity, an indexed
/// stack's other children) or clips it away entirely.
Rect? _paintedArea(RenderObject o, Rect screen) {
  var area = screen;
  var child = o;
  for (var p = o.parent; p != null; child = p, p = p.parent) {
    if (!p.paintsChild(child)) return null;
    if (p is RenderIndexedStack) {
      final children = <RenderObject>[];
      p.visitChildren(children.add);
      if (p.index == null || children.indexOf(child) != p.index) return null;
    }
    final clip = p.describeApproximatePaintClip(child);
    if (clip != null) area = area.intersect(MatrixUtils.transformRect(p.getTransformTo(null), clip));
    if (area.isEmpty) return null;
  }
  return area;
}

/// Not on a page that another page is pushed over (kept for going back,
/// not painted, or under a sheet's scrim).
bool _onTopPage(RenderParagraph paragraph) {
  final creator = paragraph.debugCreator;
  if (creator is! DebugCreator) return true;
  final element = creator.element;
  return !element.mounted || (ModalRoute.of(element)?.isCurrent ?? true);
}

/// Why the text is drawn dimmed or recoloured on purpose, or null: a
/// disabled control at reduced opacity, or a mask that paints its own
/// colour over what it holds.
String? _dimmedOnPurpose(RenderObject o) {
  for (RenderObject? p = o.parent; p != null; p = p.parent) {
    if (p is RenderOpacity && p.opacity < 0.99) return 'dimmed';
    if (p is RenderAnimatedOpacity && p.opacity.value < 0.99) return 'dimmed';
    if (p is RenderShaderMask && !_MaskAlpha.fades(p.blendMode)) return 'recoloured by a mask';
  }
  return null;
}

/// The surfaces painted over [o] after it, in the stacks, page layouts and
/// overlays above it: anything that paints a fill (a card, a bar, a photo, a
/// blur), where it is painted.
List<Rect> _paintedOver(RenderObject o, Rect screen) {
  final over = <Rect>[];
  void surfaces(RenderObject r) {
    if (r is RenderBox && r.hasSize && _paintsFill(r)) {
      final area = _paintedArea(r, screen);
      if (area != null) {
        over.add(MatrixUtils.transformRect(r.getTransformTo(null), Offset.zero & r.size).intersect(area));
      }
    }
    r.visitChildren((c) {
      if (r.paintsChild(c)) surfaces(c);
    });
  }

  var child = o;
  for (var p = o.parent; p != null; child = p, p = p.parent) {
    final paintsInOrder =
        (p is RenderStack && p is! RenderIndexedStack) ||
        p is RenderCustomMultiChildLayoutBox ||
        p.runtimeType.toString() == '_RenderTheater';
    if (!paintsInOrder) continue;
    final children = <RenderObject>[];
    p.visitChildren(children.add);
    for (final later in children.skip(children.indexOf(child) + 1)) {
      if (p.paintsChild(later)) surfaces(later);
    }
  }
  return over;
}

bool _paintsFill(RenderBox r) {
  bool visible(Color? c) => c != null && c.a > 0;
  return switch (r) {
    RenderDecoratedBox(:final BoxDecoration decoration) =>
      visible(decoration.color) || decoration.gradient != null || decoration.image != null,
    RenderDecoratedBox(:final ShapeDecoration decoration) => visible(decoration.color) || decoration.gradient != null,
    RenderPhysicalModel(:final color) || RenderPhysicalShape(:final color) => visible(color),
    RenderImage(:final image) => image != null,
    RenderBackdropFilter() => true,
    _ => r.runtimeType.toString() == '_RenderColoredBox',
  };
}

/// A fading mask's own picture: how much of what it holds stays at each
/// point (a [BlendMode.dstIn] mask keeps its alpha, [BlendMode.dstOut] the
/// rest). Text is measured only where the mask keeps it whole.
final class _MaskAlpha {
  _MaskAlpha._(this._toLocal, this._alpha, this._width, this._height, this._out);

  static bool fades(BlendMode mode) => mode == BlendMode.dstIn || mode == BlendMode.dstOut;

  static Future<_MaskAlpha> of(RenderShaderMask mask) async {
    final width = mask.size.width.ceil(), height = mask.size.height.ceil();
    final recorder = ui.PictureRecorder();
    final bounds = Offset.zero & mask.size;
    Canvas(recorder).drawRect(bounds, Paint()..shader = mask.shaderCallback(bounds));
    final image = await recorder.endRecording().toImage(width, height);
    final data = (await image.toByteData())!;
    image.dispose();
    return _MaskAlpha._(
      Matrix4.tryInvert(mask.getTransformTo(null)) ?? Matrix4.identity(),
      data,
      width,
      height,
      mask.blendMode == BlendMode.dstOut,
    );
  }

  final Matrix4 _toLocal;
  final ByteData _alpha;
  final int _width, _height;
  final bool _out;

  bool keeps(Offset global) {
    final local = MatrixUtils.transformPoint(_toLocal, global);
    final x = local.dx.floor().clamp(0, _width - 1), y = local.dy.floor().clamp(0, _height - 1);
    final a = _alpha.getUint8((y * _width + x) * 4 + 3) / 255;
    return (_out ? 1 - a : a) >= 0.99;
  }
}

bool _underIgnorePointer(RenderObject o) {
  for (RenderObject? p = o.parent; p != null; p = p.parent) {
    if (p is RenderIgnorePointer && p.ignoring) return true;
  }
  return false;
}

String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';
