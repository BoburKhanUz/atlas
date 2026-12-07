/// The current weather at a rounded location, as the server reported it
/// (`GET /api/v1/weather/current`). Temperatures in °C, the chance of rain
/// and the humidity in percent.
class Weather {
  const Weather({
    required this.temperature,
    required this.feelsLike,
    required this.condition,
    required this.conditionLabel,
    required this.precipitationProbability,
    required this.humidity,
    required this.windSpeed,
    required this.uvIndex,
    required this.source,
    required this.fetchedAt,
    required this.cached,
  });

  final num temperature;
  final num feelsLike;

  /// The server's canonical condition (`clear`, `rain`, …); a value a newer
  /// server adds is kept as it is.
  final String condition;

  /// The server's Uzbek name of [condition].
  final String conditionLabel;
  final num precipitationProbability;
  final num humidity;
  final num windSpeed;
  final num uvIndex;

  /// The weather provider the server read it from.
  final String source;

  /// When the server read it from its provider (UTC); freshness counts from
  /// here.
  final DateTime fetchedAt;

  /// The server answered from its own cache.
  final bool cached;

  @override
  bool operator ==(Object other) =>
      other is Weather &&
      other.temperature == temperature &&
      other.feelsLike == feelsLike &&
      other.condition == condition &&
      other.conditionLabel == conditionLabel &&
      other.precipitationProbability == precipitationProbability &&
      other.humidity == humidity &&
      other.windSpeed == windSpeed &&
      other.uvIndex == uvIndex &&
      other.source == source &&
      other.fetchedAt == fetchedAt &&
      other.cached == cached;

  @override
  int get hashCode => Object.hash(
    temperature,
    feelsLike,
    condition,
    conditionLabel,
    precipitationProbability,
    humidity,
    windSpeed,
    uvIndex,
    source,
    fetchedAt,
    cached,
  );

  @override
  String toString() => 'Weather($condition, $temperature°, fetched $fetchedAt)';
}
