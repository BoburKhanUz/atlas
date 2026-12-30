import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import 'lucide_icon.dart';
import 'signed_image.dart' show CutoutStage;

/// Where a garment lies in an [OutfitComposition].
enum OutfitPlace {
  outerwear,
  top,
  dress,
  bottom,
  shoes,
  accessory;

  /// By the wardrobe category, a layering role or a stored role (`top`,
  /// `outerwear`, `footwear`, `pants`, `bag`, …); an unknown one: accessory.
  static OutfitPlace of(String? kind) => switch (kind) {
    'outerwear' => outerwear,
    'top' || 'shirt' => top,
    'dress' => dress,
    'bottom' || 'pants' => bottom,
    'shoes' || 'footwear' => shoes,
    _ => accessory,
  };
}

/// One garment of an [OutfitComposition]: its place and its cut-out picture
/// (drawn whole, `BoxFit.contain`).
@immutable
class OutfitPiece {
  const OutfitPiece({required this.place, required this.picture});
  final OutfitPlace place;
  final Widget picture;
}

/// An outfit laid out as one picture (owner's canvas, 2026-12-30): the coat
/// top left, the shirt top right, the trousers under it and the shoes bottom
/// left, on the garments' own light ground. Up to five garments; the outfit's
/// page lists every one. Read as one picture ([semanticLabel]).
class OutfitComposition extends StatelessWidget {
  const OutfitComposition({
    super.key,
    required this.pieces,
    required this.semanticLabel,
    this.height = 276,
    this.scale = 1,
    this.radius = 20,
  });

  final List<OutfitPiece> pieces;
  final String semanticLabel;
  final double height;

  /// The size of the garments against the drawing of Home.
  final double scale;
  final double radius;

  /// A garment's picture has a margin of 8 % of its longer side around it
  /// (StudioCutout).
  static const _room = 1.16;

  /// The width the drawing was made at.
  static const _drawnWidth = 294.0;

  @override
  Widget build(BuildContext context) => Semantics(
    container: true,
    image: true,
    label: semanticLabel,
    excludeSemantics: true,
    child: Container(
      height: height,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: context.palette.cutout, borderRadius: BorderRadius.circular(radius)),
      child: pieces.isEmpty
          ? Center(child: LucideIcon(LucideGlyph.shirt, size: 56, color: context.palette.swatchRing))
          : CutoutStage(
              child: LayoutBuilder(builder: (context, box) => Stack(children: _placed(box.maxWidth))),
            ),
    ),
  );

  List<Widget> _placed(double width) {
    // A narrower card shows the same picture a little smaller.
    final k = scale * math.min(1.0, width / _drawnWidth);
    Widget at(
      Widget picture, {
      double? left,
      double? right,
      double? top,
      double? bottom,
      required double w,
      required double h,
    }) => Positioned(
      left: left,
      right: right,
      top: top,
      bottom: bottom,
      width: w * k,
      height: h * k,
      // The garment, not the room around it in its picture, fills the box.
      child: Transform.scale(scale: _room, child: picture),
    );

    final left = [...pieces];
    Widget? take(OutfitPlace place) {
      final i = left.indexWhere((p) => p.place == place);
      return i < 0 ? null : left.removeAt(i).picture;
    }

    final coat = take(OutfitPlace.outerwear);
    final dress = take(OutfitPlace.dress);
    // A second shirt lies where the coat would.
    final shirt = take(OutfitPlace.top);
    final under = coat ?? (dress != null || shirt == null ? null : take(OutfitPlace.top));
    final trousers = take(OutfitPlace.bottom);
    final shoes = take(OutfitPlace.shoes);
    final extra = take(OutfitPlace.accessory);
    // Beside an accessory the lower garments move apart to make room.
    final apart = extra != null;

    return [
      if (under != null) at(under, left: 18, top: 18, w: 158, h: 150),
      if (dress != null)
        under == null ? at(dress, left: 24, top: 18, w: 158, h: 170) : at(dress, right: 20, top: 24, w: 128, h: 216)
      else if (shirt != null)
        under == null && trousers != null
            ? at(shirt, left: 18, top: 18, w: 158, h: 150)
            : at(shirt, right: 20, top: 18, w: 128, h: 128),
      if (trousers != null)
        under == null
            ? at(trousers, right: 20, top: 24, w: 112, h: 216)
            : at(trousers, right: apart ? 14 : 44, bottom: 12, w: 96, h: 150),
      if (shoes != null) at(shoes, left: apart ? 14 : 32, bottom: 26, w: 120, h: 66),
      if (extra != null) at(extra, left: 14 + 126 * k, bottom: 24, w: 48, h: 62),
    ];
  }
}
