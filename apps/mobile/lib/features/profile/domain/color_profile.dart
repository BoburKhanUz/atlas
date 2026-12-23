import 'package:flutter/foundation.dart';

/// A colour profile result (from GET or from an analysis).
@immutable
class ColorProfile {
  const ColorProfile({
    required this.id,
    required this.analyzedAt,
    required this.recommendedColors,
    required this.neutralColors,
    required this.cautionColors,
    this.season,
    this.undertone,
    this.contrastLevel,
    this.skinTone,
    this.hairColor,
    this.eyeColor,
    this.confidence,
    this.undertoneConfidence,
    this.secondarySeason,
    this.secondaryConfidence,
    this.reported = false,
  });

  /// The profile's id: it stays when the user analyses again.
  final String id;

  /// When this result was analysed; with [id] it names the result a report
  /// is about.
  final DateTime analyzedAt;

  /// null when the photo did not support any season.
  final String? season;

  /// warm, neutral_warm, neutral, neutral_cool, cool or unknown.
  final String? undertone;
  final String? contrastLevel;
  final List<String> recommendedColors;
  final List<String> neutralColors;
  final List<String> cautionColors;
  final String? skinTone;
  final String? hairColor;
  final String? eyeColor;

  /// Overall confidence (0–0.8); null for profiles from before Phase 4.3.
  final num? confidence;
  final num? undertoneConfidence;

  /// The next closest season (null when unknown).
  final String? secondarySeason;
  final num? secondaryConfidence;

  /// The user reported this analysis ("Shikoyat yuborildi"); a new analysis
  /// starts unreported.
  final bool reported;

  /// This result marked as reported by the user.
  ColorProfile withReported() => ColorProfile(
    id: id,
    analyzedAt: analyzedAt,
    recommendedColors: recommendedColors,
    neutralColors: neutralColors,
    cautionColors: cautionColors,
    season: season,
    undertone: undertone,
    contrastLevel: contrastLevel,
    skinTone: skinTone,
    hairColor: hairColor,
    eyeColor: eyeColor,
    confidence: confidence,
    undertoneConfidence: undertoneConfidence,
    secondarySeason: secondarySeason,
    secondaryConfidence: secondaryConfidence,
    reported: true,
  );

  /// Never prints colour results.
  @override
  String toString() => 'ColorProfile';
}

/// `GET /api/v1/color-profile`: the server's current state.
sealed class ColorProfileState {
  const ColorProfileState();
}

/// No profile yet. The server's `message` is not kept: the app says it in
/// its own words (the colour profile page, M5.15).
final class NotAnalysed extends ColorProfileState {
  const NotAnalysed();
}

final class Analysed extends ColorProfileState {
  const Analysed(this.profile, this.disclaimer);
  final ColorProfile profile;
  final String disclaimer;
}
