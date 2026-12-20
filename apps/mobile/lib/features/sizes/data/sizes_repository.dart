import 'package:atlas_api/atlas_api.dart' as gen show SizePersonCreateBodyEnum, SizePersonCreateRelationEnum;
import 'package:atlas_api/atlas_api.dart'
    show
        SizePerson,
        SizePersonCreate,
        SizePersonPatch,
        SizePersonPatchBodyEnum,
        SizePersonPatchRelationEnum,
        SizePersonResponse,
        SizeSet,
        standardSerializers;
import 'package:dio/dio.dart' show Headers, Options;

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/interceptors.dart' show AtlasRequestExtra;
import '../domain/size_person.dart' as domain;

/// The size passport's operations (/api/v1/sizes). Throws `ApiFailure`.
/// Nothing is retried automatically: an add or a change is ONE request.
class SizesRepository {
  SizesRepository(this._client);
  final AtlasApiClient _client;

  Future<List<domain.SizePerson>> list() async {
    final r = await _client.call((api) => api.getProfileApi().listSizePeople());
    return List.unmodifiable(r.people.map(personOf));
  }

  /// Adds a person; an empty measurement is simply left out (unknown).
  Future<domain.SizePerson> add(domain.SizeDraft draft) async {
    final v = draft.values;
    final r = await _client.call(
      (api) => api.getProfileApi().addSizePerson(
        sizePersonCreate: SizePersonCreate(
          (b) => b
            ..name = draft.name.trim()
            ..relation = gen.SizePersonCreateRelationEnum.valueOf(draft.relation!.wire)
            ..body = gen.SizePersonCreateBodyEnum.valueOf(draft.body!.wire)
            ..heightCm = v[domain.Measure.height] as int?
            ..chestCm = v[domain.Measure.chest] as int?
            ..waistCm = v[domain.Measure.waist] as int?
            ..hipsCm = v[domain.Measure.hips] as int?
            ..insideLegCm = v[domain.Measure.insideLeg] as int?
            ..footCm = v[domain.Measure.foot],
        ),
      ),
    );
    return personOf(r.person);
  }

  /// Replaces the person's name, relation, body and every measurement: an
  /// empty one is sent as null, which clears it. The generated client drops
  /// every null it serializes, so the body is the generated one plus those
  /// explicit nulls, sent as the generated operation sends it (PATCH, JSON,
  /// bearer).
  Future<domain.SizePerson> update(String id, domain.SizeDraft draft) async {
    final v = draft.values;
    final request = SizePersonPatch(
      (b) => b
        ..name = draft.name.trim()
        ..relation = SizePersonPatchRelationEnum.valueOf(draft.relation!.wire)
        ..body = SizePersonPatchBodyEnum.valueOf(draft.body!.wire)
        ..heightCm = v[domain.Measure.height] as int?
        ..chestCm = v[domain.Measure.chest] as int?
        ..waistCm = v[domain.Measure.waist] as int?
        ..hipsCm = v[domain.Measure.hips] as int?
        ..insideLegCm = v[domain.Measure.insideLeg] as int?
        ..footCm = v[domain.Measure.foot],
    );
    final body = (standardSerializers.serializeWith(SizePersonPatch.serializer, request)! as Map)
        .cast<String, Object?>();
    for (final m in domain.Measure.values) {
      body.putIfAbsent(m.wire, () => null);
    }
    final path = '/api/v1/sizes/${Uri.encodeComponent(id)}';
    final response = await _client.callResponse(
      (_) => _client.dio.request<Object>(
        path,
        data: body,
        options: Options(
          method: 'PATCH',
          contentType: Headers.jsonContentType,
          extra: const {
            AtlasRequestExtra.secure: [
              {'type': 'http', 'scheme': 'bearer', 'name': 'bearerAuth'},
            ],
          },
        ),
      ),
    );
    final SizePersonResponse parsed;
    try {
      parsed = standardSerializers.deserializeWith(SizePersonResponse.serializer, response.data)!;
    } on Object {
      AppLog.warn('API response does not match the contract (/api/v1/sizes/{id})');
      throw UnexpectedResponseFailure(statusCode: response.statusCode, reason: 'body is not a SizePersonResponse');
    }
    return personOf(parsed.person);
  }

  Future<void> delete(String id) => _client.callVoid((api) => api.getProfileApi().deleteSizePerson(id: id));

  /// A person as the app keeps it; an unknown relation or body (a newer
  /// server) is refused rather than guessed.
  static domain.SizePerson personOf(SizePerson p) {
    final relation = domain.SizeRelation.of(p.relation.name);
    final body = domain.SizeBody.of(p.body.name);
    if (relation == null || body == null) {
      throw const UnexpectedResponseFailure(reason: 'unknown size passport relation or body');
    }
    return domain.SizePerson(
      id: p.id,
      name: p.name,
      relation: relation,
      body: body,
      measurements: Map.unmodifiable({
        domain.Measure.height: ?p.heightCm,
        domain.Measure.chest: ?p.chestCm,
        domain.Measure.waist: ?p.waistCm,
        domain.Measure.hips: ?p.hipsCm,
        domain.Measure.insideLeg: ?p.insideLegCm,
        domain.Measure.foot: ?p.footCm,
      }),
      sizes: _sizesOf(p.sizes),
    );
  }

  static domain.PersonSizes _sizesOf(SizeSet s) => domain.PersonSizes(
    tops: switch (s.tops) {
      final t? => domain.SizeTop(letter: t.letter, ru: t.ru, eu: t.eu, between: t.between),
      null => null,
    },
    bottoms: switch (s.bottoms) {
      final b? => domain.SizeBottom(ru: b.ru, between: b.between),
      null => null,
    },
    jeans: switch (s.jeans) {
      final j? => domain.SizeJeans(w: j.w, l: j.l),
      null => null,
    },
    shoes: switch (s.shoes) {
      final sh? => domain.SizeShoes(eu: sh.eu.toDouble(), footCm: sh.footCm.toDouble(), between: sh.between),
      null => null,
    },
    kids: switch (s.kids) {
      final k? => domain.SizeKids(height: k.height, between: k.between),
      null => null,
    },
  );
}
