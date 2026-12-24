// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_advice.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_top = const PurchaseCheckAdviceSlotEnum._('top');
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_bottom = const PurchaseCheckAdviceSlotEnum._('bottom');
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_dress = const PurchaseCheckAdviceSlotEnum._('dress');
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_outerwear = const PurchaseCheckAdviceSlotEnum._(
  'outerwear',
);
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_footwear = const PurchaseCheckAdviceSlotEnum._(
  'footwear',
);
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_accessory = const PurchaseCheckAdviceSlotEnum._(
  'accessory',
);
const PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnum_unknownDefaultOpenApi =
    const PurchaseCheckAdviceSlotEnum._('unknownDefaultOpenApi');

PurchaseCheckAdviceSlotEnum _$purchaseCheckAdviceSlotEnumValueOf(String name) {
  switch (name) {
    case 'top':
      return _$purchaseCheckAdviceSlotEnum_top;
    case 'bottom':
      return _$purchaseCheckAdviceSlotEnum_bottom;
    case 'dress':
      return _$purchaseCheckAdviceSlotEnum_dress;
    case 'outerwear':
      return _$purchaseCheckAdviceSlotEnum_outerwear;
    case 'footwear':
      return _$purchaseCheckAdviceSlotEnum_footwear;
    case 'accessory':
      return _$purchaseCheckAdviceSlotEnum_accessory;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckAdviceSlotEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckAdviceSlotEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckAdviceSlotEnum> _$purchaseCheckAdviceSlotEnumValues = BuiltSet<PurchaseCheckAdviceSlotEnum>(
  const <PurchaseCheckAdviceSlotEnum>[
    _$purchaseCheckAdviceSlotEnum_top,
    _$purchaseCheckAdviceSlotEnum_bottom,
    _$purchaseCheckAdviceSlotEnum_dress,
    _$purchaseCheckAdviceSlotEnum_outerwear,
    _$purchaseCheckAdviceSlotEnum_footwear,
    _$purchaseCheckAdviceSlotEnum_accessory,
    _$purchaseCheckAdviceSlotEnum_unknownDefaultOpenApi,
  ],
);

const PurchaseCheckAdviceMissingEnum _$purchaseCheckAdviceMissingEnum_top = const PurchaseCheckAdviceMissingEnum._(
  'top',
);
const PurchaseCheckAdviceMissingEnum _$purchaseCheckAdviceMissingEnum_bottom = const PurchaseCheckAdviceMissingEnum._(
  'bottom',
);
const PurchaseCheckAdviceMissingEnum _$purchaseCheckAdviceMissingEnum_shoes = const PurchaseCheckAdviceMissingEnum._(
  'shoes',
);
const PurchaseCheckAdviceMissingEnum _$purchaseCheckAdviceMissingEnum_unknownDefaultOpenApi =
    const PurchaseCheckAdviceMissingEnum._('unknownDefaultOpenApi');

PurchaseCheckAdviceMissingEnum _$purchaseCheckAdviceMissingEnumValueOf(String name) {
  switch (name) {
    case 'top':
      return _$purchaseCheckAdviceMissingEnum_top;
    case 'bottom':
      return _$purchaseCheckAdviceMissingEnum_bottom;
    case 'shoes':
      return _$purchaseCheckAdviceMissingEnum_shoes;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckAdviceMissingEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckAdviceMissingEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckAdviceMissingEnum> _$purchaseCheckAdviceMissingEnumValues =
    BuiltSet<PurchaseCheckAdviceMissingEnum>(const <PurchaseCheckAdviceMissingEnum>[
      _$purchaseCheckAdviceMissingEnum_top,
      _$purchaseCheckAdviceMissingEnum_bottom,
      _$purchaseCheckAdviceMissingEnum_shoes,
      _$purchaseCheckAdviceMissingEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckAdviceSlotEnum> _$purchaseCheckAdviceSlotEnumSerializer =
    _$PurchaseCheckAdviceSlotEnumSerializer();
Serializer<PurchaseCheckAdviceMissingEnum> _$purchaseCheckAdviceMissingEnumSerializer =
    _$PurchaseCheckAdviceMissingEnumSerializer();

class _$PurchaseCheckAdviceSlotEnumSerializer implements PrimitiveSerializer<PurchaseCheckAdviceSlotEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'top': 'top',
    'bottom': 'bottom',
    'dress': 'dress',
    'outerwear': 'outerwear',
    'footwear': 'footwear',
    'accessory': 'accessory',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'top': 'top',
    'bottom': 'bottom',
    'dress': 'dress',
    'outerwear': 'outerwear',
    'footwear': 'footwear',
    'accessory': 'accessory',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckAdviceSlotEnum];
  @override
  final String wireName = 'PurchaseCheckAdviceSlotEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckAdviceSlotEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckAdviceSlotEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckAdviceSlotEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckAdviceMissingEnumSerializer implements PrimitiveSerializer<PurchaseCheckAdviceMissingEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckAdviceMissingEnum];
  @override
  final String wireName = 'PurchaseCheckAdviceMissingEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckAdviceMissingEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckAdviceMissingEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckAdviceMissingEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckAdvice extends PurchaseCheckAdvice {
  @override
  final PurchaseCheckVerdict verdict;
  @override
  final PurchaseCheckText text;
  @override
  final PurchaseCheckAdviceSlotEnum? slot;
  @override
  final int outfitCount;
  @override
  final bool outfitsCapped;
  @override
  final int outfitCap;
  @override
  final BuiltList<PurchaseCheckOutfit> outfits;
  @override
  final BuiltList<PurchaseCheckOccasion> occasions;
  @override
  final BuiltList<PurchaseCheckAdviceMissingEnum> missing;
  @override
  final BuiltList<PurchaseCheckSimilar> similar;
  @override
  final int sameKind;
  @override
  final PurchaseCheckColorFit colorFit;
  @override
  final PurchaseCheckStyle style;
  @override
  final BuiltList<PurchaseCheckGap> gaps;
  @override
  final PurchaseCheckBalance? balance;

  factory _$PurchaseCheckAdvice([void Function(PurchaseCheckAdviceBuilder)? updates]) =>
      (PurchaseCheckAdviceBuilder()..update(updates))._build();

  _$PurchaseCheckAdvice._({
    required this.verdict,
    required this.text,
    this.slot,
    required this.outfitCount,
    required this.outfitsCapped,
    required this.outfitCap,
    required this.outfits,
    required this.occasions,
    required this.missing,
    required this.similar,
    required this.sameKind,
    required this.colorFit,
    required this.style,
    required this.gaps,
    this.balance,
  }) : super._();
  @override
  PurchaseCheckAdvice rebuild(void Function(PurchaseCheckAdviceBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckAdviceBuilder toBuilder() => PurchaseCheckAdviceBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckAdvice &&
        verdict == other.verdict &&
        text == other.text &&
        slot == other.slot &&
        outfitCount == other.outfitCount &&
        outfitsCapped == other.outfitsCapped &&
        outfitCap == other.outfitCap &&
        outfits == other.outfits &&
        occasions == other.occasions &&
        missing == other.missing &&
        similar == other.similar &&
        sameKind == other.sameKind &&
        colorFit == other.colorFit &&
        style == other.style &&
        gaps == other.gaps &&
        balance == other.balance;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, verdict.hashCode);
    _$hash = $jc(_$hash, text.hashCode);
    _$hash = $jc(_$hash, slot.hashCode);
    _$hash = $jc(_$hash, outfitCount.hashCode);
    _$hash = $jc(_$hash, outfitsCapped.hashCode);
    _$hash = $jc(_$hash, outfitCap.hashCode);
    _$hash = $jc(_$hash, outfits.hashCode);
    _$hash = $jc(_$hash, occasions.hashCode);
    _$hash = $jc(_$hash, missing.hashCode);
    _$hash = $jc(_$hash, similar.hashCode);
    _$hash = $jc(_$hash, sameKind.hashCode);
    _$hash = $jc(_$hash, colorFit.hashCode);
    _$hash = $jc(_$hash, style.hashCode);
    _$hash = $jc(_$hash, gaps.hashCode);
    _$hash = $jc(_$hash, balance.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckAdvice')
          ..add('verdict', verdict)
          ..add('text', text)
          ..add('slot', slot)
          ..add('outfitCount', outfitCount)
          ..add('outfitsCapped', outfitsCapped)
          ..add('outfitCap', outfitCap)
          ..add('outfits', outfits)
          ..add('occasions', occasions)
          ..add('missing', missing)
          ..add('similar', similar)
          ..add('sameKind', sameKind)
          ..add('colorFit', colorFit)
          ..add('style', style)
          ..add('gaps', gaps)
          ..add('balance', balance))
        .toString();
  }
}

class PurchaseCheckAdviceBuilder implements Builder<PurchaseCheckAdvice, PurchaseCheckAdviceBuilder> {
  _$PurchaseCheckAdvice? _$v;

  PurchaseCheckVerdictBuilder? _verdict;
  PurchaseCheckVerdictBuilder get verdict => _$this._verdict ??= PurchaseCheckVerdictBuilder();
  set verdict(PurchaseCheckVerdictBuilder? verdict) => _$this._verdict = verdict;

  PurchaseCheckTextBuilder? _text;
  PurchaseCheckTextBuilder get text => _$this._text ??= PurchaseCheckTextBuilder();
  set text(PurchaseCheckTextBuilder? text) => _$this._text = text;

  PurchaseCheckAdviceSlotEnum? _slot;
  PurchaseCheckAdviceSlotEnum? get slot => _$this._slot;
  set slot(PurchaseCheckAdviceSlotEnum? slot) => _$this._slot = slot;

  int? _outfitCount;
  int? get outfitCount => _$this._outfitCount;
  set outfitCount(int? outfitCount) => _$this._outfitCount = outfitCount;

  bool? _outfitsCapped;
  bool? get outfitsCapped => _$this._outfitsCapped;
  set outfitsCapped(bool? outfitsCapped) => _$this._outfitsCapped = outfitsCapped;

  int? _outfitCap;
  int? get outfitCap => _$this._outfitCap;
  set outfitCap(int? outfitCap) => _$this._outfitCap = outfitCap;

  ListBuilder<PurchaseCheckOutfit>? _outfits;
  ListBuilder<PurchaseCheckOutfit> get outfits => _$this._outfits ??= ListBuilder<PurchaseCheckOutfit>();
  set outfits(ListBuilder<PurchaseCheckOutfit>? outfits) => _$this._outfits = outfits;

  ListBuilder<PurchaseCheckOccasion>? _occasions;
  ListBuilder<PurchaseCheckOccasion> get occasions => _$this._occasions ??= ListBuilder<PurchaseCheckOccasion>();
  set occasions(ListBuilder<PurchaseCheckOccasion>? occasions) => _$this._occasions = occasions;

  ListBuilder<PurchaseCheckAdviceMissingEnum>? _missing;
  ListBuilder<PurchaseCheckAdviceMissingEnum> get missing =>
      _$this._missing ??= ListBuilder<PurchaseCheckAdviceMissingEnum>();
  set missing(ListBuilder<PurchaseCheckAdviceMissingEnum>? missing) => _$this._missing = missing;

  ListBuilder<PurchaseCheckSimilar>? _similar;
  ListBuilder<PurchaseCheckSimilar> get similar => _$this._similar ??= ListBuilder<PurchaseCheckSimilar>();
  set similar(ListBuilder<PurchaseCheckSimilar>? similar) => _$this._similar = similar;

  int? _sameKind;
  int? get sameKind => _$this._sameKind;
  set sameKind(int? sameKind) => _$this._sameKind = sameKind;

  PurchaseCheckColorFitBuilder? _colorFit;
  PurchaseCheckColorFitBuilder get colorFit => _$this._colorFit ??= PurchaseCheckColorFitBuilder();
  set colorFit(PurchaseCheckColorFitBuilder? colorFit) => _$this._colorFit = colorFit;

  PurchaseCheckStyleBuilder? _style;
  PurchaseCheckStyleBuilder get style => _$this._style ??= PurchaseCheckStyleBuilder();
  set style(PurchaseCheckStyleBuilder? style) => _$this._style = style;

  ListBuilder<PurchaseCheckGap>? _gaps;
  ListBuilder<PurchaseCheckGap> get gaps => _$this._gaps ??= ListBuilder<PurchaseCheckGap>();
  set gaps(ListBuilder<PurchaseCheckGap>? gaps) => _$this._gaps = gaps;

  PurchaseCheckBalanceBuilder? _balance;
  PurchaseCheckBalanceBuilder get balance => _$this._balance ??= PurchaseCheckBalanceBuilder();
  set balance(PurchaseCheckBalanceBuilder? balance) => _$this._balance = balance;

  PurchaseCheckAdviceBuilder() {
    PurchaseCheckAdvice._defaults(this);
  }

  PurchaseCheckAdviceBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _verdict = $v.verdict.toBuilder();
      _text = $v.text.toBuilder();
      _slot = $v.slot;
      _outfitCount = $v.outfitCount;
      _outfitsCapped = $v.outfitsCapped;
      _outfitCap = $v.outfitCap;
      _outfits = $v.outfits.toBuilder();
      _occasions = $v.occasions.toBuilder();
      _missing = $v.missing.toBuilder();
      _similar = $v.similar.toBuilder();
      _sameKind = $v.sameKind;
      _colorFit = $v.colorFit.toBuilder();
      _style = $v.style.toBuilder();
      _gaps = $v.gaps.toBuilder();
      _balance = $v.balance?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckAdvice other) {
    _$v = other as _$PurchaseCheckAdvice;
  }

  @override
  void update(void Function(PurchaseCheckAdviceBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckAdvice build() => _build();

  _$PurchaseCheckAdvice _build() {
    _$PurchaseCheckAdvice _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckAdvice._(
            verdict: verdict.build(),
            text: text.build(),
            slot: slot,
            outfitCount: BuiltValueNullFieldError.checkNotNull(outfitCount, r'PurchaseCheckAdvice', 'outfitCount'),
            outfitsCapped: BuiltValueNullFieldError.checkNotNull(
              outfitsCapped,
              r'PurchaseCheckAdvice',
              'outfitsCapped',
            ),
            outfitCap: BuiltValueNullFieldError.checkNotNull(outfitCap, r'PurchaseCheckAdvice', 'outfitCap'),
            outfits: outfits.build(),
            occasions: occasions.build(),
            missing: missing.build(),
            similar: similar.build(),
            sameKind: BuiltValueNullFieldError.checkNotNull(sameKind, r'PurchaseCheckAdvice', 'sameKind'),
            colorFit: colorFit.build(),
            style: style.build(),
            gaps: gaps.build(),
            balance: _balance?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'verdict';
        verdict.build();
        _$failedField = 'text';
        text.build();

        _$failedField = 'outfits';
        outfits.build();
        _$failedField = 'occasions';
        occasions.build();
        _$failedField = 'missing';
        missing.build();
        _$failedField = 'similar';
        similar.build();

        _$failedField = 'colorFit';
        colorFit.build();
        _$failedField = 'style';
        style.build();
        _$failedField = 'gaps';
        gaps.build();
        _$failedField = 'balance';
        _balance?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckAdvice', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
