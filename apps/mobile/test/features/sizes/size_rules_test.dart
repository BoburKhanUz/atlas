import 'package:atlas_mobile/features/sizes/domain/size_passport.dart';
import 'package:atlas_mobile/features/sizes/domain/size_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// The size passport's form rules and its texts (docs/plan/BA1.md). The
/// expected values are written out by hand.
void main() {
  SizeDraft woman([Map<Measure, String> texts = const {}]) => SizeDraft(body: SizeBody.woman, texts: texts);

  group('the draft', () {
    test('a body is enough; empty measurements are unknown', () {
      final d = woman();
      expect(d.isValid, isTrue);
      expect(d.values.values.every((v) => v == null), isTrue);
    });

    test('no body: not ready', () {
      expect(const SizeDraft().isValid, isFalse);
      expect(const SizeDraft(texts: {Measure.chest: '88'}).isValid, isFalse);
      expect(const SizeDraft().withBody(SizeBody.man).isValid, isTrue);
    });

    test('a measurement: a number in range; the foot with one decimal, a comma or a dot', () {
      final d = woman({Measure.chest: '88', Measure.foot: '24,5', Measure.waist: ' 71 ', Measure.hips: '95.0'});
      expect(d.isValid, isTrue);
      expect(d.values, {
        Measure.height: null,
        Measure.chest: 88,
        Measure.waist: 71,
        Measure.hips: 95,
        Measure.insideLeg: null,
        Measure.foot: 24.5,
      });
      expect(d.values[Measure.chest], isA<int>());
    });

    test('the problems of a measurement, at the server\'s edges', () {
      DraftProblem? problem(Measure m, String text) => woman({m: text}).problemOf(m);
      expect(problem(Measure.chest, 'abc'), DraftProblem.notANumber);
      for (final (m, low, high) in [
        (Measure.height, 100, 230),
        (Measure.chest, 60, 180),
        (Measure.waist, 45, 180),
        (Measure.hips, 60, 190),
        (Measure.insideLeg, 50, 110),
      ]) {
        expect(problem(m, '${low - 1}'), DraftProblem.outOfRange, reason: '${m.wire} ${low - 1}');
        expect(problem(m, '$low'), isNull, reason: '${m.wire} $low');
        expect(problem(m, '$high'), isNull, reason: '${m.wire} $high');
        expect(problem(m, '${high + 1}'), DraftProblem.outOfRange, reason: '${m.wire} ${high + 1}');
      }
      expect(problem(Measure.chest, '88,5'), DraftProblem.tooManyDecimals);
      expect(problem(Measure.foot, '24,55'), DraftProblem.tooManyDecimals);
      expect(problem(Measure.foot, '14,9'), DraftProblem.outOfRange);
      expect(problem(Measure.foot, '15'), isNull);
      expect(problem(Measure.foot, '35'), isNull);
      expect(problem(Measure.foot, '35,1'), DraftProblem.outOfRange);
      expect(woman({Measure.chest: '181'}).isValid, isFalse);
    });

    test('a saved passport as a draft writes numbers the Uzbek way; none gives an empty draft', () {
      final d = SizeDraft.of(
        const SizePassport(
          body: SizeBody.woman,
          measurements: {Measure.chest: 88, Measure.foot: 24.5},
          sizes: PassportSizes(),
        ),
      );
      expect(d.body, SizeBody.woman);
      expect(d.texts, {Measure.chest: '88', Measure.foot: '24,5'});
      expect(d.isValid, isTrue);
      final none = SizeDraft.of(null);
      expect(none.body, isNull);
      expect(none.texts, isEmpty);
    });
  });

  group('the texts', () {
    const sizes = PassportSizes(
      tops: SizeTop(letter: 'S', ru: 44, eu: 38, between: false),
      bottoms: SizeBottom(ru: 44, between: true),
      jeans: SizeJeans(w: 28, l: 32),
      shoes: SizeShoes(eu: 39, footCm: 24.5, between: true),
    );
    const full = SizePassport(
      body: SizeBody.woman,
      measurements: {Measure.chest: 88, Measure.waist: 71, Measure.hips: 95, Measure.insideLeg: 81, Measure.foot: 24.5},
      sizes: sizes,
    );

    test('the size lines, in the card\'s order', () {
      expect(
        [for (final l in sizeLines(sizes)) (l.label, l.value, l.between)],
        [
          ('Ust kiyim, ko‘ylak', 'S · RU 44 · EU 38', false),
          ('Shim, yubka', 'RU 44', true),
          ('Jinsi', 'W28 L32', false),
          ('Oyoq kiyim', 'EU 39 · 24,5 sm', true),
        ],
      );
    });

    test('a top without a letter, jeans without a length', () {
      expect(
        [
          for (final l in sizeLines(
            const PassportSizes(
              tops: SizeTop(letter: null, ru: 64, eu: 58, between: false),
              jeans: SizeJeans(w: 30, l: null),
            ),
          ))
            (l.label, l.value),
        ],
        [('Ust kiyim, ko‘ylak', 'RU 64 · EU 58'), ('Jinsi', 'W30')],
      );
    });

    test('the copied text: the size system, the measurements, the sizes', () {
      expect(
        passportText(full),
        'Mening o‘lchamlarim (ayol)\n'
        'O‘lchamlar: ko‘krak aylanasi 88 sm, bel aylanasi 71 sm, son (bo‘ksa) aylanasi 95 sm, '
        'oyoq ichki uzunligi 81 sm, oyoq kafti uzunligi 24,5 sm\n'
        'Ust kiyim, ko‘ylak: S · RU 44 · EU 38\n'
        'Shim, yubka: RU 44 (Ikki o‘lcham orasida — kattarog‘ini oling)\n'
        'Jinsi: W28 L32\n'
        'Oyoq kiyim: EU 39 · 24,5 sm (Ikki o‘lcham orasida — kattarog‘ini oling)',
      );
      expect(
        passportText(
          const SizePassport(body: SizeBody.man, measurements: {Measure.height: 180}, sizes: PassportSizes()),
        ),
        'Mening o‘lchamlarim (erkak)\nO‘lchamlar: bo‘y 180 sm',
      );
    });

    test('what is missing for more sizes', () {
      expect(missingFor(full), isEmpty);
      const man = SizePassport(body: SizeBody.man, measurements: {}, sizes: PassportSizes());
      expect(missingFor(man), [Measure.chest, Measure.waist, Measure.insideLeg, Measure.foot]);
      const woman = SizePassport(body: SizeBody.woman, measurements: {}, sizes: PassportSizes());
      expect(missingFor(woman), [Measure.chest, Measure.hips, Measure.waist, Measure.insideLeg, Measure.foot]);
      // Jeans from the waist alone have no length: the inside leg is asked.
      final noLength = SizePassport(
        body: SizeBody.woman,
        measurements: {...full.measurements}..remove(Measure.insideLeg),
        sizes: const PassportSizes(
          tops: SizeTop(letter: 'S', ru: 44, eu: 38, between: false),
          bottoms: SizeBottom(ru: 44, between: true),
          jeans: SizeJeans(w: 28, l: null),
          shoes: SizeShoes(eu: 39, footCm: 24.5, between: true),
        ),
      );
      expect(missingFor(noLength), [Measure.insideLeg]);
    });

    test('numbers: a decimal comma, no ",0"', () {
      expect(uzNumber(24.5), '24,5');
      expect(uzNumber(24.0), '24');
      expect(uzNumber(43), '43');
    });
  });
}
