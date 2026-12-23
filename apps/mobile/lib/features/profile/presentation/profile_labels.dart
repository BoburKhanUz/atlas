import '../../../core/l10n/l10n.dart';
import '../../../core/profile/options.dart';

/// Labels, in the app's language, for colour-analysis values (unknown values
/// shown as is).
abstract final class ProfileLabels {
  static AppLocalizations get _l => AppStrings.current;

  static String season(String? v) => switch (v) {
    'spring' => _l.seasonSpring,
    'summer' => _l.seasonSummer,
    'autumn' => _l.seasonAutumn,
    'winter' => _l.seasonWinter,
    null => _l.seasonUnknown,
    final other => other,
  };

  static String undertone(String? v) => switch (v) {
    'warm' => _l.undertoneWarm,
    'neutral_warm' => _l.undertoneNeutralWarm,
    'neutral' => _l.undertoneNeutral,
    'neutral_cool' => _l.undertoneNeutralCool,
    'cool' => _l.undertoneCool,
    'unknown' => _l.undertoneUnknown,
    null => '—',
    final other => other,
  };

  static String contrast(String? v) => switch (v) {
    'low' => _l.contrastLow,
    'medium' => _l.contrastMedium,
    'high' => _l.contrastHigh,
    null => '—',
    final other => other,
  };

  static String skinTone(String? v) => switch (v) {
    'light' => _l.skinToneLight,
    'medium' => _l.skinToneMedium,
    'tan' => _l.skinToneTan,
    'deep' => _l.skinToneDeep,
    null => '—',
    final other => other,
  };

  /// Hair/eye colours and palettes are catalogue colour ids.
  static String color(String? v) =>
      v == null ? '—' : ColorOption.values.where((o) => o.wire == v).firstOrNull?.label ?? v;
  static ColorOption? option(String v) => ColorOption.values.where((o) => o.wire == v).firstOrNull;
}
