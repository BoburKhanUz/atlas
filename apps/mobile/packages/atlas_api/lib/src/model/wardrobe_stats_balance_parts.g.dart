// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_balance_parts.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeStatsBalanceParts extends WardrobeStatsBalanceParts {
  @override
  final int baseColors;
  @override
  final int keyKinds;
  @override
  final int seasons;
  @override
  final int topsAndBottoms;

  factory _$WardrobeStatsBalanceParts([void Function(WardrobeStatsBalancePartsBuilder)? updates]) =>
      (WardrobeStatsBalancePartsBuilder()..update(updates))._build();

  _$WardrobeStatsBalanceParts._({
    required this.baseColors,
    required this.keyKinds,
    required this.seasons,
    required this.topsAndBottoms,
  }) : super._();
  @override
  WardrobeStatsBalanceParts rebuild(void Function(WardrobeStatsBalancePartsBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsBalancePartsBuilder toBuilder() => WardrobeStatsBalancePartsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsBalanceParts &&
        baseColors == other.baseColors &&
        keyKinds == other.keyKinds &&
        seasons == other.seasons &&
        topsAndBottoms == other.topsAndBottoms;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, baseColors.hashCode);
    _$hash = $jc(_$hash, keyKinds.hashCode);
    _$hash = $jc(_$hash, seasons.hashCode);
    _$hash = $jc(_$hash, topsAndBottoms.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsBalanceParts')
          ..add('baseColors', baseColors)
          ..add('keyKinds', keyKinds)
          ..add('seasons', seasons)
          ..add('topsAndBottoms', topsAndBottoms))
        .toString();
  }
}

class WardrobeStatsBalancePartsBuilder implements Builder<WardrobeStatsBalanceParts, WardrobeStatsBalancePartsBuilder> {
  _$WardrobeStatsBalanceParts? _$v;

  int? _baseColors;
  int? get baseColors => _$this._baseColors;
  set baseColors(int? baseColors) => _$this._baseColors = baseColors;

  int? _keyKinds;
  int? get keyKinds => _$this._keyKinds;
  set keyKinds(int? keyKinds) => _$this._keyKinds = keyKinds;

  int? _seasons;
  int? get seasons => _$this._seasons;
  set seasons(int? seasons) => _$this._seasons = seasons;

  int? _topsAndBottoms;
  int? get topsAndBottoms => _$this._topsAndBottoms;
  set topsAndBottoms(int? topsAndBottoms) => _$this._topsAndBottoms = topsAndBottoms;

  WardrobeStatsBalancePartsBuilder() {
    WardrobeStatsBalanceParts._defaults(this);
  }

  WardrobeStatsBalancePartsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _baseColors = $v.baseColors;
      _keyKinds = $v.keyKinds;
      _seasons = $v.seasons;
      _topsAndBottoms = $v.topsAndBottoms;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsBalanceParts other) {
    _$v = other as _$WardrobeStatsBalanceParts;
  }

  @override
  void update(void Function(WardrobeStatsBalancePartsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsBalanceParts build() => _build();

  _$WardrobeStatsBalanceParts _build() {
    final _$result =
        _$v ??
        _$WardrobeStatsBalanceParts._(
          baseColors: BuiltValueNullFieldError.checkNotNull(baseColors, r'WardrobeStatsBalanceParts', 'baseColors'),
          keyKinds: BuiltValueNullFieldError.checkNotNull(keyKinds, r'WardrobeStatsBalanceParts', 'keyKinds'),
          seasons: BuiltValueNullFieldError.checkNotNull(seasons, r'WardrobeStatsBalanceParts', 'seasons'),
          topsAndBottoms: BuiltValueNullFieldError.checkNotNull(
            topsAndBottoms,
            r'WardrobeStatsBalanceParts',
            'topsAndBottoms',
          ),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
