import 'package:atlas_api/atlas_api.dart' as gen;
import 'package:built_collection/built_collection.dart';
import 'package:built_value/json_object.dart';
import 'package:dio/dio.dart';

import '../../../core/catalog/outfit_labels.dart' show outfitOccasions;
import '../../../core/logging/app_log.dart';
import '../../../core/media/item_thumbnail.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/nullable_text.dart';
import '../../../core/weather/data/location.dart';
import '../../../core/weather/domain/weather.dart';
import '../../../core/widgets/signed_image.dart';
import '../domain/calendar.dart';
import '../domain/outfit.dart';
import '../domain/outfit_candidate.dart';
import 'generated_outfits.dart';

gen.OutfitGenerateRequestWeather _weatherRequest(WeatherFields w) => gen.OutfitGenerateRequestWeather(
  (b) => b
    ..temperature = w.temperature
    ..feelsLike = w.feelsLike
    ..condition = w.condition
    ..precipitationProbability = w.precipitationProbability
    ..humidity = w.humidity
    ..windSpeed = w.windSpeed
    ..uvIndex = w.uvIndex,
);

/// A page of GET /api/v1/outfits with the server's `Date` (for the D4 check).
class OutfitList {
  const OutfitList(this.outfits, this.serverDate);
  final List<OutfitSummary> outfits;
  final DateTime? serverDate;
}

/// Thumbnail reference of an item (the 400 px rendition when there is one).
SignedImageRef? _thumbnailOf(gen.WardrobeItem item) {
  final image = item.primaryImage ?? item.images.firstOrNull;
  if (image == null) return null;
  return thumbnailRef(
    imageId: image.id,
    url: image.url,
    thumbnailUrl: image.thumbnailUrl,
    expiresAt: image.urlExpiresAt,
  );
}

/// Outfit operations of docs/api/openapi.json. Every method throws
/// `ApiFailure`; none of the writes is ever retried automatically.
class OutfitsRepository {
  OutfitsRepository(this._client);
  final AtlasApiClient _client;

  /// The thumbnail of a wardrobe item an outfit shows, read again from the
  /// server for a fresh signed URL (GET /api/v1/wardrobe/items/{id}). Null
  /// when the item has no image. Throws `ApiFailure` (404: the item is gone).
  Future<SignedImageRef?> itemImage(String itemId) async =>
      _thumbnailOf((await _client.call((api) => api.getWardrobeApi().getWardrobeItem(id: itemId))).item);

  /// Candidates from the backend. Weather: [weather] when the app already
  /// has it, else [location] (rounded) for the server to look it up, else
  /// none. [automatic]: Home's own request, which asks the stylist for no
  /// choice and costs nothing of the day's limit (sent only when true).
  Future<GeneratedOutfits> generate({
    String? occasion,
    RoundedLocation? location,
    WeatherFields? weather,
    required int seed,
    int topN = 3,
    String? itemId,
    bool automatic = false,
  }) {
    final request = gen.OutfitGenerateRequest(
      (b) => b
        ..automatic = automatic ? true : null
        ..itemId = itemId
        ..occasion = outfitOccasions.contains(occasion)
            ? gen.OutfitGenerateRequestOccasionEnum.valueOf(occasion!)
            : null
        ..weather = weather == null ? null : _weatherRequest(weather).toBuilder()
        ..lat = weather == null ? location?.lat : null
        ..lon = weather == null ? location?.lon : null
        ..seed = seed
        ..topN = topN,
    );
    return _client.call((api) async {
      try {
        final r = await api.getOutfitsApi().generateOutfits(outfitGenerateRequest: request);
        final data = r.data;
        return _wrap(r, data == null ? null : generatedOutfitsOf(data, weatherUsedIsNull: false));
      } on DioException catch (e) {
        final recovered = recoverNullWeatherUsed(e); // see generated_outfits.dart (D1)
        if (recovered == null) rethrow;
        return _wrap(e.response!, recovered);
      }
    });
  }

  /// The stylist's choice among a generation's outfits
  /// (GET /api/v1/outfits/picks/{id}). Throws `ApiFailure` (404: the choice
  /// expired or is not this user's). A state this client does not know
  /// reads as none: nothing more will be read.
  Future<OutfitPick> pick(String id) async {
    final p = (await _client.call((api) => api.getOutfitsApi().getOutfitPick(id: id))).pick;
    return OutfitPick(
      state: switch (p.state) {
        gen.OutfitPickStateEnum.pending => OutfitPickState.pending,
        gen.OutfitPickStateEnum.done => OutfitPickState.done,
        final unknown => _unknownPickState(unknown),
      },
      tempId: p.tempId,
      explanation: p.explanation,
    );
  }

