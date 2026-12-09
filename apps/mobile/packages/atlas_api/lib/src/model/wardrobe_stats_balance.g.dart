// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_balance.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnum_excellent = const WardrobeStatsBalanceLevelEnum._(
  'excellent',
);
const WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnum_good = const WardrobeStatsBalanceLevelEnum._(
  'good',
);
const WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnum_fair = const WardrobeStatsBalanceLevelEnum._(
  'fair',
);
const WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnum_low = const WardrobeStatsBalanceLevelEnum._('low');
const WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnum_unknownDefaultOpenApi =
    const WardrobeStatsBalanceLevelEnum._('unknownDefaultOpenApi');

WardrobeStatsBalanceLevelEnum _$wardrobeStatsBalanceLevelEnumValueOf(String name) {
  switch (name) {
    case 'excellent':
      return _$wardrobeStatsBalanceLevelEnum_excellent;
    case 'good':
      return _$wardrobeStatsBalanceLevelEnum_good;
    case 'fair':
      return _$wardrobeStatsBalanceLevelEnum_fair;
    case 'low':
      return _$wardrobeStatsBalanceLevelEnum_low;
    case 'unknownDefaultOpenApi':
      return _$wardrobeStatsBalanceLevelEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeStatsBalanceLevelEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeStatsBalanceLevelEnum> _$wardrobeStatsBalanceLevelEnumValues =
    BuiltSet<WardrobeStatsBalanceLevelEnum>(const <WardrobeStatsBalanceLevelEnum>[
      _$wardrobeStatsBalanceLevelEnum_excellent,
      _$wardrobeStatsBalanceLevelEnum_good,
      _$wardrobeStatsBalanceLevelEnum_fair,
      _$wardrobeStatsBalanceLevelEnum_low,
      _$wardrobeStatsBalanceLevelEnum_unknownDefaultOpenApi,
    ]);

Serializer<WardrobeStatsBalanceLevelEnum> _$wardrobeStatsBalanceLevelEnumSerializer =
    _$WardrobeStatsBalanceLevelEnumSerializer();

class _$WardrobeStatsBalanceLevelEnumSerializer implements PrimitiveSerializer<WardrobeStatsBalanceLevelEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'excellent': 'excellent',
    'good': 'good',
    'fair': 'fair',
    'low': 'low',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'excellent': 'excellent',
    'good': 'good',
    'fair': 'fair',
    'low': 'low',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeStatsBalanceLevelEnum];
  @override
  final String wireName = 'WardrobeStatsBalanceLevelEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsBalanceLevelEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeStatsBalanceLevelEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeStatsBalanceLevelEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeStatsBalance extends WardrobeStatsBalance {
  @override
  final WardrobeStatsBalanceLevelEnum level;
  @override
  final WardrobeStatsBalanceParts parts;
  @override
  final int score;
  @override
  final BuiltList<WardrobeStatsTip> tips;

  factory _$WardrobeStatsBalance([void Function(WardrobeStatsBalanceBuilder)? updates]) =>
      (WardrobeStatsBalanceBuilder()..update(updates))._build();

  _$WardrobeStatsBalance._({required this.level, required this.parts, required this.score, required this.tips})
    : super._();
  @override
  WardrobeStatsBalance rebuild(void Function(WardrobeStatsBalanceBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsBalanceBuilder toBuilder() => WardrobeStatsBalanceBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsBalance &&
        level == other.level &&
        parts == other.parts &&
        score == other.score &&
        tips == other.tips;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, level.hashCode);
    _$hash = $jc(_$hash, parts.hashCode);
    _$hash = $jc(_$hash, score.hashCode);
    _$hash = $jc(_$hash, tips.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsBalance')
          ..add('level', level)
          ..add('parts', parts)
          ..add('score', score)
          ..add('tips', tips))
        .toString();
  }
}

class WardrobeStatsBalanceBuilder implements Builder<WardrobeStatsBalance, WardrobeStatsBalanceBuilder> {
  _$WardrobeStatsBalance? _$v;

  WardrobeStatsBalanceLevelEnum? _level;
  WardrobeStatsBalanceLevelEnum? get level => _$this._level;
  set level(WardrobeStatsBalanceLevelEnum? level) => _$this._level = level;

  WardrobeStatsBalancePartsBuilder? _parts;
  WardrobeStatsBalancePartsBuilder get parts => _$this._parts ??= WardrobeStatsBalancePartsBuilder();
  set parts(WardrobeStatsBalancePartsBuilder? parts) => _$this._parts = parts;

  int? _score;
  int? get score => _$this._score;
  set score(int? score) => _$this._score = score;

  ListBuilder<WardrobeStatsTip>? _tips;
  ListBuilder<WardrobeStatsTip> get tips => _$this._tips ??= ListBuilder<WardrobeStatsTip>();
  set tips(ListBuilder<WardrobeStatsTip>? tips) => _$this._tips = tips;

  WardrobeStatsBalanceBuilder() {
    WardrobeStatsBalance._defaults(this);
  }

  WardrobeStatsBalanceBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _level = $v.level;
      _parts = $v.parts.toBuilder();
      _score = $v.score;
      _tips = $v.tips.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsBalance other) {
    _$v = other as _$WardrobeStatsBalance;
  }

  @override
  void update(void Function(WardrobeStatsBalanceBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsBalance build() => _build();

  _$WardrobeStatsBalance _build() {
    _$WardrobeStatsBalance _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeStatsBalance._(
            level: BuiltValueNullFieldError.checkNotNull(level, r'WardrobeStatsBalance', 'level'),
            parts: parts.build(),
            score: BuiltValueNullFieldError.checkNotNull(score, r'WardrobeStatsBalance', 'score'),
            tips: tips.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'parts';
        parts.build();

        _$failedField = 'tips';
        tips.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeStatsBalance', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
