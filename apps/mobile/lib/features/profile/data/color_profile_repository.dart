import 'package:atlas_api/atlas_api.dart'
    show
        ColorAnalysisResponseColorProfileSecondaryConfidence,
        ColorProfileResponseOneOf,
        ColorProfileResponseOneOf1,
        ColorProfileResponseOneOf1ColorProfile;
import 'package:dio/dio.dart';

import '../../../core/media/image_preparer.dart' show PreparedImage;
import '../../../core/network/api_client.dart';
import '../../../core/network/nullable_text.dart';
import '../domain/color_profile.dart';

extension on ColorAnalysisResponseColorProfileSecondaryConfidence? {
  num? get number => this?.anyOf.values.values.whereType<num>().firstOrNull;
}

/// Colour profile operations. [analyze] is ONE multipart POST (no
/// Idempotency-Key exists for it) and is never retried automatically; it
/// replaces the current profile. [delete] removes it (idempotent).
class ColorProfileRepository {
  ColorProfileRepository(this._client);
  final AtlasApiClient _client;

  Future<ColorProfileState> current() async {
    final r = await _client.call((api) => api.getProfileApi().getColorProfile());
    return switch (r.oneOf.value) {
      final ColorProfileResponseOneOf1 a => Analysed(_ofCurrent(a.colorProfile), a.disclaimer),
      ColorProfileResponseOneOf() => const NotAnalysed(),
      _ => throw StateError('unexpected colour profile variant'),
    };
  }

  static ColorProfile _ofCurrent(ColorProfileResponseOneOf1ColorProfile c) => ColorProfile(
    id: c.id,
    analyzedAt: c.analyzedAt,
    season: c.season,
    undertone: c.undertone,
    contrastLevel: c.contrastLevel,
    recommendedColors: c.recommendedColors.toList(),
    neutralColors: c.neutralColors.toList(),
    cautionColors: c.cautionColors.toList(),
    skinTone: c.skinTone,
    hairColor: c.hairColor,
    eyeColor: c.eyeColor,
    confidence: c.confidence,
    undertoneConfidence: c.undertoneConfidence,
    secondarySeason: c.secondarySeason,
    secondaryConfidence: c.secondaryConfidence,
    reported: c.reported,
  );

  /// The prepared (JPEG, metadata-free) selfie bytes go up once; the server
  /// does not store them.
  Future<Analysed> analyze(PreparedImage image) async {
    final r = await _client.call(
      (api) => api.getProfileApi().analyzeColorProfile(
        file: MultipartFile.fromBytes(
          image.bytes,
          filename: image.filename,
          contentType: DioMediaType('image', 'jpeg'),
        ),
      ),
    );
    final c = r.colorProfile;
    return Analysed(
      ColorProfile(
        id: c.id,
        analyzedAt: c.analyzedAt,
        season: c.season.text,
        undertone: c.undertone.text,
        contrastLevel: c.contrastLevel.text,
        recommendedColors: c.recommendedColors.toList(),
        neutralColors: c.neutralColors.toList(),
        cautionColors: c.cautionColors.toList(),
        skinTone: c.skinTone.text,
        hairColor: c.hairColor.text,
        eyeColor: c.eyeColor.text,
        confidence: c.confidence,
        undertoneConfidence: c.undertoneConfidence.number,
        secondarySeason: c.secondarySeason.text,
        secondaryConfidence: c.secondaryConfidence.number,
        reported: c.reported,
      ),
      r.disclaimer,
    );
  }

  /// Deletes the colour profile and the selfie-derived values (skin tone,
  /// undertone, hair and eye colour) on the server. Safe to repeat.
  Future<void> delete() => _client.call((api) => api.getProfileApi().deleteColorProfile());
}
