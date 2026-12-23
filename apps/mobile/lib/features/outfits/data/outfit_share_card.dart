import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/l10n/l10n.dart';
import '../domain/outfit_share.dart';

/// The shared picture of an outfit (R2, the owner's approved mockup of
/// 2026-12-20) as a PNG: the title and what it is for, the items on the
/// studio backdrop with their names, and the Lookly footer. Drawn with
/// `dart:ui` at a fixed 1080 × 1350, so it looks the same on every phone and
/// at every text size. [photos] are the decoded photos of [share]'s tiles, in
/// order; [mark] is the Lookly mark.
Future<Uint8List> drawOutfitShareCard({
  required OutfitShare share,
  required List<ui.Image> photos,
  required ui.Image mark,
}) async {
  assert(photos.length == share.tiles.length, 'one photo per tile');
  final paragraphs = <ui.Paragraph>[];
  try {
    return await _draw(share, photos, mark, (p) => paragraphs..add(p));
  } finally {
    for (final p in paragraphs) {
      p.dispose();
    }
  }
}

Future<Uint8List> _draw(
  OutfitShare share,
  List<ui.Image> photos,
  ui.Image mark,
  void Function(ui.Paragraph) keep,
) async {
  ui.Paragraph text(
    String s, {
    required double size,
    required FontWeight weight,
    required Color color,
    required double width,
    int lines = 1,
  }) {
    final p = _text(s, size: size, weight: weight, color: color, width: width, lines: lines);
    keep(p);
    return p;
  }

  const w = ShareCardGeometry.width, h = ShareCardGeometry.height, m = ShareCardGeometry.margin;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, const Rect.fromLTWH(0, 0, w, h));

  canvas.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()
      ..shader = ui.Gradient.linear(Offset.zero, const Offset(0, h), const [
        AtlasColors.accentSoft,
        AtlasColors.background,
      ]),
  );

  // The title: one line at full size; a long name gets two smaller lines.
  var title = text(share.title, size: 76, weight: FontWeight.w800, color: AtlasColors.ink, width: w - 2 * m);
  if (title.didExceedMaxLines) {
    title = text(share.title, size: 58, weight: FontWeight.w800, color: AtlasColors.ink, width: w - 2 * m, lines: 2);
  }
  const titleTop = 70.0;
  canvas.drawParagraph(title, const Offset(m, titleTop));
  var headerBottom = titleTop + title.height;
  if (share.subtitle case final subtitle?) {
    final sub = text(subtitle, size: 38, weight: FontWeight.w600, color: AtlasColors.textSecondary, width: w - 2 * m);
    canvas.drawParagraph(sub, Offset(m + 2, headerBottom + 4));
    headerBottom += 4 + sub.height;
  }

  // The footer: the mark, the name and what it does; the address on the right.
  const footerTop = h - 140;
  const markSize = 76.0;
  _image(canvas, mark, const Rect.fromLTWH(m, footerTop, markSize, markSize));
  canvas.drawParagraph(
    text('Lookly', size: 44, weight: FontWeight.w800, color: AtlasColors.ink, width: 400),
    const Offset(m + markSize + 18, footerTop),
  );
  canvas.drawParagraph(
    text(
      AppStrings.current.shareCardTagline,
      size: 28,
      weight: FontWeight.w500,
      color: AtlasColors.textSecondary,
      width: 560,
    ),
    const Offset(m + markSize + 20, footerTop + 58),
  );
  final address = text('lookly.uz', size: 34, weight: FontWeight.w700, color: AtlasColors.accent, width: 300);
  canvas.drawParagraph(address, Offset(w - m - address.longestLine, footerTop + 20));

  final rects = ShareCardGeometry.tiles(share.tiles.length, top: headerBottom + 48, bottom: footerTop - 40);
  for (final (i, rect) in rects.indexed) {
    _tile(
      canvas,
      rect,
      text(share.tiles[i].name, size: 32, weight: FontWeight.w700, color: AtlasColors.ink, width: rect.width - 52),
      photos[i],
    );
  }

  final picture = recorder.endRecording();
  final ui.Image image;
  try {
    image = await picture.toImage(w.toInt(), h.toInt());
  } finally {
    picture.dispose();
  }
  try {
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    if (png == null) throw StateError('the picture could not be encoded');
    return png.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// One item: a white card with a soft shadow, the photo whole on the studio
/// backdrop, and the item's name under it.
void _tile(Canvas canvas, Rect rect, ui.Paragraph label, ui.Image photo) {
  const inset = 12.0, nameBand = 92.0;
  final card = RRect.fromRectAndRadius(rect, const Radius.circular(40));
  canvas.drawRRect(
    card.shift(const Offset(0, 14)),
    Paint()
      ..color = AtlasColors.cutoutShadow
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 22),
  );
  canvas.drawRRect(card, Paint()..color = AtlasColors.surface);

  final photoArea = Rect.fromLTWH(
    rect.left + inset,
    rect.top + inset,
    rect.width - 2 * inset,
    rect.height - inset - nameBand,
  );
  final backdrop = RRect.fromRectAndRadius(photoArea, const Radius.circular(30));
  canvas
    ..save()
    ..clipRRect(backdrop)
    ..drawRect(photoArea, Paint()..color = AtlasColors.cutout);
  _image(canvas, photo, photoArea.deflate(16));
  canvas.restore();

  canvas.drawParagraph(label, Offset(rect.left + 26, photoArea.bottom + (nameBand - label.height) / 2));
}

