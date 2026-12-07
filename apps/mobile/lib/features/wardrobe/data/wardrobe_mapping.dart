import 'package:atlas_api/atlas_api.dart' as api;

import '../domain/upload_result.dart';
import '../domain/wardrobe_item.dart';

/// The wardrobe's domain item for a generated API item. Values are copied
/// as they are: unknown catalog ids from a newer server stay, the images
/// keep the server's order, and nothing is defaulted.
WardrobeItem wardrobeItemOf(api.WardrobeItem i) => WardrobeItem(
  id: i.id,
  category: i.category,
  subcategory: i.subcategory,
  colors: i.colors.toList(),
  pattern: i.pattern,
  material: i.material,
  style: i.style,
  season: i.season.toList(),
  sleeveLength: i.sleeveLength,
  fit: i.fit,
  formality: i.formality,
  gender: i.gender,
  confidences: i.confidences.toMap(),
  correctionLog: [for (final c in i.correctionLog) Correction(field: c.field, from: c.from, to: c.to, at: c.at)],
  wasCorrected: i.wasCorrected,
  images: [for (final image in i.images) _imageOf(image)],
  primaryImage: switch (i.primaryImage) {
    final image? => _imageOf(image),
    null => null,
  },
  createdAt: i.createdAt,
  updatedAt: i.updatedAt,
);

ItemImage _imageOf(api.ImageObject o) => ItemImage(
  id: o.id,
  url: o.url,
  thumbnailUrl: o.thumbnailUrl,
  urlExpiresAt: o.urlExpiresAt,
  isPrimary: o.isPrimary,
  width: o.width,
  height: o.height,
);

/// The analysis the upload answered with (the contract's `detection`),
/// copied as it is.
ItemAnalysis itemAnalysisOf(api.Detection d) => ItemAnalysis(
  category: d.category,
  subcategory: d.subcategory,
  colors: d.colors.toList(),
  pattern: d.pattern,
  material: d.material,
  style: d.style,
  season: d.season.toList(),
  sleeveLength: d.sleeveLength,
  fit: d.fit,
  formality: d.formality,
  gender: d.gender,
  confidence: d.confidence.toMap(),
  mock: d.mock,
);
