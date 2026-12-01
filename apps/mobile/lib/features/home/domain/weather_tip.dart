/// One short clothing tip for the weather on Home's weather tile (no AI;
/// the outfits themselves use the full weather). Rain first, then the
/// temperature in °C.
String weatherTip(num temperature, num rainChance) {
  if (rainChance >= 50) return 'Soyabon oling';
  if (temperature < 0) return 'Issiq kiyining';
  if (temperature < 10) return 'Palto mos keladi';
  if (temperature < 18) return 'Kurtka mos keladi';
  if (temperature < 25) return 'Yengil qatlamlar';
  return 'Yengil kiyim';
}

/// "+8°" as on the mockup's weather tile: a plus above zero.
String signedTemperature(num temperature) {
  final t = temperature.round();
  return t > 0 ? '+$t°' : '$t°';
}
