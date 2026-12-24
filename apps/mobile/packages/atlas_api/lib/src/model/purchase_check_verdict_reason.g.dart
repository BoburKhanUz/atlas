// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_verdict_reason.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_nearDuplicate =
    const PurchaseCheckVerdictReasonCodeEnum._('nearDuplicate');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_manyOutfits =
    const PurchaseCheckVerdictReasonCodeEnum._('manyOutfits');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_fillsGap =
    const PurchaseCheckVerdictReasonCodeEnum._('fillsGap');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_missingPieces =
    const PurchaseCheckVerdictReasonCodeEnum._('missingPieces');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_noOutfits =
    const PurchaseCheckVerdictReasonCodeEnum._('noOutfits');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_fewOutfits =
    const PurchaseCheckVerdictReasonCodeEnum._('fewOutfits');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_colorCaution =
    const PurchaseCheckVerdictReasonCodeEnum._('colorCaution');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_dislikedColor =
    const PurchaseCheckVerdictReasonCodeEnum._('dislikedColor');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_dislikedStyle =
    const PurchaseCheckVerdictReasonCodeEnum._('dislikedStyle');
const PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnum_unknownDefaultOpenApi =
    const PurchaseCheckVerdictReasonCodeEnum._('unknownDefaultOpenApi');

PurchaseCheckVerdictReasonCodeEnum _$purchaseCheckVerdictReasonCodeEnumValueOf(String name) {
  switch (name) {
    case 'nearDuplicate':
      return _$purchaseCheckVerdictReasonCodeEnum_nearDuplicate;
    case 'manyOutfits':
      return _$purchaseCheckVerdictReasonCodeEnum_manyOutfits;
    case 'fillsGap':
      return _$purchaseCheckVerdictReasonCodeEnum_fillsGap;
    case 'missingPieces':
      return _$purchaseCheckVerdictReasonCodeEnum_missingPieces;
    case 'noOutfits':
      return _$purchaseCheckVerdictReasonCodeEnum_noOutfits;
    case 'fewOutfits':
      return _$purchaseCheckVerdictReasonCodeEnum_fewOutfits;
    case 'colorCaution':
      return _$purchaseCheckVerdictReasonCodeEnum_colorCaution;
    case 'dislikedColor':
      return _$purchaseCheckVerdictReasonCodeEnum_dislikedColor;
    case 'dislikedStyle':
      return _$purchaseCheckVerdictReasonCodeEnum_dislikedStyle;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckVerdictReasonCodeEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckVerdictReasonCodeEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckVerdictReasonCodeEnum> _$purchaseCheckVerdictReasonCodeEnumValues =
    BuiltSet<PurchaseCheckVerdictReasonCodeEnum>(const <PurchaseCheckVerdictReasonCodeEnum>[
      _$purchaseCheckVerdictReasonCodeEnum_nearDuplicate,
      _$purchaseCheckVerdictReasonCodeEnum_manyOutfits,
      _$purchaseCheckVerdictReasonCodeEnum_fillsGap,
      _$purchaseCheckVerdictReasonCodeEnum_missingPieces,
      _$purchaseCheckVerdictReasonCodeEnum_noOutfits,
      _$purchaseCheckVerdictReasonCodeEnum_fewOutfits,
      _$purchaseCheckVerdictReasonCodeEnum_colorCaution,
      _$purchaseCheckVerdictReasonCodeEnum_dislikedColor,
      _$purchaseCheckVerdictReasonCodeEnum_dislikedStyle,
      _$purchaseCheckVerdictReasonCodeEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckVerdictReasonCodeEnum> _$purchaseCheckVerdictReasonCodeEnumSerializer =
    _$PurchaseCheckVerdictReasonCodeEnumSerializer();

class _$PurchaseCheckVerdictReasonCodeEnumSerializer
    implements PrimitiveSerializer<PurchaseCheckVerdictReasonCodeEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'nearDuplicate': 'near_duplicate',
    'manyOutfits': 'many_outfits',
    'fillsGap': 'fills_gap',
    'missingPieces': 'missing_pieces',
    'noOutfits': 'no_outfits',
    'fewOutfits': 'few_outfits',
    'colorCaution': 'color_caution',
    'dislikedColor': 'disliked_color',
    'dislikedStyle': 'disliked_style',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'near_duplicate': 'nearDuplicate',
    'many_outfits': 'manyOutfits',
    'fills_gap': 'fillsGap',
    'missing_pieces': 'missingPieces',
    'no_outfits': 'noOutfits',
    'few_outfits': 'fewOutfits',
    'color_caution': 'colorCaution',
    'disliked_color': 'dislikedColor',
    'disliked_style': 'dislikedStyle',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckVerdictReasonCodeEnum];
  @override
  final String wireName = 'PurchaseCheckVerdictReasonCodeEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckVerdictReasonCodeEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckVerdictReasonCodeEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckVerdictReasonCodeEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckVerdictReason extends PurchaseCheckVerdictReason {
  @override
  final PurchaseCheckVerdictReasonCodeEnum code;
  @override
  final String label;

  factory _$PurchaseCheckVerdictReason([void Function(PurchaseCheckVerdictReasonBuilder)? updates]) =>
      (PurchaseCheckVerdictReasonBuilder()..update(updates))._build();

  _$PurchaseCheckVerdictReason._({required this.code, required this.label}) : super._();
  @override
  PurchaseCheckVerdictReason rebuild(void Function(PurchaseCheckVerdictReasonBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckVerdictReasonBuilder toBuilder() => PurchaseCheckVerdictReasonBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckVerdictReason && code == other.code && label == other.label;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, label.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckVerdictReason')
          ..add('code', code)
          ..add('label', label))
        .toString();
  }
}

class PurchaseCheckVerdictReasonBuilder
    implements Builder<PurchaseCheckVerdictReason, PurchaseCheckVerdictReasonBuilder> {
  _$PurchaseCheckVerdictReason? _$v;

  PurchaseCheckVerdictReasonCodeEnum? _code;
  PurchaseCheckVerdictReasonCodeEnum? get code => _$this._code;
  set code(PurchaseCheckVerdictReasonCodeEnum? code) => _$this._code = code;

  String? _label;
  String? get label => _$this._label;
  set label(String? label) => _$this._label = label;

  PurchaseCheckVerdictReasonBuilder() {
    PurchaseCheckVerdictReason._defaults(this);
  }

  PurchaseCheckVerdictReasonBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _code = $v.code;
      _label = $v.label;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckVerdictReason other) {
    _$v = other as _$PurchaseCheckVerdictReason;
  }

  @override
  void update(void Function(PurchaseCheckVerdictReasonBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckVerdictReason build() => _build();

  _$PurchaseCheckVerdictReason _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckVerdictReason._(
          code: BuiltValueNullFieldError.checkNotNull(code, r'PurchaseCheckVerdictReason', 'code'),
          label: BuiltValueNullFieldError.checkNotNull(label, r'PurchaseCheckVerdictReason', 'label'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
