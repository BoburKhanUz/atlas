// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeStats extends WardrobeStats {
  @override
  final WardrobeStatsBalance? balance;
  @override
  final int balanceMinItems;
  @override
  final BuiltList<WardrobeStatsCategory> categories;
  @override
  final BuiltList<WardrobeStatsColor> colors;
  @override
  final int itemCount;
  @override
  final int savedOutfitCount;
  @override
  final WardrobeStatsSeason season;
  @override
  final bool? balanceLocked;

  factory _$WardrobeStats([void Function(WardrobeStatsBuilder)? updates]) =>
      (WardrobeStatsBuilder()..update(updates))._build();

  _$WardrobeStats._({
    this.balance,
    required this.balanceMinItems,
    required this.categories,
    required this.colors,
    required this.itemCount,
    required this.savedOutfitCount,
    required this.season,
    this.balanceLocked,
  }) : super._();
  @override
  WardrobeStats rebuild(void Function(WardrobeStatsBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsBuilder toBuilder() => WardrobeStatsBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStats &&
        balance == other.balance &&
        balanceMinItems == other.balanceMinItems &&
        categories == other.categories &&
        colors == other.colors &&
        itemCount == other.itemCount &&
        savedOutfitCount == other.savedOutfitCount &&
        season == other.season &&
        balanceLocked == other.balanceLocked;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, balance.hashCode);
    _$hash = $jc(_$hash, balanceMinItems.hashCode);
    _$hash = $jc(_$hash, categories.hashCode);
    _$hash = $jc(_$hash, colors.hashCode);
    _$hash = $jc(_$hash, itemCount.hashCode);
    _$hash = $jc(_$hash, savedOutfitCount.hashCode);
    _$hash = $jc(_$hash, season.hashCode);
    _$hash = $jc(_$hash, balanceLocked.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStats')
          ..add('balance', balance)
          ..add('balanceMinItems', balanceMinItems)
          ..add('categories', categories)
          ..add('colors', colors)
          ..add('itemCount', itemCount)
          ..add('savedOutfitCount', savedOutfitCount)
          ..add('season', season)
          ..add('balanceLocked', balanceLocked))
        .toString();
  }
}

class WardrobeStatsBuilder implements Builder<WardrobeStats, WardrobeStatsBuilder> {
  _$WardrobeStats? _$v;

  WardrobeStatsBalanceBuilder? _balance;
  WardrobeStatsBalanceBuilder get balance => _$this._balance ??= WardrobeStatsBalanceBuilder();
  set balance(WardrobeStatsBalanceBuilder? balance) => _$this._balance = balance;

  int? _balanceMinItems;
  int? get balanceMinItems => _$this._balanceMinItems;
  set balanceMinItems(int? balanceMinItems) => _$this._balanceMinItems = balanceMinItems;

  ListBuilder<WardrobeStatsCategory>? _categories;
  ListBuilder<WardrobeStatsCategory> get categories => _$this._categories ??= ListBuilder<WardrobeStatsCategory>();
  set categories(ListBuilder<WardrobeStatsCategory>? categories) => _$this._categories = categories;

  ListBuilder<WardrobeStatsColor>? _colors;
  ListBuilder<WardrobeStatsColor> get colors => _$this._colors ??= ListBuilder<WardrobeStatsColor>();
  set colors(ListBuilder<WardrobeStatsColor>? colors) => _$this._colors = colors;

  int? _itemCount;
  int? get itemCount => _$this._itemCount;
  set itemCount(int? itemCount) => _$this._itemCount = itemCount;

  int? _savedOutfitCount;
  int? get savedOutfitCount => _$this._savedOutfitCount;
  set savedOutfitCount(int? savedOutfitCount) => _$this._savedOutfitCount = savedOutfitCount;

  WardrobeStatsSeasonBuilder? _season;
  WardrobeStatsSeasonBuilder get season => _$this._season ??= WardrobeStatsSeasonBuilder();
  set season(WardrobeStatsSeasonBuilder? season) => _$this._season = season;

  bool? _balanceLocked;
  bool? get balanceLocked => _$this._balanceLocked;
  set balanceLocked(bool? balanceLocked) => _$this._balanceLocked = balanceLocked;

  WardrobeStatsBuilder() {
    WardrobeStats._defaults(this);
  }

  WardrobeStatsBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _balance = $v.balance?.toBuilder();
      _balanceMinItems = $v.balanceMinItems;
      _categories = $v.categories.toBuilder();
      _colors = $v.colors.toBuilder();
      _itemCount = $v.itemCount;
      _savedOutfitCount = $v.savedOutfitCount;
      _season = $v.season.toBuilder();
      _balanceLocked = $v.balanceLocked;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStats other) {
    _$v = other as _$WardrobeStats;
  }

  @override
  void update(void Function(WardrobeStatsBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStats build() => _build();

  _$WardrobeStats _build() {
    _$WardrobeStats _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeStats._(
            balance: _balance?.build(),
            balanceMinItems: BuiltValueNullFieldError.checkNotNull(
              balanceMinItems,
              r'WardrobeStats',
              'balanceMinItems',
            ),
            categories: categories.build(),
            colors: colors.build(),
            itemCount: BuiltValueNullFieldError.checkNotNull(itemCount, r'WardrobeStats', 'itemCount'),
            savedOutfitCount: BuiltValueNullFieldError.checkNotNull(
              savedOutfitCount,
              r'WardrobeStats',
              'savedOutfitCount',
            ),
            season: season.build(),
            balanceLocked: balanceLocked,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'balance';
        _balance?.build();

        _$failedField = 'categories';
        categories.build();
        _$failedField = 'colors';
        colors.build();

        _$failedField = 'season';
        season.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeStats', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
