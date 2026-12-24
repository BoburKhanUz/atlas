// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_similar.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckSimilarLevelEnum _$purchaseCheckSimilarLevelEnum_nearDuplicate =
    const PurchaseCheckSimilarLevelEnum._('nearDuplicate');
const PurchaseCheckSimilarLevelEnum _$purchaseCheckSimilarLevelEnum_similar = const PurchaseCheckSimilarLevelEnum._(
  'similar',
);
const PurchaseCheckSimilarLevelEnum _$purchaseCheckSimilarLevelEnum_unknownDefaultOpenApi =
    const PurchaseCheckSimilarLevelEnum._('unknownDefaultOpenApi');

PurchaseCheckSimilarLevelEnum _$purchaseCheckSimilarLevelEnumValueOf(String name) {
  switch (name) {
    case 'nearDuplicate':
      return _$purchaseCheckSimilarLevelEnum_nearDuplicate;
    case 'similar':
      return _$purchaseCheckSimilarLevelEnum_similar;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckSimilarLevelEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckSimilarLevelEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckSimilarLevelEnum> _$purchaseCheckSimilarLevelEnumValues =
    BuiltSet<PurchaseCheckSimilarLevelEnum>(const <PurchaseCheckSimilarLevelEnum>[
      _$purchaseCheckSimilarLevelEnum_nearDuplicate,
      _$purchaseCheckSimilarLevelEnum_similar,
      _$purchaseCheckSimilarLevelEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckSimilarLevelEnum> _$purchaseCheckSimilarLevelEnumSerializer =
    _$PurchaseCheckSimilarLevelEnumSerializer();

class _$PurchaseCheckSimilarLevelEnumSerializer implements PrimitiveSerializer<PurchaseCheckSimilarLevelEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'nearDuplicate': 'near_duplicate',
    'similar': 'similar',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'near_duplicate': 'nearDuplicate',
    'similar': 'similar',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckSimilarLevelEnum];
  @override
  final String wireName = 'PurchaseCheckSimilarLevelEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckSimilarLevelEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckSimilarLevelEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckSimilarLevelEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckSimilar extends PurchaseCheckSimilar {
  @override
  final String itemId;
  @override
  final PurchaseCheckSimilarLevelEnum level;
  @override
  final String label;
  @override
  final ImageObject? image;

  factory _$PurchaseCheckSimilar([void Function(PurchaseCheckSimilarBuilder)? updates]) =>
      (PurchaseCheckSimilarBuilder()..update(updates))._build();

  _$PurchaseCheckSimilar._({required this.itemId, required this.level, required this.label, this.image}) : super._();
  @override
  PurchaseCheckSimilar rebuild(void Function(PurchaseCheckSimilarBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckSimilarBuilder toBuilder() => PurchaseCheckSimilarBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckSimilar &&
        itemId == other.itemId &&
        level == other.level &&
        label == other.label &&
        image == other.image;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, itemId.hashCode);
    _$hash = $jc(_$hash, level.hashCode);
    _$hash = $jc(_$hash, label.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckSimilar')
          ..add('itemId', itemId)
          ..add('level', level)
          ..add('label', label)
          ..add('image', image))
        .toString();
  }
}

class PurchaseCheckSimilarBuilder implements Builder<PurchaseCheckSimilar, PurchaseCheckSimilarBuilder> {
  _$PurchaseCheckSimilar? _$v;

  String? _itemId;
  String? get itemId => _$this._itemId;
  set itemId(String? itemId) => _$this._itemId = itemId;

  PurchaseCheckSimilarLevelEnum? _level;
  PurchaseCheckSimilarLevelEnum? get level => _$this._level;
  set level(PurchaseCheckSimilarLevelEnum? level) => _$this._level = level;

  String? _label;
  String? get label => _$this._label;
  set label(String? label) => _$this._label = label;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  PurchaseCheckSimilarBuilder() {
    PurchaseCheckSimilar._defaults(this);
  }

  PurchaseCheckSimilarBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _itemId = $v.itemId;
      _level = $v.level;
      _label = $v.label;
      _image = $v.image?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckSimilar other) {
    _$v = other as _$PurchaseCheckSimilar;
  }

  @override
  void update(void Function(PurchaseCheckSimilarBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckSimilar build() => _build();

  _$PurchaseCheckSimilar _build() {
    _$PurchaseCheckSimilar _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckSimilar._(
            itemId: BuiltValueNullFieldError.checkNotNull(itemId, r'PurchaseCheckSimilar', 'itemId'),
            level: BuiltValueNullFieldError.checkNotNull(level, r'PurchaseCheckSimilar', 'level'),
            label: BuiltValueNullFieldError.checkNotNull(label, r'PurchaseCheckSimilar', 'label'),
            image: _image?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'image';
        _image?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckSimilar', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
