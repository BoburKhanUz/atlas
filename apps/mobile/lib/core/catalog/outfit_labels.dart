import '../design/weather_visuals.dart';
import '../l10n/l10n.dart';
import '../widgets/lucide_icon.dart';

/// Occasions of the contract (`OutfitGenerateRequest.occasion`).
const outfitOccasions = ['work', 'wedding', 'date', 'travel', 'casual', 'other'];

/// Labels, in the app's language, for outfit values of the contract
/// (unknown values are shown as they are).
abstract final class OutfitLabels {
  static AppLocalizations get _l => AppStrings.current;

  static String occasion(String v) => switch (v) {
    'work' => _l.occasionWork,
    'wedding' => _l.occasionWedding,
    'date' => _l.occasionDate,
    'travel' => _l.occasionTravel,
    'casual' => _l.occasionCasual,
    'other' => _l.occasionOther,
    _ => v,
  };

  /// Saved roles (`top`, `bottom`, `shoes`, `accessory`) and the layering
  /// roles of a generated outfit (`dress`, `outerwear`, `footwear`). A coat
  /// is "Ustki kiyim", the wardrobe category's name (and the server's and
  /// the stylist's), so one garment has one name.
  static String role(String? v) => switch (v) {
    null => '',
    'top' => _l.roleTop,
    'bottom' => _l.roleBottom,
    'shoes' => _l.roleShoes,
    'accessory' => _l.roleAccessory,
    'dress' => _l.roleDress,
    'outerwear' => _l.roleOuterwear,
    'footwear' => _l.roleFootwear,
    final other => other,
  };

  /// The backend's canonical weather conditions.
  static String condition(String v) => switch (v) {
    'clear' => _l.conditionClear,
    'partly_cloudy' => _l.conditionPartlyCloudy,
    'cloudy' => _l.conditionCloudy,
    'rain' => _l.conditionRain,
    'thunderstorm' => _l.conditionThunderstorm,
    'snow' => _l.conditionSnow,
    'fog' => _l.conditionFog,
    _ => v,
  };

  /// A condition in a small tag ("+12° · Ochiq"): "Ochiq osmon" without
  /// "osmon"; the others as [condition].
  static String shortCondition(String v) => v == 'clear' ? _l.conditionShortClear : condition(v);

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

  /// "+18° · Bulutli" from the weather a stored outfit was made for (null
  /// when it was made without weather).
  static String? snapshot({num? temperature, String? condition}) {
    final t = temperature;
    final c = condition;
    final parts = [if (t != null) signedTemperature(t), if (c != null) OutfitLabels.condition(c)];
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// [snapshot] as a screen reader says it: "8 daraja, Bulutli".
  static String? spokenSnapshot({num? temperature, String? condition}) {
    final t = temperature;
    final c = condition;
    final parts = [if (t != null) spokenTemperature(t), if (c != null) OutfitLabels.condition(c)];
    return parts.isEmpty ? null : parts.join(', ');
  }

  /// The icon, "+8° · Bulutli" and its spoken form ("8 daraja, Bulutli") of a
  /// list row's weather tag (the signed temperature and the short condition;
  /// null without weather).
  static (LucideGlyph, String, String)? snapshotTag({num? temperature, String? condition}) {
    final t = temperature;
    final c = condition;
    final short = c == null ? null : shortCondition(c);
    final shown = [if (t != null) signedTemperature(t), ?short];
    if (shown.isEmpty) return null;
    final spoken = [if (t != null) spokenTemperature(t), ?short];
    return (weatherGlyph(c), shown.join(' · '), spoken.join(', '));
  }
}
