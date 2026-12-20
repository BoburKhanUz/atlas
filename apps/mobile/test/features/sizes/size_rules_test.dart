import 'package:atlas_mobile/features/sizes/domain/size_person.dart';
import 'package:atlas_mobile/features/sizes/domain/size_text.dart';
import 'package:flutter_test/flutter_test.dart';

/// The size passport's form rules and its texts (docs/plan/BA1.md). The
/// expected values are written out by hand.
void main() {
  SizeDraft adult({String name = 'Dilnoza', Map<Measure, String> texts = const {}}) =>
      SizeDraft(name: name, relation: SizeRelation.self, body: SizeBody.woman, texts: texts);

  group('the draft', () {
    test('a name, a relation and a body are enough; empty measurements are unknown', () {
      final d = adult();
      expect(d.isValid, isTrue);
      expect(d.values.values.every((v) => v == null), isTrue);
    });

    test('the name: trimmed, not empty, at most 40 characters as the server counts them', () {
      expect(adult(name: '   ').nameProblem, DraftProblem.nameEmpty);
      expect(adult(name: 'ё' * 40).nameProblem, isNull);
      expect(adult(name: 'a' * 41).nameProblem, DraftProblem.nameTooLong);
      // The server counts UTF-16 units: an emoji is two.
      expect(adult(name: '😀' * 20).nameProblem, isNull);
      expect(adult(name: '😀' * 21).nameProblem, DraftProblem.nameTooLong);
      expect(adult(name: '  Ali  ').isValid, isTrue);
    });

    test('no relation or no body: not ready', () {
      expect(const SizeDraft(name: 'A', body: SizeBody.man).isValid, isFalse);
      expect(const SizeDraft(name: 'A', relation: SizeRelation.other).isValid, isFalse);
    });

    test('a measurement: a number in range; the foot with one decimal, a comma or a dot', () {
      final d = adult(texts: {Measure.chest: '88', Measure.foot: '24,5', Measure.waist: ' 71 ', Measure.hips: '95.0'});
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

    test('the problems of a measurement', () {
      DraftProblem? problem(Measure m, String text) => adult(texts: {m: text}).problemOf(m);
      expect(problem(Measure.chest, 'abc'), DraftProblem.notANumber);
      expect(problem(Measure.chest, '39'), DraftProblem.outOfRange);
      expect(problem(Measure.chest, '40'), isNull);
      expect(problem(Measure.chest, '180'), isNull);
      expect(problem(Measure.chest, '181'), DraftProblem.outOfRange);
      expect(problem(Measure.chest, '88,5'), DraftProblem.tooManyDecimals);
      expect(problem(Measure.foot, '24,55'), DraftProblem.tooManyDecimals);
      expect(problem(Measure.foot, '7,9'), DraftProblem.outOfRange);
      expect(problem(Measure.foot, '35'), isNull);
      expect(problem(Measure.height, '44'), DraftProblem.outOfRange);
      expect(adult(texts: {Measure.chest: '181'}).isValid, isFalse);
    });

    test('a child fills in the height and the foot only; adult measurements are not sent', () {
      const d = SizeDraft(
        name: 'Ali',
        relation: SizeRelation.child,
        body: SizeBody.boy,
        texts: {Measure.height: '112', Measure.chest: '999', Measure.foot: '19'},
      );
      expect(d.shown, [Measure.height, Measure.foot]);
      expect(d.isValid, isTrue, reason: 'a hidden field is not checked');
      expect(d.values[Measure.height], 112);
      expect(d.values[Measure.chest], isNull);
      expect(d.values[Measure.foot], 19);
    });

    test('a person as a draft writes numbers the Uzbek way', () {
      final d = SizeDraft.of(
        const SizePerson(
          id: 'p1',
          name: 'Dilnoza',
          relation: SizeRelation.self,
          body: SizeBody.woman,
          measurements: {Measure.chest: 88, Measure.foot: 24.5},
          sizes: PersonSizes(),
        ),
      );
      expect(d.texts, {Measure.chest: '88', Measure.foot: '24,5'});
      expect(d.isValid, isTrue);
    });
  });

  group('the texts', () {
    const sizes = PersonSizes(
      tops: SizeTop(letter: 'S', ru: 44, eu: 38, between: false),
      bottoms: SizeBottom(ru: 44, between: true),
      jeans: SizeJeans(w: 28, l: 32),
      shoes: SizeShoes(eu: 39, footCm: 24.5, between: true),
    );
    const dilnoza = SizePerson(
      id: 'p1',
      name: 'Dilnoza',
      relation: SizeRelation.self,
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

    test('a top without a letter, jeans without a length, a child\'s size', () {
      expect(
        [
          for (final l in sizeLines(
            const PersonSizes(
              tops: SizeTop(letter: null, ru: 64, eu: 58, between: false),
              jeans: SizeJeans(w: 30, l: null),
              kids: SizeKids(height: 116, between: true),
            ),
          ))
            (l.label, l.value),
        ],
        [('Bolalar kiyimi', '116 o‘lcham'), ('Ust kiyim, ko‘ylak', 'RU 64 · EU 58'), ('Jinsi', 'W30')],
      );
    });

    test('the copied text: who, the measurements, the sizes', () {
      expect(
        passportText(dilnoza),
        'Dilnoza (ayol)\n'
        'O‘lchamlar: ko‘krak aylanasi 88 sm, bel aylanasi 71 sm, son (bo‘ksa) aylanasi 95 sm, '
        'oyoq ichki uzunligi 81 sm, oyoq kafti uzunligi 24,5 sm\n'
        'Ust kiyim, ko‘ylak: S · RU 44 · EU 38\n'
        'Shim, yubka: RU 44 (Ikki o‘lcham orasida — kattarog‘ini oling)\n'
        'Jinsi: W28 L32\n'
        'Oyoq kiyim: EU 39 · 24,5 sm (Ikki o‘lcham orasida — kattarog‘ini oling)',
      );
    });

    test('what is missing for more sizes', () {
      expect(missingFor(dilnoza), isEmpty);
      const empty = SizePerson(
        id: 'p2',
        name: 'Aziz',
        relation: SizeRelation.spouse,
        body: SizeBody.man,
        measurements: {},
        sizes: PersonSizes(),
      );
      expect(missingFor(empty), [Measure.chest, Measure.waist, Measure.insideLeg, Measure.foot]);
      // Jeans from the waist alone have no length: the inside leg is asked.
      final noLength = SizePerson(
        id: 'p4',
        name: 'Dilnoza',
        relation: SizeRelation.self,
        body: SizeBody.woman,
        measurements: {...dilnoza.measurements}..remove(Measure.insideLeg),
        sizes: const PersonSizes(
          tops: SizeTop(letter: 'S', ru: 44, eu: 38, between: false),
          bottoms: SizeBottom(ru: 44, between: true),
          jeans: SizeJeans(w: 28, l: null),
          shoes: SizeShoes(eu: 39, footCm: 24.5, between: true),
        ),
      );
      expect(missingFor(noLength), [Measure.insideLeg]);
      const child = SizePerson(
        id: 'p3',
        name: 'Ali',
        relation: SizeRelation.child,
        body: SizeBody.boy,
        measurements: {},
        sizes: PersonSizes(),
      );
      expect(missingFor(child), [Measure.height, Measure.foot]);
      expect(personSubtitle(child), 'Farzandim, o‘g‘il bola');
    });

    test('numbers: a decimal comma, no ",0"', () {
      expect(uzNumber(24.5), '24,5');
      expect(uzNumber(24.0), '24');
      expect(uzNumber(43), '43');
    });
  });
}
