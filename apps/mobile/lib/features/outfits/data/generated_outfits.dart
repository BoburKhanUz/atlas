import 'package:atlas_api/atlas_api.dart'
    show
        OutfitGenerateResponse,
        OutfitGenerateResponseOutfitsInner,
        OutfitGenerateResponseOutfitsInnerItemsInner,
        OutfitGenerateResponseWeatherUsedAnyOf,
        standardSerializers;
import 'package:built_value/serializer.dart' show DeserializationError;
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/nullable_text.dart';
import '../domain/outfit_candidate.dart';

/// The answer of POST /api/v1/outfits/generate as the app's [GeneratedOutfits].
GeneratedOutfits generatedOutfitsOf(OutfitGenerateResponse r, {required bool weatherUsedIsNull}) => GeneratedOutfits(
  outfits: List.unmodifiable(r.outfits.map(_candidateOf)),
  weatherUsed: switch (weatherUsedIsNull
      ? null
      : r.weatherUsed.anyOf.values.values.whereType<OutfitGenerateResponseWeatherUsedAnyOf>().firstOrNull) {
    final w? => (
      temperature: w.temperature,
      feelsLike: w.feelsLike,
      condition: w.condition,
      precipitationProbability: w.precipitationProbability,
      humidity: w.humidity,
      windSpeed: w.windSpeed,
      uvIndex: w.uvIndex,
    ),
    null => null,
  },
  occasion: r.occasion.text,
  wardrobeItemCount: r.wardrobeItemCount,
  pickId: r.pickId.text,
  message: r.message,
);

OutfitCandidate _candidateOf(OutfitGenerateResponseOutfitsInner o) => OutfitCandidate(
  tempId: o.tempId,
  score: o.score,
  reasons: List.unmodifiable(o.reasons),
  reasonLabels: List.unmodifiable(o.reasonLabels),
  explanation: o.explanation.text,
  items: List.unmodifiable(o.items.map(_itemOf)),
);

CandidateItem _itemOf(OutfitGenerateResponseOutfitsInnerItemsInner i) => CandidateItem(
  id: i.id,
  role: i.role,
  // A value this client does not know is `unknownDefaultOpenApi` here.
  layeringRole: i.layeringRole.name,
  category: i.category,
  subcategory: i.subcategory.text,
  imageUrl: i.imageUrl.text,
);

// ─── TEMPORARY contract/generator workaround (Phase 3.7, decision D1) ──────
//
// `OutfitGenerateResponse.weatherUsed` is `anyOf: [{inline object}, null]`.
// The pinned openapi-generator (dart-dio) wraps it in a NON-nullable `AnyOf`
// class, so a legitimate `"weatherUsed": null` (empty wardrobe, no location,
// weather unavailable) fails to deserialize. Until the contract uses a named
// schema (or the generator handles it), the ONE affected response is
// re-validated here:
//
//   * only a 2xx body of this operation, only after the generated
//     deserializer rejected it, and only when `weatherUsed` is present and
//     exactly null;
//   * the body is then deserialized by the GENERATED serializer with a
//     placeholder in `weatherUsed`, so every other field is still checked
//     exactly as before — any other mismatch still fails;
//   * the placeholder is never exposed: the result carries `weatherUsed: null`.
//
// Remove when the contract/generator is fixed (see docs/architecture/
// mobile-app.md, "Contract follow-ups").

const _placeholderWeather = <String, Object>{
  'temperature': 0,
  'feelsLike': 0,
  'condition': 'placeholder',
  'precipitationProbability': 0,
  'humidity': 0,
  'windSpeed': 0,
  'uvIndex': 0,
};

/// Decodes a generate body whose `weatherUsed` is null. Returns null when the
/// workaround does not apply; throws when the rest of the body does not match
/// the contract.
@visibleForTesting
GeneratedOutfits? decodeWithNullWeatherUsed(Object? body) {
  if (body is! Map || !body.containsKey('weatherUsed') || body['weatherUsed'] != null) return null;
  final patched = <String, Object?>{for (final e in body.entries) e.key as String: e.value}
    ..['weatherUsed'] = _placeholderWeather;
  final response = standardSerializers.deserializeWith(OutfitGenerateResponse.serializer, patched)!;
  return generatedOutfitsOf(response, weatherUsedIsNull: true);
}

/// For a failed generated `generateOutfits` call: the decoded answer when the
/// only problem was a null `weatherUsed`, else null (the caller rethrows the
/// original error, so unrelated problems are never hidden).
GeneratedOutfits? recoverNullWeatherUsed(DioException e) {
  final response = e.response;
  final status = response?.statusCode ?? 0;
  if (e.error is! DeserializationError || response == null || status < 200 || status >= 300) return null;
  try {
    return decodeWithNullWeatherUsed(response.data);
  } on Object {
    return null;
  }
}
