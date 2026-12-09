// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_stats_category.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_outerwear =
    const WardrobeStatsCategoryCategoryEnum._('outerwear');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_shirt =
    const WardrobeStatsCategoryCategoryEnum._('shirt');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_pants =
    const WardrobeStatsCategoryCategoryEnum._('pants');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_dress =
    const WardrobeStatsCategoryCategoryEnum._('dress');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_shoes =
    const WardrobeStatsCategoryCategoryEnum._('shoes');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_bag =
    const WardrobeStatsCategoryCategoryEnum._('bag');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_accessory =
    const WardrobeStatsCategoryCategoryEnum._('accessory');
const WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnum_unknownDefaultOpenApi =
    const WardrobeStatsCategoryCategoryEnum._('unknownDefaultOpenApi');

WardrobeStatsCategoryCategoryEnum _$wardrobeStatsCategoryCategoryEnumValueOf(String name) {
  switch (name) {
    case 'outerwear':
      return _$wardrobeStatsCategoryCategoryEnum_outerwear;
    case 'shirt':
      return _$wardrobeStatsCategoryCategoryEnum_shirt;
    case 'pants':
      return _$wardrobeStatsCategoryCategoryEnum_pants;
    case 'dress':
      return _$wardrobeStatsCategoryCategoryEnum_dress;
    case 'shoes':
      return _$wardrobeStatsCategoryCategoryEnum_shoes;
    case 'bag':
      return _$wardrobeStatsCategoryCategoryEnum_bag;
    case 'accessory':
      return _$wardrobeStatsCategoryCategoryEnum_accessory;
    case 'unknownDefaultOpenApi':
      return _$wardrobeStatsCategoryCategoryEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeStatsCategoryCategoryEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeStatsCategoryCategoryEnum> _$wardrobeStatsCategoryCategoryEnumValues =
    BuiltSet<WardrobeStatsCategoryCategoryEnum>(const <WardrobeStatsCategoryCategoryEnum>[
      _$wardrobeStatsCategoryCategoryEnum_outerwear,
      _$wardrobeStatsCategoryCategoryEnum_shirt,
      _$wardrobeStatsCategoryCategoryEnum_pants,
      _$wardrobeStatsCategoryCategoryEnum_dress,
      _$wardrobeStatsCategoryCategoryEnum_shoes,
      _$wardrobeStatsCategoryCategoryEnum_bag,
      _$wardrobeStatsCategoryCategoryEnum_accessory,
      _$wardrobeStatsCategoryCategoryEnum_unknownDefaultOpenApi,
    ]);

Serializer<WardrobeStatsCategoryCategoryEnum> _$wardrobeStatsCategoryCategoryEnumSerializer =
    _$WardrobeStatsCategoryCategoryEnumSerializer();

class _$WardrobeStatsCategoryCategoryEnumSerializer implements PrimitiveSerializer<WardrobeStatsCategoryCategoryEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'outerwear': 'outerwear',
    'shirt': 'shirt',
    'pants': 'pants',
    'dress': 'dress',
    'shoes': 'shoes',
    'bag': 'bag',
    'accessory': 'accessory',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'outerwear': 'outerwear',
    'shirt': 'shirt',
    'pants': 'pants',
    'dress': 'dress',
    'shoes': 'shoes',
    'bag': 'bag',
    'accessory': 'accessory',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeStatsCategoryCategoryEnum];
  @override
  final String wireName = 'WardrobeStatsCategoryCategoryEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeStatsCategoryCategoryEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeStatsCategoryCategoryEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeStatsCategoryCategoryEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeStatsCategory extends WardrobeStatsCategory {
  @override
  final WardrobeStatsCategoryCategoryEnum category;
  @override
  final int items;

  factory _$WardrobeStatsCategory([void Function(WardrobeStatsCategoryBuilder)? updates]) =>
      (WardrobeStatsCategoryBuilder()..update(updates))._build();

  _$WardrobeStatsCategory._({required this.category, required this.items}) : super._();
  @override
  WardrobeStatsCategory rebuild(void Function(WardrobeStatsCategoryBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  WardrobeStatsCategoryBuilder toBuilder() => WardrobeStatsCategoryBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeStatsCategory && category == other.category && items == other.items;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, category.hashCode);
    _$hash = $jc(_$hash, items.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeStatsCategory')
          ..add('category', category)
          ..add('items', items))
        .toString();
  }
}

class WardrobeStatsCategoryBuilder implements Builder<WardrobeStatsCategory, WardrobeStatsCategoryBuilder> {
  _$WardrobeStatsCategory? _$v;

  WardrobeStatsCategoryCategoryEnum? _category;
  WardrobeStatsCategoryCategoryEnum? get category => _$this._category;
  set category(WardrobeStatsCategoryCategoryEnum? category) => _$this._category = category;

  int? _items;
  int? get items => _$this._items;
  set items(int? items) => _$this._items = items;

  WardrobeStatsCategoryBuilder() {
    WardrobeStatsCategory._defaults(this);
  }

  WardrobeStatsCategoryBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _category = $v.category;
      _items = $v.items;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeStatsCategory other) {
    _$v = other as _$WardrobeStatsCategory;
  }

  @override
  void update(void Function(WardrobeStatsCategoryBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeStatsCategory build() => _build();

  _$WardrobeStatsCategory _build() {
    final _$result =
        _$v ??
        _$WardrobeStatsCategory._(
          category: BuiltValueNullFieldError.checkNotNull(category, r'WardrobeStatsCategory', 'category'),
          items: BuiltValueNullFieldError.checkNotNull(items, r'WardrobeStatsCategory', 'items'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
