import 'package:flutter/foundation.dart';

/// The size passport (docs/plan/BA1.md): the user's own measurements and
/// the sizes the server works out from them. One passport per account.

/// The size system: women's or men's sizes.
enum SizeBody {
  woman('woman', 'Ayol'),
  man('man', 'Erkak');

  const SizeBody(this.wire, this.label);
  final String wire;
  final String label;

  static SizeBody? of(String wire) => values.where((b) => b.wire == wire).firstOrNull;
}

/// A body measurement and its accepted range (the server's).
enum Measure {
  height('heightCm', 'Bo‘y', 100, 230),
  chest('chestCm', 'Ko‘krak aylanasi', 60, 180),
  waist('waistCm', 'Bel aylanasi', 45, 180),
  hips('hipsCm', 'Son (bo‘ksa) aylanasi', 60, 190),
  insideLeg('insideLegCm', 'Oyoq ichki uzunligi', 50, 110),
  foot('footCm', 'Oyoq kafti uzunligi', 15, 35, tenths: true);

  const Measure(this.wire, this.label, this.min, this.max, {this.tenths = false});
  final String wire;
  final String label;
  final num min;
  final num max;

  /// Written with at most one decimal (the foot); the rest are whole cm.
  final bool tenths;
}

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

/// The sizes the measurements give; each null when its measurement is
/// missing.
@immutable
class PassportSizes {
  const PassportSizes({this.tops, this.bottoms, this.jeans, this.shoes});
  final SizeTop? tops;
  final SizeBottom? bottoms;
  final SizeJeans? jeans;
  final SizeShoes? shoes;
}

@immutable
class SizePassport {
  const SizePassport({required this.body, required this.measurements, required this.sizes});

  final SizeBody body;

  /// Whole centimetres, the foot with one decimal; a missing one is unknown.
  final Map<Measure, num> measurements;
  final PassportSizes sizes;
}

/// What is wrong with a measurement as typed.
enum DraftProblem { notANumber, outOfRange, tooManyDecimals }

/// The passport being filled in: the body and the texts as typed.
@immutable
class SizeDraft {
  const SizeDraft({this.body, this.texts = const {}});

  /// The draft of a saved passport, or an empty one when there is none.
  factory SizeDraft.of(SizePassport? p) => p == null
      ? const SizeDraft()
      : SizeDraft(body: p.body, texts: {for (final e in p.measurements.entries) e.key: uzNumber(e.value)});

  final SizeBody? body;
  final Map<Measure, String> texts;

  SizeDraft withBody(SizeBody body) => SizeDraft(body: body, texts: texts);

  SizeDraft withText(Measure m, String text) => SizeDraft(body: body, texts: Map.unmodifiable({...texts, m: text}));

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

  /// Ready to send: a body and no wrong measurement.
  bool get isValid => body != null && Measure.values.every((m) => problemOf(m) == null);

  /// Every measurement as it is sent: the value, or null for an empty one.
  Map<Measure, num?> get values => {
    for (final m in Measure.values) m: (texts[m] ?? '').trim().isNotEmpty ? _value(m, _parse(texts[m]!.trim())!) : null,
  };

  static num _value(Measure m, double v) => m.tenths ? (v * 10).roundToDouble() / 10 : v.round();

  /// A comma or a dot as the decimal mark ("24,5" and "24.5").
  static double? _parse(String raw) => double.tryParse(raw.replaceAll(',', '.'));
}
