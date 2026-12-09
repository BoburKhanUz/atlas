// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_color.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$WardrobeStatsColor extends WardrobeStatsColor {
  @override
  final String color;
  @override
  final int items;

  factory _$WardrobeStatsColor([void Function(WardrobeStatsColorBuilder)? updates]) =>
      (WardrobeStatsColorBuilder()..update(updates))._build();

  _$WardrobeStatsColor._({required this.color, required this.items}) : super._();
  @override
  WardrobeStatsColor rebuild(void Function(WardrobeStatsColorBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsColorBuilder toBuilder() => WardrobeStatsColorBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsColor && color == other.color && items == other.items;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, color.hashCode);
    _$hash = $jc(_$hash, items.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsColor')
          ..add('color', color)
          ..add('items', items))
        .toString();
  }
}

class WardrobeStatsColorBuilder implements Builder<WardrobeStatsColor, WardrobeStatsColorBuilder> {
  _$WardrobeStatsColor? _$v;

  String? _color;
  String? get color => _$this._color;
  set color(String? color) => _$this._color = color;

  int? _items;
  int? get items => _$this._items;
  set items(int? items) => _$this._items = items;

  WardrobeStatsColorBuilder() {
    WardrobeStatsColor._defaults(this);
  }

  WardrobeStatsColorBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _color = $v.color;
      _items = $v.items;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsColor other) {
    _$v = other as _$WardrobeStatsColor;
  }

  @override
  void update(void Function(WardrobeStatsColorBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsColor build() => _build();

  _$WardrobeStatsColor _build() {
    final _$result =
        _$v ??
        _$WardrobeStatsColor._(
          color: BuiltValueNullFieldError.checkNotNull(color, r'WardrobeStatsColor', 'color'),
          items: BuiltValueNullFieldError.checkNotNull(items, r'WardrobeStatsColor', 'items'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
