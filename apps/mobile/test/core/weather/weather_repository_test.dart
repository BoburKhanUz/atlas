import 'package:atlas_mobile/core/weather/data/location.dart';
import 'package:atlas_mobile/core/weather/data/weather_repository.dart';
import 'package:atlas_mobile/core/weather/domain/weather.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// GET /api/v1/weather/current mapped to [Weather] (expected values written
/// out by hand from the bodies below).
void main() {
  Future<Weather> current(Map<String, Object?> weather) async {
    final h = SessionHarness(stored: pair(1));
    await h.session.restore();
    h.backend.script(P.weather, [
      JsonReply(200, {'weather': weather}),
    ]);
    final w = await WeatherRepository(h.client).current(RoundedLocation.round(41.31, 69.28)!);
    expect(h.backend.to(P.weather).single.uri.queryParameters, {'lat': '41.31', 'lon': '69.28'});
    return w;
  }

  test('every field', () async {
    final w = await current({
      'temperature': 18.5,
      'feelsLike': 17,
      'condition': 'partly_cloudy',
      'conditionLabel': 'Qisman bulutli',
      'precipitationProbability': 20,
      'precipitationAmount': 0.4,
      'humidity': 55,
      'windSpeed': 12.3,
      'uvIndex': 3,
      'source': 'open-meteo',
      'fetchedAt': '2026-10-05T10:00:00.000Z',
      'cached': true,
    });
    expect(
      w,
      Weather(
        temperature: 18.5,
        feelsLike: 17,
        condition: 'partly_cloudy',
        conditionLabel: 'Qisman bulutli',
        precipitationProbability: 20,
        humidity: 55,
        windSpeed: 12.3,
        uvIndex: 3,
        source: 'open-meteo',
        fetchedAt: DateTime.utc(2026, 10, 5, 10),
        cached: true,
      ),
    );
  });

  test('zero and below-zero values; a condition from a newer server is kept as it is', () async {
    final w = await current({
      'temperature': -7,
      'feelsLike': -12.5,
      'condition': 'freezing_drizzle',
      'conditionLabel': 'Muzlovchi shivalama',
      'precipitationProbability': 0,
      'precipitationAmount': 0,
      'humidity': 0,
      'windSpeed': 0,
      'uvIndex': 0,
      'source': 'mock',
      'fetchedAt': '2026-12-31T23:59:59.000Z',
      'cached': false,
    });
    expect(
      w,
      Weather(
        temperature: -7,
        feelsLike: -12.5,
        condition: 'freezing_drizzle',
        conditionLabel: 'Muzlovchi shivalama',
        precipitationProbability: 0,
        humidity: 0,
        windSpeed: 0,
        uvIndex: 0,
        source: 'mock',
        fetchedAt: DateTime.utc(2026, 12, 31, 23, 59, 59),
        cached: false,
      ),
    );
    expect(w.fetchedAt.isUtc, isTrue);
  });
}
