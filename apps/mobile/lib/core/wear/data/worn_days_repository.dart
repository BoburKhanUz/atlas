import 'package:atlas_api/atlas_api.dart' as gen;

import '../../network/api_client.dart';

/// Reads from the calendar on which days a garment was worn.
class WornDaysRepository {
  const WornDaysRepository(this._client);
  final AtlasApiClient _client;

  /// The days between [from] and [to], both included, on which an outfit with
  /// the garment of photo [imageId] was marked worn, oldest first. The
  /// calendar names a garment by its photo, so the photo's id finds it.
  Future<List<DateTime>> daysWorn(String imageId, {required DateTime from, required DateTime to}) async {
    gen.Date date(DateTime d) => gen.Date(d.year, d.month, d.day);
    final answer = await _client.call((api) => api.getOutfitsApi().getCalendar(from: date(from), to: date(to)));
    return [
      for (final d in answer.days)
        if (d.worn && d.outfit.items.any((i) => i.image?.id == imageId))
          DateTime(d.date.year, d.date.month, d.date.day),
    ]..sort();
  }
}
