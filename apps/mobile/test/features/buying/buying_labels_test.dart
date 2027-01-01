import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/features/buying/domain/purchase_check.dart';
import 'package:atlas_mobile/features/buying/presentation/buying_labels.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('BuyingLabels', () {
    test('a name keeps its words but the two everyday ones', () {
      expect(BuyingLabels.name('Kulrang palto'), 'Kulrang palto');
      expect(BuyingLabels.name('Krem trikotaj'), 'Krem sviter');
    });

    test('the general type and the known style', () {
      expect(BuyingLabels.typeAndStyle('outerwear', 'coat', 'classic'), 'Ustki kiyim, klassik uslub');
      expect(BuyingLabels.typeAndStyle('shirt', 'knit', 'something_new'), 'Sviter');
    });

    test('when: the hour today, "Kecha", then the date', () {
      final now = DateTime(2026, 10, 5, 0, 30);
      expect(BuyingLabels.when(DateTime(2026, 10, 5, 0, 5), now), '00:05');
      expect(BuyingLabels.when(DateTime(2026, 10, 4, 23, 59), now), 'Kecha');
      expect(BuyingLabels.when(DateTime(2026, 10, 3, 9), now), '3-oktabr');
    });

    test('every kind has its own words in every language', () {
      for (final locale in AppLocalizations.supportedLocales) {
        final l = lookupAppLocalizations(locale);
        for (final text in <String Function(String)>[
          l.buyingGapSeason,
          l.buyingGapKind,
          l.buyingKindMissing,
          l.buyingMissingHint,
          l.buyingAddKind,
        ]) {
          final said = {for (final k in KeyKind.values) text(k.name)};
          expect(said, hasLength(KeyKind.values.length), reason: '$locale: $said');
        }
      }
    });
  });
}
