import 'package:built_value/json_object.dart';

import '../design/weather_visuals.dart';
import '../widgets/lucide_icon.dart';

/// Occasions of the contract (`OutfitGenerateRequest.occasion`).
const outfitOccasions = ['work', 'wedding', 'date', 'travel', 'casual', 'other'];

/// Uzbek labels for outfit values of the contract (unknown values are shown
/// as they are).
abstract final class OutfitLabels {
  static const _occasions = {
    'work': 'Ish',
    'wedding': 'To‘y',
    'date': 'Uchrashuv',
    'travel': 'Sayohat',
    'casual': 'Kundalik',
    'other': 'Boshqa',
  };

  /// Saved roles (`top`, `bottom`, `shoes`, `accessory`) and the layering
  /// roles of a generated outfit (`dress`, `outerwear`, `footwear`). A coat
  /// is "Ustki kiyim", the wardrobe category's name (and the server's and
  /// the stylist's), so one garment has one name.
  static const _roles = {
    'top': 'Ustki qism',
    'bottom': 'Pastki qism',
    'shoes': 'Poyabzal',
    'accessory': 'Aksessuar',
    'dress': 'Ko‘ylak',
    'outerwear': 'Ustki kiyim',
    'footwear': 'Poyabzal',
  };

  /// The backend's canonical weather conditions.
  static const _conditions = {
    'clear': 'Ochiq osmon',
    'partly_cloudy': 'Qisman bulutli',
    'cloudy': 'Bulutli',
    'rain': 'Yomg‘ir',
    'thunderstorm': 'Momaqaldiroq',
    'snow': 'Qor',
    'fog': 'Tuman',
  };

  static String occasion(String v) => _occasions[v] ?? v;
  static String role(String? v) => v == null ? '' : _roles[v] ?? v;
  static String condition(String v) => _conditions[v] ?? v;

  /// A condition in a small tag ("+12° · Ochiq"): "Ochiq osmon" without
  /// "osmon"; the others as [condition].
  static String shortCondition(String v) => v == 'clear' ? 'Ochiq' : condition(v);

  /// The icon of an occasion (the outfit page's briefcase for "Ish").
  static LucideGlyph occasionGlyph(String occasion) => switch (occasion) {
    'work' => LucideGlyph.briefcase,
    'wedding' => LucideGlyph.gem,
    'date' => LucideGlyph.heart,
    'travel' => LucideGlyph.plane,
    'casual' => LucideGlyph.shirt,
    _ => LucideGlyph.calendar,
  };

  /// The icon of the backend's canonical weather condition (a thermometer
  /// when it is unknown).
  static LucideGlyph weatherGlyph(String? condition) => switch (condition) {
    'clear' => LucideGlyph.sun,
    'partly_cloudy' => LucideGlyph.cloudSun,
    'cloudy' => LucideGlyph.cloud,
    'rain' => LucideGlyph.cloudRain,
    'thunderstorm' => LucideGlyph.cloudLightning,
    'snow' => LucideGlyph.snowflake,
    'fog' => LucideGlyph.cloudFog,
    _ => LucideGlyph.thermometer,
  };

  /// The condition of a stored `weatherSnapshot`, when it has one.
  static String? snapshotCondition(JsonObject snapshot) {
    final c = snapshot.isMap ? snapshot.asMap['condition'] : null;
    return c is String ? c : null;
  }

  /// "+18° · Bulutli" from a stored `weatherSnapshot` (only known keys; `{}`
  /// when the outfit was made without weather → null).
  static String? snapshot(JsonObject snapshot) {
    final map = snapshot.isMap ? snapshot.asMap : const <Object?, Object?>{};
    final t = map['temperature'];
    final c = map['condition'];
    final parts = [if (t is num) signedTemperature(t), if (c is String) condition(c)];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// [snapshot] as a screen reader says it: "8 daraja, Bulutli".
  static String? spokenSnapshot(JsonObject snapshot) {
    final map = snapshot.isMap ? snapshot.asMap : const <Object?, Object?>{};
    final t = map['temperature'];
    final c = map['condition'];
    final parts = [if (t is num) spokenTemperature(t), if (c is String) condition(c)];
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// The icon, "+8° · Bulutli" and its spoken form ("8 daraja, Bulutli") of a
  /// list row's weather tag (the signed temperature and the short condition;
  /// null without weather).
  static (LucideGlyph, String, String)? snapshotTag(JsonObject snapshot) {
    final map = snapshot.isMap ? snapshot.asMap : const <Object?, Object?>{};
    final t = map['temperature'];
    final c = map['condition'];
    final short = c is String ? shortCondition(c) : null;
    final shown = [if (t is num) signedTemperature(t), ?short];
    if (shown.isEmpty) return null;
    final spoken = [if (t is num) spokenTemperature(t), ?short];
    return (weatherGlyph(c is String ? c : null), shown.join(' · '), spoken.join(', '));
  }
}