/// [image] whole and centred in [rect] (contain).
void _image(Canvas canvas, ui.Image image, Rect rect) {
  final source = Size(image.width.toDouble(), image.height.toDouble());
  final fitted = applyBoxFit(BoxFit.contain, source, rect.size);
  canvas.drawImageRect(
    image,
    Alignment.center.inscribe(fitted.source, Offset.zero & source),
    Alignment.center.inscribe(fitted.destination, rect),
    Paint()..filterQuality = FilterQuality.high,
  );
}

ui.Paragraph _text(
  String text, {
  required double size,
  required FontWeight weight,
  required Color color,
  required double width,
  int lines = 1,
}) {
  final builder =
      ui.ParagraphBuilder(ui.ParagraphStyle(fontFamily: AtlasType.family, maxLines: lines, ellipsis: '…', height: 1.15))
        ..pushStyle(ui.TextStyle(color: color, fontSize: size, fontWeight: weight, fontFamily: AtlasType.family))
        ..addText(text);
  return builder.build()..layout(ui.ParagraphConstraints(width: width));
}

/// The picture's size and spacing (1080 × 1350, the 4:5 shape Instagram and
/// Telegram show whole).
abstract final class ShareCardGeometry {
  static const width = 1080.0;
  static const height = 1350.0;
  static const margin = 72.0;
  static const gap = 32.0;

  /// The tallest a tile grows when there is room (one or two rows).
  static const maxTileHeight = 430.0;

  /// Where the tiles go for [count] items inside the band from [top] to
  /// [bottom]: two to a row, the last one centred when [count] is odd, the
  /// rows centred in the band.
  static List<Rect> tiles(int count, {required double top, required double bottom}) {
    if (count <= 0) return const [];
    final rows = (count + 1) ~/ 2;
    final tileWidth = (width - 2 * margin - gap) / 2;
    final tileHeight = math.min(maxTileHeight, (bottom - top - gap * (rows - 1)) / rows);
    final used = rows * tileHeight + gap * (rows - 1);
    final start = top + (bottom - top - used) / 2;
    return [
      for (var i = 0; i < count; i++)
        Rect.fromLTWH(
          // An odd last item sits in the middle.
          i == count - 1 && count.isOdd ? (width - tileWidth) / 2 : margin + (i % 2) * (tileWidth + gap),
          start + (i ~/ 2) * (tileHeight + gap),
          tileWidth,
          tileHeight,
        ),
    ];
  }
}
