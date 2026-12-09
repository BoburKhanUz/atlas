// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_season.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnum_spring = const WardrobeStatsSeasonCurrentEnum._(
  'spring',
);
const WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnum_summer = const WardrobeStatsSeasonCurrentEnum._(
  'summer',
);
const WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnum_autumn = const WardrobeStatsSeasonCurrentEnum._(
  'autumn',
);
const WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnum_winter = const WardrobeStatsSeasonCurrentEnum._(
  'winter',
);
const WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnum_unknownDefaultOpenApi =
    const WardrobeStatsSeasonCurrentEnum._('unknownDefaultOpenApi');

WardrobeStatsSeasonCurrentEnum _$wardrobeStatsSeasonCurrentEnumValueOf(String name) {
  switch (name) {
    case 'spring':
      return _$wardrobeStatsSeasonCurrentEnum_spring;
    case 'summer':
      return _$wardrobeStatsSeasonCurrentEnum_summer;
    case 'autumn':
      return _$wardrobeStatsSeasonCurrentEnum_autumn;
    case 'winter':
      return _$wardrobeStatsSeasonCurrentEnum_winter;
    case 'unknownDefaultOpenApi':
      return _$wardrobeStatsSeasonCurrentEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeStatsSeasonCurrentEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeStatsSeasonCurrentEnum> _$wardrobeStatsSeasonCurrentEnumValues =
    BuiltSet<WardrobeStatsSeasonCurrentEnum>(const <WardrobeStatsSeasonCurrentEnum>[
      _$wardrobeStatsSeasonCurrentEnum_spring,
      _$wardrobeStatsSeasonCurrentEnum_summer,
      _$wardrobeStatsSeasonCurrentEnum_autumn,
      _$wardrobeStatsSeasonCurrentEnum_winter,
      _$wardrobeStatsSeasonCurrentEnum_unknownDefaultOpenApi,
    ]);

Serializer<WardrobeStatsSeasonCurrentEnum> _$wardrobeStatsSeasonCurrentEnumSerializer =
    _$WardrobeStatsSeasonCurrentEnumSerializer();

class _$WardrobeStatsSeasonCurrentEnumSerializer implements PrimitiveSerializer<WardrobeStatsSeasonCurrentEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'spring': 'spring',
    'summer': 'summer',
    'autumn': 'autumn',
    'winter': 'winter',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'spring': 'spring',
    'summer': 'summer',
    'autumn': 'autumn',
    'winter': 'winter',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeStatsSeasonCurrentEnum];
  @override
  final String wireName = 'WardrobeStatsSeasonCurrentEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsSeasonCurrentEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeStatsSeasonCurrentEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeStatsSeasonCurrentEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeStatsSeason extends WardrobeStatsSeason {
  @override
  final WardrobeStatsSeasonCurrentEnum current;
  @override
  final int fittingItems;
  @override
  final BuiltList<WardrobeStatsKind> missing;

  factory _$WardrobeStatsSeason([void Function(WardrobeStatsSeasonBuilder)? updates]) =>
      (WardrobeStatsSeasonBuilder()..update(updates))._build();

  _$WardrobeStatsSeason._({required this.current, required this.fittingItems, required this.missing}) : super._();
  @override
  WardrobeStatsSeason rebuild(void Function(WardrobeStatsSeasonBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsSeasonBuilder toBuilder() => WardrobeStatsSeasonBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsSeason &&
        current == other.current &&
        fittingItems == other.fittingItems &&
        missing == other.missing;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, current.hashCode);
    _$hash = $jc(_$hash, fittingItems.hashCode);
    _$hash = $jc(_$hash, missing.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsSeason')
          ..add('current', current)
          ..add('fittingItems', fittingItems)
          ..add('missing', missing))
        .toString();
  }
}

class WardrobeStatsSeasonBuilder implements Builder<WardrobeStatsSeason, WardrobeStatsSeasonBuilder> {
  _$WardrobeStatsSeason? _$v;

  WardrobeStatsSeasonCurrentEnum? _current;
  WardrobeStatsSeasonCurrentEnum? get current => _$this._current;
  set current(WardrobeStatsSeasonCurrentEnum? current) => _$this._current = current;

  int? _fittingItems;
  int? get fittingItems => _$this._fittingItems;
  set fittingItems(int? fittingItems) => _$this._fittingItems = fittingItems;

  ListBuilder<WardrobeStatsKind>? _missing;
  ListBuilder<WardrobeStatsKind> get missing => _$this._missing ??= ListBuilder<WardrobeStatsKind>();
  set missing(ListBuilder<WardrobeStatsKind>? missing) => _$this._missing = missing;

  WardrobeStatsSeasonBuilder() {
    WardrobeStatsSeason._defaults(this);
  }

  WardrobeStatsSeasonBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _current = $v.current;
      _fittingItems = $v.fittingItems;
      _missing = $v.missing.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsSeason other) {
    _$v = other as _$WardrobeStatsSeason;
  }

  @override
  void update(void Function(WardrobeStatsSeasonBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsSeason build() => _build();

  _$WardrobeStatsSeason _build() {
    _$WardrobeStatsSeason _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeStatsSeason._(
            current: BuiltValueNullFieldError.checkNotNull(current, r'WardrobeStatsSeason', 'current'),
            fittingItems: BuiltValueNullFieldError.checkNotNull(fittingItems, r'WardrobeStatsSeason', 'fittingItems'),
            missing: missing.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'missing';
        missing.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeStatsSeason', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
