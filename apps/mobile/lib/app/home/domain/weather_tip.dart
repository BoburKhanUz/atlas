import '../../../core/l10n/l10n.dart';

/// One short clothing tip for the weather on Home's weather tile (no AI;
/// the outfits themselves use the full weather). Rain first, then the
/// temperature in °C.
String weatherTip(num temperature, num rainChance) {
  if (rainChance >= 50) return AppStrings.current.tipUmbrella;
  if (temperature < 0) return AppStrings.current.tipWarm;
  if (temperature < 10) return AppStrings.current.tipCoat;
  if (temperature < 18) return AppStrings.current.tipJacket;
  if (temperature < 25) return AppStrings.current.tipLayers;
  return AppStrings.current.tipLight;
}
