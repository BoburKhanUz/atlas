// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'stylist_item.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$StylistItem extends StylistItem {
  @override
  final String category;
  @override
  final BuiltList<String> colors;
  @override
  final String id;
  @override
  final ImageObject? image;
  @override
  final String? subcategory;

  factory _$StylistItem([void Function(StylistItemBuilder)? updates]) =>
      (StylistItemBuilder()..update(updates))._build();

  _$StylistItem._({required this.category, required this.colors, required this.id, this.image, this.subcategory})
    : super._();
  @override
  StylistItem rebuild(void Function(StylistItemBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  StylistItemBuilder toBuilder() => StylistItemBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is StylistItem &&
        category == other.category &&
        colors == other.colors &&
        id == other.id &&
        image == other.image &&
        subcategory == other.subcategory;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, category.hashCode);
    _$hash = $jc(_$hash, colors.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jc(_$hash, subcategory.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'StylistItem')
          ..add('category', category)
          ..add('colors', colors)
          ..add('id', id)
          ..add('image', image)
          ..add('subcategory', subcategory))
        .toString();
  }
}

class StylistItemBuilder implements Builder<StylistItem, StylistItemBuilder> {
  _$StylistItem? _$v;

  String? _category;
  String? get category => _$this._category;
  set category(String? category) => _$this._category = category;

  ListBuilder<String>? _colors;
  ListBuilder<String> get colors => _$this._colors ??= ListBuilder<String>();
  set colors(ListBuilder<String>? colors) => _$this._colors = colors;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  String? _subcategory;
  String? get subcategory => _$this._subcategory;
  set subcategory(String? subcategory) => _$this._subcategory = subcategory;

  StylistItemBuilder() {
    StylistItem._defaults(this);
  }

  StylistItemBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _category = $v.category;
      _colors = $v.colors.toBuilder();
      _id = $v.id;
      _image = $v.image?.toBuilder();
      _subcategory = $v.subcategory;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(StylistItem other) {
    _$v = other as _$StylistItem;
  }

  @override
  void update(void Function(StylistItemBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  StylistItem build() => _build();

  _$StylistItem _build() {
    _$StylistItem _$result;
    try {
      _$result =
          _$v ??
          _$StylistItem._(
            category: BuiltValueNullFieldError.checkNotNull(category, r'StylistItem', 'category'),
            colors: colors.build(),
            id: BuiltValueNullFieldError.checkNotNull(id, r'StylistItem', 'id'),
            image: _image?.build(),
            subcategory: subcategory,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'colors';
        colors.build();

        _$failedField = 'image';
        _image?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'StylistItem', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
