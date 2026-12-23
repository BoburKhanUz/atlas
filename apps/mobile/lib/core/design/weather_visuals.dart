/// How weather looks in the M5 screens: the owner's 3D icons and the
/// temperature with a plus above zero, as in the mockups.
library;

import '../l10n/l10n.dart';

const _iconConditions = {'clear', 'partly_cloudy', 'cloudy', 'rain', 'thunderstorm', 'snow', 'fog'};

/// The owner's 3D icon for a canonical condition (an unknown one: cloudy).
String weatherIconAsset(String condition) =>
    'assets/weather/${_iconConditions.contains(condition) ? condition : 'cloudy'}.webp';

/// The condition the 3D icon shows (an unknown one: cloudy).
String weatherIconCondition(String condition) => _iconConditions.contains(condition) ? condition : 'cloudy';

/// "+8°" as on the mockups: a plus above zero, rounded first.
String signedTemperature(num temperature) {
  final t = temperature.round();
  return t > 0 ? '+$t°' : '$t°';
}

/// The temperature as a screen reader says it: "8 daraja", "minus 4 daraja"
/// (a plus or a hyphen would be read out as a sign or a dash).
String spokenTemperature(num temperature) {
  final t = temperature.round();
  return t < 0 ? AppStrings.current.tempSpokenMinus(-t) : AppStrings.current.tempSpoken(t);
}
