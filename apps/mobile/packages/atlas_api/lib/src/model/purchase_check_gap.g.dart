// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_gap.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckGapKindEnum _$purchaseCheckGapKindEnum_missingKind = const PurchaseCheckGapKindEnum._('missingKind');
const PurchaseCheckGapKindEnum _$purchaseCheckGapKindEnum_season = const PurchaseCheckGapKindEnum._('season');
const PurchaseCheckGapKindEnum _$purchaseCheckGapKindEnum_unknownDefaultOpenApi = const PurchaseCheckGapKindEnum._(
  'unknownDefaultOpenApi',
);

PurchaseCheckGapKindEnum _$purchaseCheckGapKindEnumValueOf(String name) {
  switch (name) {
    case 'missingKind':
      return _$purchaseCheckGapKindEnum_missingKind;
    case 'season':
      return _$purchaseCheckGapKindEnum_season;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckGapKindEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckGapKindEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckGapKindEnum> _$purchaseCheckGapKindEnumValues = BuiltSet<PurchaseCheckGapKindEnum>(
  const <PurchaseCheckGapKindEnum>[
    _$purchaseCheckGapKindEnum_missingKind,
    _$purchaseCheckGapKindEnum_season,
    _$purchaseCheckGapKindEnum_unknownDefaultOpenApi,
  ],
);

const PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnum_top = const PurchaseCheckGapKindsEnum._('top');
const PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnum_bottom = const PurchaseCheckGapKindsEnum._('bottom');
const PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnum_shoes = const PurchaseCheckGapKindsEnum._('shoes');
const PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnum_outerwear = const PurchaseCheckGapKindsEnum._('outerwear');
const PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnum_unknownDefaultOpenApi = const PurchaseCheckGapKindsEnum._(
  'unknownDefaultOpenApi',
);

PurchaseCheckGapKindsEnum _$purchaseCheckGapKindsEnumValueOf(String name) {
  switch (name) {
    case 'top':
      return _$purchaseCheckGapKindsEnum_top;
    case 'bottom':
      return _$purchaseCheckGapKindsEnum_bottom;
    case 'shoes':
      return _$purchaseCheckGapKindsEnum_shoes;
    case 'outerwear':
      return _$purchaseCheckGapKindsEnum_outerwear;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckGapKindsEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckGapKindsEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckGapKindsEnum> _$purchaseCheckGapKindsEnumValues = BuiltSet<PurchaseCheckGapKindsEnum>(
  const <PurchaseCheckGapKindsEnum>[
    _$purchaseCheckGapKindsEnum_top,
    _$purchaseCheckGapKindsEnum_bottom,
    _$purchaseCheckGapKindsEnum_shoes,
    _$purchaseCheckGapKindsEnum_outerwear,
    _$purchaseCheckGapKindsEnum_unknownDefaultOpenApi,
  ],
);

Serializer<PurchaseCheckGapKindEnum> _$purchaseCheckGapKindEnumSerializer = _$PurchaseCheckGapKindEnumSerializer();
Serializer<PurchaseCheckGapKindsEnum> _$purchaseCheckGapKindsEnumSerializer = _$PurchaseCheckGapKindsEnumSerializer();

class _$PurchaseCheckGapKindEnumSerializer implements PrimitiveSerializer<PurchaseCheckGapKindEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'missingKind': 'missing_kind',
    'season': 'season',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'missing_kind': 'missingKind',
    'season': 'season',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckGapKindEnum];
  @override
  final String wireName = 'PurchaseCheckGapKindEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckGapKindEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckGapKindEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckGapKindEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckGapKindsEnumSerializer implements PrimitiveSerializer<PurchaseCheckGapKindsEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'outerwear': 'outerwear',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'top': 'top',
    'bottom': 'bottom',
    'shoes': 'shoes',
    'outerwear': 'outerwear',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckGapKindsEnum];
  @override
  final String wireName = 'PurchaseCheckGapKindsEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckGapKindsEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckGapKindsEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckGapKindsEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckGap extends PurchaseCheckGap {
  @override
  final PurchaseCheckGapKindEnum kind;
  @override
  final BuiltList<PurchaseCheckGapKindsEnum> kinds;

  factory _$PurchaseCheckGap([void Function(PurchaseCheckGapBuilder)? updates]) =>
      (PurchaseCheckGapBuilder()..update(updates))._build();

  _$PurchaseCheckGap._({required this.kind, required this.kinds}) : super._();
  @override
  PurchaseCheckGap rebuild(void Function(PurchaseCheckGapBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckGapBuilder toBuilder() => PurchaseCheckGapBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckGap && kind == other.kind && kinds == other.kinds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, kind.hashCode);
    _$hash = $jc(_$hash, kinds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckGap')
          ..add('kind', kind)
          ..add('kinds', kinds))
        .toString();
  }
}

class PurchaseCheckGapBuilder implements Builder<PurchaseCheckGap, PurchaseCheckGapBuilder> {
  _$PurchaseCheckGap? _$v;

  PurchaseCheckGapKindEnum? _kind;
  PurchaseCheckGapKindEnum? get kind => _$this._kind;
  set kind(PurchaseCheckGapKindEnum? kind) => _$this._kind = kind;

  ListBuilder<PurchaseCheckGapKindsEnum>? _kinds;
  ListBuilder<PurchaseCheckGapKindsEnum> get kinds => _$this._kinds ??= ListBuilder<PurchaseCheckGapKindsEnum>();
  set kinds(ListBuilder<PurchaseCheckGapKindsEnum>? kinds) => _$this._kinds = kinds;

  PurchaseCheckGapBuilder() {
    PurchaseCheckGap._defaults(this);
  }

  PurchaseCheckGapBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _kind = $v.kind;
      _kinds = $v.kinds.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckGap other) {
    _$v = other as _$PurchaseCheckGap;
  }

  @override
  void update(void Function(PurchaseCheckGapBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckGap build() => _build();

  _$PurchaseCheckGap _build() {
    _$PurchaseCheckGap _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckGap._(
            kind: BuiltValueNullFieldError.checkNotNull(kind, r'PurchaseCheckGap', 'kind'),
            kinds: kinds.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'kinds';
        kinds.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckGap', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
