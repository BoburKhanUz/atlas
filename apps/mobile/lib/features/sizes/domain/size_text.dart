import 'size_person.dart';

/// How the passport's sizes read on screen and in the copied text
/// (docs/plan/BA1.md).

/// Shops differ by up to one size; every size screen says so.
const sizeApproximateNote = 'Brendga qarab bir o‘lcham farq qilishi mumkin — do‘kon jadvali bilan solishtiring.';

/// Said under a size whose measurement is within reach of the next one.
const sizeBetweenNote = 'Ikki o‘lcham orasida — kattarog‘ini oling';

/// One size line: what it is for, the size, and whether it is between two.
class SizeLine {
  const SizeLine(this.label, this.value, {this.between = false});
  final String label;
  final String value;
  final bool between;
}

/// The lines of a person's sizes, in the order the card shows them.
List<SizeLine> sizeLines(PersonSizes s) => [
  if (s.kids case final k?) SizeLine('Bolalar kiyimi', '${k.height} o‘lcham', between: k.between),
  if (s.tops case final t?)
    SizeLine('Ust kiyim, ko‘ylak', [?t.letter, 'RU ${t.ru}', 'EU ${t.eu}'].join(' · '), between: t.between),
  if (s.bottoms case final b?) SizeLine('Shim, yubka', 'RU ${b.ru}', between: b.between),
  if (s.jeans case final j?) SizeLine('Jinsi', ['W${j.w}', if (j.l case final l?) 'L$l'].join(' ')),
  if (s.shoes case final sh?)
    SizeLine('Oyoq kiyim', 'EU ${uzNumber(sh.eu)} · ${uzNumber(sh.footCm)} sm', between: sh.between),
];

/// The measurements that would add a size the person does not have yet.
List<Measure> missingFor(SizePerson p) {
  final s = p.sizes;
  final m = p.measurements;
  return [
    if (p.body.isChild && s.kids == null) Measure.height,
    if (!p.body.isChild && s.tops == null) Measure.chest,
    if (p.body == SizeBody.woman && s.bottoms == null) Measure.hips,
    if (p.body == SizeBody.man && s.bottoms == null) Measure.waist,
    if (p.body == SizeBody.woman && s.jeans == null && !m.containsKey(Measure.waist)) Measure.waist,
    if (!p.body.isChild && !m.containsKey(Measure.insideLeg)) Measure.insideLeg,
    if (s.shoes == null) Measure.foot,
  ];
}

/// "Who" under the name: the relation and the size system.
String personSubtitle(SizePerson p) => '${p.relation.label}, ${p.body.label.toLowerCase()}';

/// The person's measurements and sizes as one text to paste to a seller.
String passportText(SizePerson p) {
  final measured = [
    for (final m in Measure.values)
      if (p.measurements[m] case final v?) '${m.label.toLowerCase()} ${uzNumber(v)} sm',
  ];
  return [
    '${p.name} (${p.body.label.toLowerCase()})',
    if (measured.isNotEmpty) 'O‘lchamlar: ${measured.join(', ')}',
    for (final line in sizeLines(p.sizes)) '${line.label}: ${line.value}${line.between ? ' ($sizeBetweenNote)' : ''}',
  ].join('\n');
}

/// How to take [m] (the form's "Qanday o‘lchanadi?").
String howToMeasure(Measure m) => switch (m) {
  Measure.height => 'Poyabzalsiz, tovonni devorga tirab turing: boshning tepasidan polgacha.',
  Measure.chest => 'Lenta ko‘krakning eng bo‘rtiq joyidan, qo‘ltiq ostidan, polga parallel o‘tadi.',
  Measure.waist => 'Belning eng ingichka joyidan, kindikdan biroz yuqoridan o‘lchang.',
  Measure.hips => 'Dumbaning eng bo‘rtiq joyidan, oyoqlar jips turganda o‘lchang.',
  Measure.insideLeg => 'Chotdan to‘piqqacha, oyoqning ichki tomoni bo‘ylab.',
  Measure.foot =>
    'Qog‘oz ustida tovonni devorga tirab turing: tovondan eng uzun barmoq uchigacha. '
        'Kechqurun o‘lchang — oyoq kun oxirida biroz kattalashadi.',
};
