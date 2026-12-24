import 'dart:convert';

import 'package:atlas_api/atlas_api.dart'
    show PurchaseCheckAdviceSlotEnum, PurchaseCheckListResponse, PurchaseCheckResponse, standardSerializers;
import 'package:built_value/serializer.dart' show FullType;
import 'package:flutter_test/flutter_test.dart';

// The generated client reads the buying advisor's answers (docs/plan/BA2.md)
// as the server writes them: a ready check with its result, one still
// analysing, and the list.

const _image =
    '{"id":"c1","url":"/api/v1/media/users/u/a_display.webp?exp=1&sig=s","thumbnailUrl":"/api/v1/media/users/u/a_thumb.webp?exp=1&sig=s",'
    '"urlExpiresAt":"2026-12-24T04:49:34.000Z","width":600,"height":800,"isPrimary":true}';

String _check({required String state, String? slot, bool ready = true}) {
  final garment = ready
      ? '{"name":"Ko‘ylak","category":"shirt","subcategory":"tshirt","colors":["ivory"],"pattern":"solid","material":null,'
            '"sleeveLength":null,"fit":null,"style":null,"season":["summer"],"gender":null,"formality":null,'
            '"confidences":{"category":0.9},"wasCorrected":false,"correctionLog":[]}'
      : 'null';
  final result = ready
      ? '{"verdict":{"level":"think","label":"O‘ylab ko‘ring","reasons":[{"code":"near_duplicate","label":"x"}]},'
            '"text":{"state":"none","source":"rules","text":"x"},"slot":${slot == null ? 'null' : '"$slot"'},'
            '"outfitCount":4,"outfitsCapped":false,"outfitCap":50,'
            '"outfits":[{"score":87,"pieces":[{"slot":"top","garment":true,"itemId":null,"image":$_image},'
            '{"slot":"bottom","garment":false,"itemId":"c-jeans","image":null}]}],'
            '"occasions":[{"occasion":"casual","count":3}],"missing":[],'
            '"similar":[{"itemId":"c-tee","level":"near_duplicate","label":"x","image":null}],"sameKind":2,'
            '"colorFit":{"fit":null,"label":null,"locked":true,"hasProfile":false},'
            '"style":{"dislikedStyle":false,"dislikedColor":false,"matches":true,"label":"Uslubingizga mos"},'
            '"gaps":[{"kind":"season","kinds":["outerwear"]}],"balance":{"before":60,"after":64}}'
      : 'null';
  return '{"check":{"id":"c1","state":"$state","reason":null,"message":null,"image":$_image,"garment":$garment,'
      '"result":$result,"addedItemId":null,"createdAt":"2026-12-24T04:00:00.000Z","updatedAt":"2026-12-24T04:00:00.000Z",'
      '"expiresAt":"2026-12-31T04:00:00.000Z"}}';
}

PurchaseCheckResponse _read(String body) =>
    standardSerializers.deserialize(jsonDecode(body), specifiedType: const FullType(PurchaseCheckResponse))
        as PurchaseCheckResponse;

void main() {
  test('a ready check reads with its result and pictures', () {
    final check = _read(_check(state: 'ready', slot: 'top')).check;
    final result = check.result!;
    expect(check.garment!.category, 'shirt');
    expect(result.slot, PurchaseCheckAdviceSlotEnum.top);
    expect(result.verdict.reasons.single.label, 'x');
    expect(result.outfits.single.pieces.first.garment, isTrue);
    expect(result.outfits.single.pieces.last.image, isNull);
    expect(result.occasions.single.count, 3);
    expect(result.gaps.single.kinds.single.name, 'outerwear');
    expect(result.balance!.after, 64);
    expect(result.style.matches, isTrue);
    expect(result.style.label, 'Uslubingizga mos');
  });

  test('a result without a slot, and a check still analysing, read too', () {
    expect(_read(_check(state: 'ready')).check.result!.slot, isNull);
    final analysing = _read(_check(state: 'analysing', ready: false)).check;
    expect(analysing.garment, isNull);
    expect(analysing.result, isNull);
  });

  test('the list reads', () {
    const body =
        '{"checks":[{"id":"c1","state":"ready","level":"skip","levelLabel":"Shart emas","name":"Ko‘ylak","image":$_image,'
        '"addedItemId":null,"createdAt":"2026-12-24T04:00:00.000Z","expiresAt":"2026-12-31T04:00:00.000Z"}]}';
    final list = standardSerializers.deserialize(
      jsonDecode(body),
      specifiedType: const FullType(PurchaseCheckListResponse),
    ) as PurchaseCheckListResponse;
    expect(list.checks.single.levelLabel, 'Shart emas');
  });
}
