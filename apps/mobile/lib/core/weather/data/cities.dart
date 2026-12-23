import '../../l10n/l10n.dart';
import 'location.dart';

/// A city the user can choose instead of device location. Coordinates are
/// public city centres (already rounded), never the user's position.
class City {
  const City(this.id, this._lat, this._lon);
  final String id;

  /// The city's name in the app's language.
  String get name {
    final l = AppStrings.current;
    return switch (id) {
      'tashkent' => l.cityTashkent,
      'samarkand' => l.citySamarkand,
      'bukhara' => l.cityBukhara,
      'andijan' => l.cityAndijan,
      'namangan' => l.cityNamangan,
      'fergana' => l.cityFergana,
      'nukus' => l.cityNukus,
      'karshi' => l.cityKarshi,
      'termez' => l.cityTermez,
      'jizzakh' => l.cityJizzakh,
      'gulistan' => l.cityGulistan,
      'navoi' => l.cityNavoi,
      'urgench' => l.cityUrgench,
      _ => id,
    };
  }

  final double _lat;
  final double _lon;

  RoundedLocation get location => RoundedLocation.round(_lat, _lon)!;

  @override
  String toString() => 'City($id)';
}

/// Regional centres of Uzbekistan (no geocoding service is used).
abstract final class Cities {
  static const all = [
    City('tashkent', 41.31, 69.28),
    City('samarkand', 39.65, 66.96),
    City('bukhara', 39.77, 64.42),
    City('andijan', 40.78, 72.34),
    City('namangan', 41.00, 71.67),
    City('fergana', 40.39, 71.78),
    City('nukus', 42.46, 59.60),
    City('karshi', 38.86, 65.79),
    City('termez', 37.22, 67.28),
    City('jizzakh', 40.12, 67.84),
    City('gulistan', 40.49, 68.78),
    City('navoi', 40.10, 65.38),
    City('urgench', 41.55, 60.63),
  ];

  static City? byId(String? id) => all.where((c) => c.id == id).firstOrNull;
}