  static OutfitPickState _unknownPickState(gen.OutfitPickStateEnum state) {
    AppLog.info('outfit pick: state ${state.name} not known here; read as none');
    return OutfitPickState.none;
  }

  static Response<GeneratedOutfits> _wrap(Response<Object?> r, GeneratedOutfits? data) =>
      Response(data: data, requestOptions: r.requestOptions, statusCode: r.statusCode, headers: r.headers);

  /// POST /api/v1/outfits — ONE request; returns the new outfit id.
  Future<String> save(NewOutfit outfit) async {
    final request = _saveRequestOf(outfit);
    return (await _client.call((api) => api.getOutfitsApi().saveOutfit(outfitSaveRequest: request))).outfit.id;
  }

  Future<OutfitList> list({required bool savedOnly}) async {
    final r = await _client.callResponse((api) => api.getOutfitsApi().listOutfits(saved: savedOnly ? 'true' : null));
    return OutfitList(List.unmodifiable(r.data!.outfits.map(_summaryOf)), _serverDate(r.headers));
  }

  static DateTime? _serverDate(Headers headers) {
    final value = headers.value('date');
    if (value == null) return null;
    try {
      return HttpDateParser.parse(value);
    } on FormatException {
      return null;
    }
  }

  Future<OutfitDetail> get(String id) async =>
      _detailOf((await _client.call((api) => api.getOutfitsApi().getOutfit(id: id))).outfit);

  Future<OutfitUpdate> rename(String id, String name) => _patch(id, gen.OutfitPatchRequest((b) => b..name = name));

  Future<OutfitUpdate> setSaved(String id, {required bool saved}) =>
      _patch(id, gen.OutfitPatchRequest((b) => b..isSaved = saved));

  Future<OutfitUpdate> _patch(String id, gen.OutfitPatchRequest request) async {
    final row = (await _client.call((api) => api.getOutfitsApi().updateOutfit(id: id, outfitPatchRequest: request)))
        .outfit;
    return OutfitUpdate(id: row.id, name: row.name, isSaved: row.isSaved, updatedAt: row.updatedAt);
  }

  Future<void> delete(String id) => _client.callVoid((api) => api.getOutfitsApi().deleteOutfit(id: id));

  /// The days of [from]..[to] (at most 62 days) that have an outfit, oldest
  /// first (GET /api/v1/calendar).
  Future<List<CalendarEntry>> calendar(CalendarDate from, CalendarDate to) async {
    final r = await _client.call((api) => api.getOutfitsApi().getCalendar(from: _dateOf(from), to: _dateOf(to)));
    return List.unmodifiable(r.days.map(_entryOf));
  }

  /// Puts the saved outfit [outfitId] on [date], replacing the day's outfit
  /// (PUT /api/v1/calendar/{date}). ONE request.
  Future<CalendarEntry> setDay(CalendarDate date, {required String outfitId, required bool worn}) async {
    final request = gen.CalendarDayRequest(
      (b) => b
        ..outfitId = outfitId
        ..worn = worn,
    );
    return _entryOf(
      (await _client.call(
        (api) => api.getOutfitsApi().setCalendarDay(date: _dateOf(date), calendarDayRequest: request),
      )).day,
    );
  }

  /// Removes the day's outfit (DELETE /api/v1/calendar/{date}; an empty day
  /// is fine).
  Future<void> clearDay(CalendarDate date) =>
      _client.callVoid((api) => api.getOutfitsApi().deleteCalendarDay(date: _dateOf(date)));

  Future<void> feedback(String id, OutfitFeedback kind) => _client.callVoid(
    (api) => api.getOutfitsApi().sendOutfitFeedback(
      id: id,
      outfitFeedbackRequest: gen.OutfitFeedbackRequest(
        (b) => b..feedback = gen.OutfitFeedbackRequestFeedbackEnum.valueOf(kind.name),
      ),
    ),
  );
}

/// What saving a generated candidate stores; [pickId]: the stylist's choice
/// of its generation, sent with every save of a generation that has one.
NewOutfit newOutfitOf(
  OutfitCandidate candidate, {
  required String? occasion,
  required WeatherFields? weatherUsed,
  required bool isSaved,
  String? pickId,
}) => NewOutfit(
  items: List.unmodifiable([for (final i in candidate.items) (itemId: i.id, role: i.role)]),
  occasion: outfitOccasions.contains(occasion) ? occasion : null,
  weather: weatherUsed,
  score: candidate.score,
  // The readable labels (the internal codes are not meant for people).
  reasons: readableReasons(candidate),
  explanation: candidate.explanation,
  isSaved: isSaved,
  pickId: pickId,
);

