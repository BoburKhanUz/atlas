import 'package:atlas_api/atlas_api.dart' as api;
import 'package:atlas_mobile/features/buying/data/purchase_check_mapping.dart';
import 'package:atlas_mobile/features/buying/data/purchase_check_repository.dart';
import 'package:atlas_mobile/features/buying/domain/garment_correction.dart';
import 'package:atlas_mobile/features/buying/domain/purchase_check.dart';
import 'package:flutter_test/flutter_test.dart';

import 'buying_fixtures.dart';

PurchaseCheck read(Map<String, Object?> json) =>
    purchaseCheckOf(api.standardSerializers.deserializeWith(api.PurchaseCheck.serializer, json)!);

void main() {
  test('a ready check keeps the server’s verdict, words, outfits, occasions and gaps', () {
    final c = read(checkJson());
    expect(c.state, CheckState.ready);
    expect(c.pending, isFalse);
    expect(c.garment!.name, 'Kulrang palto');
    final r = c.result!;
    expect(
      (r.level, r.levelLabel, r.text),
      (VerdictLevel.worthIt, 'Olsa arziydi', 'Bu kiyim garderobingiz bilan 7 ta obraz beradi.'),
    );
    expect(r.outfits, hasLength(3));
    expect(r.outfits.first.where((p) => p.checked), hasLength(1));
    expect([for (final o in r.occasions) (o.occasion, o.count)], [('work', 4), ('date', 3), ('casual', 5)]);
    expect(r.gaps.single.season, isTrue);
    expect(r.gaps.single.kinds, [KeyKind.outerwear]);
  });

  test('what a newer server sends is never shown raw: state, verdict, occasion, gap, piece', () {
    expect(read(checkJson(state: 'paused')).state, CheckState.analysing);
    final r = read(
      checkJson(
        result: resultJson(
          level: 'perhaps',
          occasions: const [('gala', 2), ('work', 0), ('casual', 1)],
          missing: const ['shoes', 'gloves'],
          gaps: const [
            {
              'kind': 'season',
              'kinds': ['gloves'],
            },
            {
              'kind': 'colour',
              'kinds': ['top'],
            },
          ],
        ),
      ),
    ).result!;
    expect(r.level, VerdictLevel.think);
    expect([for (final o in r.occasions) o.occasion], ['casual']);
    expect(r.missing, [KeyKind.shoes]);
    expect(r.gaps, isEmpty);
  });

  test('a check waits for the server while it is analysed and while its text is written', () {
    expect(read(checkJson(state: 'analysing')).pending, isTrue);
    expect(read(checkJson(result: resultJson(textState: 'pending'))).pending, isTrue);
    expect(
      read(
        checkJson(
          result: resultJson(textState: 'done', textSource: 'ai'),
        ),
      ).pending,
      isFalse,
    );
    expect(read(checkJson(state: 'failed')).pending, isFalse);
  });

  test('an attribute under 0.6 is unsure until the user corrects it', () {
    Set<CheckAttribute> unsure(Map<String, num> confidences, [List<Map<String, Object?>> log = const []]) => read(
      checkJson(
        garment: garmentJson(confidences: confidences, correctionLog: log),
      ),
    ).garment!.unsure;
    expect(unsure({'subcategory': 0.59, 'colors': 0.6, 'pattern': 0.2}), {CheckAttribute.kind, CheckAttribute.pattern});
    expect(
      unsure(
        {'pattern': 0.2},
        [
          {'field': 'pattern', 'from': 'solid', 'to': 'striped', 'at': '2026-10-05T10:00:00.000Z'},
        ],
      ),
      isEmpty,
    );
  });

  test('what the wardrobe has for an outfit: neither the missing pieces nor the garment’s own place', () {
    List<KeyKind> owned(String? slot, List<String> missing) => read(
      checkJson(
        result: resultJson(slot: slot, missing: missing),
      ),
    ).result!.owned;
    expect(owned('top', ['shoes']), [KeyKind.bottom]);
    expect(owned('footwear', ['bottom']), [KeyKind.top]);
    expect(owned('dress', ['shoes']), isEmpty);
    expect(owned('outerwear', ['shoes']), [KeyKind.bottom, KeyKind.top]);
  });

  group('a correction', () {
    final garment = read(checkJson(garment: garmentJson(colors: const ['gray', 'black', 'white']))).garment!;

    test('sends only what changed', () {
      final c = GarmentCorrection.of(garment);
      expect(c.changesFrom(garment), isEmpty);
      expect(c.withPattern('striped').changesFrom(garment), {'pattern': 'striped'});
      expect(c.withKind('jacket').changesFrom(garment), {'subcategory': 'jacket'});
    });

    test('to a kind of another category moves the category too', () {
      expect(GarmentCorrection.of(garment).withKind('knit').changesFrom(garment), {
        'category': 'shirt',
        'subcategory': 'knit',
      });
    });

    test('of the main colour replaces it and keeps the others once each', () {
      final c = GarmentCorrection.of(garment);
      expect(c.withColor('navy').changesFrom(garment), {
        'colors': ['navy', 'black', 'white'],
      });
      expect(c.withColor('black').changesFrom(garment), {
        'colors': ['black', 'white'],
      });
    });

    test('with a value outside the contract is never sent', () {
      expect(() => PurchaseCheckRepository.patchOf({'pattern': 'dots'}), throwsArgumentError);
      expect(
        PurchaseCheckRepository.patchOf({
          'colors': ['navy'],
        }).colors,
        hasLength(1),
      );
    });
  });
}
