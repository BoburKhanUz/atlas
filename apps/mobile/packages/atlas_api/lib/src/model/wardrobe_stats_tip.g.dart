// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_tip.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_addKind = const WardrobeStatsTipCodeEnum._('addKind');
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_seasonGap = const WardrobeStatsTipCodeEnum._('seasonGap');
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_fewBaseColors = const WardrobeStatsTipCodeEnum._(
  'fewBaseColors',
);
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_manyBaseColors = const WardrobeStatsTipCodeEnum._(
  'manyBaseColors',
);
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_manyTops = const WardrobeStatsTipCodeEnum._('manyTops');
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_manyBottoms = const WardrobeStatsTipCodeEnum._('manyBottoms');
const WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnum_unknownDefaultOpenApi = const WardrobeStatsTipCodeEnum._(
  'unknownDefaultOpenApi',
);

WardrobeStatsTipCodeEnum _$wardrobeStatsTipCodeEnumValueOf(String name) {
  switch (name) {
    case 'addKind':
      return _$wardrobeStatsTipCodeEnum_addKind;
    case 'seasonGap':
      return _$wardrobeStatsTipCodeEnum_seasonGap;
    case 'fewBaseColors':
      return _$wardrobeStatsTipCodeEnum_fewBaseColors;
    case 'manyBaseColors':
      return _$wardrobeStatsTipCodeEnum_manyBaseColors;
    case 'manyTops':
      return _$wardrobeStatsTipCodeEnum_manyTops;
    case 'manyBottoms':
      return _$wardrobeStatsTipCodeEnum_manyBottoms;
    case 'unknownDefaultOpenApi':
      return _$wardrobeStatsTipCodeEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeStatsTipCodeEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeStatsTipCodeEnum> _$wardrobeStatsTipCodeEnumValues = BuiltSet<WardrobeStatsTipCodeEnum>(
  const <WardrobeStatsTipCodeEnum>[
    _$wardrobeStatsTipCodeEnum_addKind,
    _$wardrobeStatsTipCodeEnum_seasonGap,
    _$wardrobeStatsTipCodeEnum_fewBaseColors,
    _$wardrobeStatsTipCodeEnum_manyBaseColors,
    _$wardrobeStatsTipCodeEnum_manyTops,
    _$wardrobeStatsTipCodeEnum_manyBottoms,
    _$wardrobeStatsTipCodeEnum_unknownDefaultOpenApi,
  ],
);

Serializer<WardrobeStatsTipCodeEnum> _$wardrobeStatsTipCodeEnumSerializer = _$WardrobeStatsTipCodeEnumSerializer();

class _$WardrobeStatsTipCodeEnumSerializer implements PrimitiveSerializer<WardrobeStatsTipCodeEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'addKind': 'add_kind',
    'seasonGap': 'season_gap',
    'fewBaseColors': 'few_base_colors',
    'manyBaseColors': 'many_base_colors',
    'manyTops': 'many_tops',
    'manyBottoms': 'many_bottoms',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'add_kind': 'addKind',
    'season_gap': 'seasonGap',
    'few_base_colors': 'fewBaseColors',
    'many_base_colors': 'manyBaseColors',
    'many_tops': 'manyTops',
    'many_bottoms': 'manyBottoms',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeStatsTipCodeEnum];
  @override
  final String wireName = 'WardrobeStatsTipCodeEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsTipCodeEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeStatsTipCodeEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeStatsTipCodeEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeStatsTip extends WardrobeStatsTip {
  @override
  final WardrobeStatsTipCodeEnum code;
  @override
  final BuiltList<WardrobeStatsKind> kinds;

  factory _$WardrobeStatsTip([void Function(WardrobeStatsTipBuilder)? updates]) =>
      (WardrobeStatsTipBuilder()..update(updates))._build();

  _$WardrobeStatsTip._({required this.code, required this.kinds}) : super._();
  @override
  WardrobeStatsTip rebuild(void Function(WardrobeStatsTipBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsTipBuilder toBuilder() => WardrobeStatsTipBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsTip && code == other.code && kinds == other.kinds;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, kinds.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsTip')
          ..add('code', code)
          ..add('kinds', kinds))
        .toString();
  }
}

class WardrobeStatsTipBuilder implements Builder<WardrobeStatsTip, WardrobeStatsTipBuilder> {
  _$WardrobeStatsTip? _$v;

  WardrobeStatsTipCodeEnum? _code;
  WardrobeStatsTipCodeEnum? get code => _$this._code;
  set code(WardrobeStatsTipCodeEnum? code) => _$this._code = code;

  ListBuilder<WardrobeStatsKind>? _kinds;
  ListBuilder<WardrobeStatsKind> get kinds => _$this._kinds ??= ListBuilder<WardrobeStatsKind>();
  set kinds(ListBuilder<WardrobeStatsKind>? kinds) => _$this._kinds = kinds;

  WardrobeStatsTipBuilder() {
    WardrobeStatsTip._defaults(this);
  }

  WardrobeStatsTipBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _code = $v.code;
      _kinds = $v.kinds.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsTip other) {
    _$v = other as _$WardrobeStatsTip;
  }

  @override
  void update(void Function(WardrobeStatsTipBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsTip build() => _build();

  _$WardrobeStatsTip _build() {
    _$WardrobeStatsTip _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeStatsTip._(
            code: BuiltValueNullFieldError.checkNotNull(code, r'WardrobeStatsTip', 'code'),
            kinds: kinds.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'kinds';
        kinds.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeStatsTip', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
