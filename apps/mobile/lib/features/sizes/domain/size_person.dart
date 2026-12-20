import 'package:flutter/foundation.dart';

/// The size passport (docs/plan/BA1.md): the people whose sizes the user
/// keeps and the sizes the server works out from their measurements.

/// Who the person is to the user. At most one [self] per passport.
enum SizeRelation {
  self('self', 'Men'),
  spouse('spouse', 'Turmush o‘rtog‘im'),
  child('child', 'Farzandim'),
  parent('parent', 'Ota-onam'),
  other('other', 'Boshqa');

  const SizeRelation(this.wire, this.label);
  final String wire;
  final String label;

  static SizeRelation? of(String wire) => values.where((r) => r.wire == wire).firstOrNull;
}

/// The size system: adult women's or men's sizes, or children's height sizes.
enum SizeBody {
  woman('woman', 'Ayol'),
  man('man', 'Erkak'),
  girl('girl', 'Qiz bola'),
  boy('boy', 'O‘g‘il bola');

  const SizeBody(this.wire, this.label);
  final String wire;
  final String label;

  bool get isChild => this == girl || this == boy;

  static SizeBody? of(String wire) => values.where((b) => b.wire == wire).firstOrNull;
}

/// A body measurement, its accepted range (the server's) and whether a
/// child's sizes use it.
enum Measure {
  height('heightCm', 'Bo‘y', 45, 230, forChild: true),
  chest('chestCm', 'Ko‘krak aylanasi', 40, 180),
  waist('waistCm', 'Bel aylanasi', 35, 180),
  hips('hipsCm', 'Son (bo‘ksa) aylanasi', 40, 190),
  insideLeg('insideLegCm', 'Oyoq ichki uzunligi', 20, 110),
  foot('footCm', 'Oyoq kafti uzunligi', 8, 35, forChild: true, tenths: true);

  const Measure(this.wire, this.label, this.min, this.max, {this.forChild = false, this.tenths = false});
  final String wire;
  final String label;
  final num min;
  final num max;
  final bool forChild;

  /// Written with at most one decimal (the foot); the rest are whole cm.
  final bool tenths;

  /// The measurements a person of [body] fills in: a child only the height
  /// and the foot.
  static List<Measure> of(SizeBody body) => body.isChild ? values.where((m) => m.forChild).toList() : values;
}

/// The most people one passport holds (the server refuses a ninth).
const sizePassportMax = 8;

/// The longest name.
const sizeNameMax = 40;

/// A number as Uzbek writes it: a decimal comma, no ",0".
String uzNumber(num v) => v == v.roundToDouble() ? v.round().toString() : v.toString().replaceAll('.', ',');

@immutable
class SizeTop {
  const SizeTop({required this.letter, required this.ru, required this.eu, required this.between});
  final String? letter;
  final int ru;
  final int eu;
  final bool between;
}

@immutable
class SizeBottom {
  const SizeBottom({required this.ru, required this.between});
  final int ru;
  final bool between;
}

@immutable
class SizeJeans {
  const SizeJeans({required this.w, required this.l});
  final int w;
  final int? l;
}

@immutable
class SizeShoes {
  const SizeShoes({required this.eu, required this.footCm, required this.between});
  final double eu;
  final double footCm;
  final bool between;
}

@immutable
class SizeKids {
  const SizeKids({required this.height, required this.between});
  final int height;
  final bool between;
}

/// The sizes the measurements give; each null when its measurement is
/// missing or the body does not use it.
@immutable
class PersonSizes {
  const PersonSizes({this.tops, this.bottoms, this.jeans, this.shoes, this.kids});
  final SizeTop? tops;
  final SizeBottom? bottoms;
  final SizeJeans? jeans;
  final SizeShoes? shoes;
  final SizeKids? kids;
}

@immutable
class SizePerson {
  const SizePerson({
    required this.id,
    required this.name,
    required this.relation,
    required this.body,
    required this.measurements,
    required this.sizes,
  });

  final String id;
  final String name;
  final SizeRelation relation;
  final SizeBody body;

  /// Whole centimetres, the foot with one decimal; a missing one is unknown.
  final Map<Measure, num> measurements;
  final PersonSizes sizes;
}

/// What is wrong with a draft, per field.
enum DraftProblem { nameEmpty, nameTooLong, notANumber, outOfRange, tooManyDecimals }

/// A person being added or changed: the texts as typed.
@immutable
class SizeDraft {
  const SizeDraft({this.name = '', this.relation, this.body, this.texts = const {}});

  factory SizeDraft.of(SizePerson p) => SizeDraft(
    name: p.name,
    relation: p.relation,
    body: p.body,
    texts: {for (final e in p.measurements.entries) e.key: uzNumber(e.value)},
  );

  final String name;
  final SizeRelation? relation;
  final SizeBody? body;
  final Map<Measure, String> texts;

  SizeDraft copyWith({String? name, SizeRelation? relation, SizeBody? body}) =>
      SizeDraft(name: name ?? this.name, relation: relation ?? this.relation, body: body ?? this.body, texts: texts);

  SizeDraft withText(Measure m, String text) =>
      SizeDraft(name: name, relation: relation, body: body, texts: Map.unmodifiable({...texts, m: text}));

  /// The measurements the draft's body fills in.
  List<Measure> get shown => Measure.of(body ?? SizeBody.woman);

  DraftProblem? get nameProblem {
    final n = name.trim();
    if (n.isEmpty) return DraftProblem.nameEmpty;
    // UTF-16 units, as the server counts the name (an emoji is two).
    if (n.length > sizeNameMax) return DraftProblem.nameTooLong;
    return null;
  }

  /// The problem of [m]'s text; an empty text is fine (unknown).
  DraftProblem? problemOf(Measure m) {
    final raw = (texts[m] ?? '').trim();
    if (raw.isEmpty) return null;
    final v = _parse(raw);
    if (v == null) return DraftProblem.notANumber;
    if (v < m.min || v > m.max) return DraftProblem.outOfRange;
    final scaled = v * (m.tenths ? 10 : 1);
    if ((scaled - scaled.roundToDouble()).abs() > 1e-6) return DraftProblem.tooManyDecimals;
    return null;
  }

  /// Ready to send: a name, a relation, a body and no wrong measurement.
  bool get isValid =>
      nameProblem == null && relation != null && body != null && shown.every((m) => problemOf(m) == null);

  /// Every measurement as it is sent: the value, or null for an empty or a
  /// hidden one (a child keeps no adult measurement).
  Map<Measure, num?> get values => {
    for (final m in Measure.values)
      m: shown.contains(m) && (texts[m] ?? '').trim().isNotEmpty ? _value(m, _parse(texts[m]!.trim())!) : null,
  };

  static num _value(Measure m, double v) => m.tenths ? (v * 10).roundToDouble() / 10 : v.round();

  /// A comma or a dot as the decimal mark ("24,5" and "24.5").
  static double? _parse(String raw) => double.tryParse(raw.replaceAll(',', '.'));
}
