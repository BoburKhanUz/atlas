import 'package:atlas_api/atlas_api.dart' as gen show SizePassport;
import 'package:atlas_api/atlas_api.dart' show SizePassportPut, SizePassportPutBodyEnum, SizeSet;

import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../domain/size_passport.dart';

/// The size passport's operations (/api/v1/sizes). Throws `ApiFailure`.
/// Nothing is retried automatically: a save or a deletion is ONE request.
class SizesRepository {
  SizesRepository(this._client);
  final AtlasApiClient _client;

  /// The user's passport; null when they have none.
  Future<SizePassport?> get() async {
    final r = await _client.call((api) => api.getProfileApi().getSizePassport());
    return switch (r.passport) {
      final p? => passportOf(p),
      null => null,
    };
  }

  /// Replaces the whole passport: an empty measurement is left out, which
  /// the server keeps as unknown.
  Future<SizePassport> put(SizeDraft draft) async {
    final v = draft.values;
    final r = await _client.call(
      (api) => api.getProfileApi().putSizePassport(
        sizePassportPut: SizePassportPut(
          (b) => b
            ..body = SizePassportPutBodyEnum.valueOf(draft.body!.wire)
            ..heightCm = v[Measure.height] as int?
            ..chestCm = v[Measure.chest] as int?
            ..waistCm = v[Measure.waist] as int?
            ..hipsCm = v[Measure.hips] as int?
            ..insideLegCm = v[Measure.insideLeg] as int?
            ..footCm = v[Measure.foot],
        ),
      ),
    );
    return switch (r.passport) {
      final p? => passportOf(p),
      null => throw const UnexpectedResponseFailure(reason: 'a saved size passport came back empty'),
    };
  }

  Future<void> delete() => _client.callVoid((api) => api.getProfileApi().deleteSizePassport());

  /// The passport as the app keeps it; an unknown body (a newer server) is
  /// refused rather than guessed.
  static SizePassport passportOf(gen.SizePassport p) {
    final body = SizeBody.of(p.body.name);
    if (body == null) {
      throw const UnexpectedResponseFailure(reason: 'unknown size passport body');
    }
    return SizePassport(
      body: body,
      measurements: Map.unmodifiable({
        Measure.height: ?p.heightCm,
        Measure.chest: ?p.chestCm,
        Measure.waist: ?p.waistCm,
        Measure.hips: ?p.hipsCm,
        Measure.insideLeg: ?p.insideLegCm,
        Measure.foot: ?p.footCm,
      }),
      sizes: _sizesOf(p.sizes),
    );
  }

  static PassportSizes _sizesOf(SizeSet s) => PassportSizes(
    tops: switch (s.tops) {
      final t? => SizeTop(letter: t.letter, ru: t.ru, eu: t.eu, between: t.between),
      null => null,
    },
    bottoms: switch (s.bottoms) {
      final b? => SizeBottom(ru: b.ru, between: b.between),
      null => null,
    },
    jeans: switch (s.jeans) {
      final j? => SizeJeans(w: j.w, l: j.l),
      null => null,
    },
    shoes: switch (s.shoes) {
      final sh? => SizeShoes(eu: sh.eu.toDouble(), footCm: sh.footCm.toDouble(), between: sh.between),
      null => null,
    },
  );
}