gen.OutfitSaveRequest _saveRequestOf(NewOutfit o) => gen.OutfitSaveRequest(
  (b) => b
    ..items = ListBuilder([
      for (final i in o.items)
        gen.OutfitSaveRequestItemsInner(
          (x) => x
            ..itemId = i.itemId
            ..role = i.role,
        ),
    ])
    ..occasion = outfitOccasions.contains(o.occasion) ? gen.OutfitSaveRequestOccasionEnum.valueOf(o.occasion!) : null
    ..weather = o.weather == null ? null : _weatherRequest(o.weather!).toBuilder()
    ..score = o.score
    ..reasons = o.reasons == null ? null : ListBuilder(o.reasons!)
    ..explanation = o.explanation
    ..isSaved = o.isSaved
    ..pickId = o.pickId,
);

/// The two fields of a stored `weatherSnapshot` the app reads (`{}` when the
/// outfit was made without weather; a value of another type is ignored).
WeatherSnapshot _snapshotOf(JsonObject snapshot) {
  final map = snapshot.isMap ? snapshot.asMap : const <Object?, Object?>{};
  final t = map['temperature'];
  final c = map['condition'];
  return WeatherSnapshot(temperature: t is num ? t : null, condition: c is String ? c : null);
}

OutfitImage _imageOf(gen.ImageObject i) => OutfitImage(
  id: i.id,
  url: i.url,
  thumbnailUrl: i.thumbnailUrl,
  urlExpiresAt: i.urlExpiresAt,
  isPrimary: i.isPrimary,
);

OutfitSummary _summaryOf(gen.OutfitSummary o) => OutfitSummary(
  id: o.id,
  name: o.name,
  occasion: o.occasion,
  score: o.score,
  reasons: List.unmodifiable(o.reasons),
  explanation: o.explanation,
  isSaved: o.isSaved,
  weatherSnapshot: _snapshotOf(o.weatherSnapshot),
  createdAt: o.createdAt,
  items: List.unmodifiable(
    o.items.map(
      (i) => OutfitSummaryItem(
        id: i.id,
        role: i.role,
        image: switch (i.image) {
          final image? => _imageOf(image),
          null => null,
        },
      ),
    ),
  ),
);

gen.Date _dateOf(CalendarDate d) => gen.Date(d.year, d.month, d.day);

CalendarEntry _entryOf(gen.CalendarDay d) => CalendarEntry(
  date: CalendarDate(d.date.year, d.date.month, d.date.day),
  worn: d.worn,
  outfit: _summaryOf(d.outfit),
);

OutfitDetail _detailOf(gen.OutfitDetail o) => OutfitDetail(
  id: o.id,
  name: o.name,
  occasion: o.occasion,
  score: o.score,
  explanation: o.explanation,
  explanationByStylist: o.explanationByStylist,
  reported: o.reported,
  isSaved: o.isSaved,
  createdAt: o.createdAt,
  updatedAt: o.updatedAt,
  reasons: List.unmodifiable(o.reasons),
  weatherSnapshot: _snapshotOf(o.weatherSnapshot),
  items: List.unmodifiable(
    o.items.map(
      (i) => OutfitDetailItem(
        id: i.id,
        role: i.role.text,
        wardrobeItemId: i.wardrobeItemId,
        item: OutfitWardrobeItem(
          id: i.item.id,
          category: i.item.category,
          subcategory: i.item.subcategory.text,
          colors: List.unmodifiable(i.item.colors),
          images: List.unmodifiable(i.item.images.map(_imageOf)),
        ),
      ),
    ),
  ),
);

/// Simple HTTP-date (RFC 7231 IMF-fixdate) parser for the `Date` header.
abstract final class HttpDateParser {
  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  static DateTime parse(String value) {
    final m = RegExp(r'^\w{3}, (\d{2}) (\w{3}) (\d{4}) (\d{2}):(\d{2}):(\d{2}) GMT$').firstMatch(value.trim());
    final month = m == null ? -1 : _months.indexOf(m[2]!);
    if (m == null || month < 0) throw const FormatException('not an HTTP date');
    return DateTime.utc(
      int.parse(m[3]!),
      month + 1,
      int.parse(m[1]!),
      int.parse(m[4]!),
      int.parse(m[5]!),
      int.parse(m[6]!),
    );
  }
}
