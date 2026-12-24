// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_outfit_piece.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_top =
    const PurchaseCheckOutfitPieceSlotEnum._('top');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_bottom =
    const PurchaseCheckOutfitPieceSlotEnum._('bottom');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_dress =
    const PurchaseCheckOutfitPieceSlotEnum._('dress');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_outerwear =
    const PurchaseCheckOutfitPieceSlotEnum._('outerwear');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_footwear =
    const PurchaseCheckOutfitPieceSlotEnum._('footwear');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_accessory =
    const PurchaseCheckOutfitPieceSlotEnum._('accessory');
const PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnum_unknownDefaultOpenApi =
    const PurchaseCheckOutfitPieceSlotEnum._('unknownDefaultOpenApi');

PurchaseCheckOutfitPieceSlotEnum _$purchaseCheckOutfitPieceSlotEnumValueOf(String name) {
  switch (name) {
    case 'top':
      return _$purchaseCheckOutfitPieceSlotEnum_top;
    case 'bottom':
      return _$purchaseCheckOutfitPieceSlotEnum_bottom;
    case 'dress':
      return _$purchaseCheckOutfitPieceSlotEnum_dress;
    case 'outerwear':
      return _$purchaseCheckOutfitPieceSlotEnum_outerwear;
    case 'footwear':
      return _$purchaseCheckOutfitPieceSlotEnum_footwear;
    case 'accessory':
      return _$purchaseCheckOutfitPieceSlotEnum_accessory;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckOutfitPieceSlotEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckOutfitPieceSlotEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckOutfitPieceSlotEnum> _$purchaseCheckOutfitPieceSlotEnumValues =
    BuiltSet<PurchaseCheckOutfitPieceSlotEnum>(const <PurchaseCheckOutfitPieceSlotEnum>[
      _$purchaseCheckOutfitPieceSlotEnum_top,
      _$purchaseCheckOutfitPieceSlotEnum_bottom,
      _$purchaseCheckOutfitPieceSlotEnum_dress,
      _$purchaseCheckOutfitPieceSlotEnum_outerwear,
      _$purchaseCheckOutfitPieceSlotEnum_footwear,
      _$purchaseCheckOutfitPieceSlotEnum_accessory,
      _$purchaseCheckOutfitPieceSlotEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckOutfitPieceSlotEnum> _$purchaseCheckOutfitPieceSlotEnumSerializer =
    _$PurchaseCheckOutfitPieceSlotEnumSerializer();

class _$PurchaseCheckOutfitPieceSlotEnumSerializer implements PrimitiveSerializer<PurchaseCheckOutfitPieceSlotEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'top': 'top',
    'bottom': 'bottom',
    'dress': 'dress',
    'outerwear': 'outerwear',
    'footwear': 'footwear',
    'accessory': 'accessory',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'top': 'top',
    'bottom': 'bottom',
    'dress': 'dress',
    'outerwear': 'outerwear',
    'footwear': 'footwear',
    'accessory': 'accessory',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckOutfitPieceSlotEnum];
  @override
  final String wireName = 'PurchaseCheckOutfitPieceSlotEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckOutfitPieceSlotEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckOutfitPieceSlotEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckOutfitPieceSlotEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckOutfitPiece extends PurchaseCheckOutfitPiece {
  @override
  final PurchaseCheckOutfitPieceSlotEnum slot;
  @override
  final bool garment;
  @override
  final String? itemId;
  @override
  final ImageObject? image;

  factory _$PurchaseCheckOutfitPiece([void Function(PurchaseCheckOutfitPieceBuilder)? updates]) =>
      (PurchaseCheckOutfitPieceBuilder()..update(updates))._build();

  _$PurchaseCheckOutfitPiece._({required this.slot, required this.garment, this.itemId, this.image}) : super._();
  @override
  PurchaseCheckOutfitPiece rebuild(void Function(PurchaseCheckOutfitPieceBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckOutfitPieceBuilder toBuilder() => PurchaseCheckOutfitPieceBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckOutfitPiece &&
        slot == other.slot &&
        garment == other.garment &&
        itemId == other.itemId &&
        image == other.image;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, slot.hashCode);
    _$hash = $jc(_$hash, garment.hashCode);
    _$hash = $jc(_$hash, itemId.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckOutfitPiece')
          ..add('slot', slot)
          ..add('garment', garment)
          ..add('itemId', itemId)
          ..add('image', image))
        .toString();
  }
}

class PurchaseCheckOutfitPieceBuilder implements Builder<PurchaseCheckOutfitPiece, PurchaseCheckOutfitPieceBuilder> {
  _$PurchaseCheckOutfitPiece? _$v;

  PurchaseCheckOutfitPieceSlotEnum? _slot;
  PurchaseCheckOutfitPieceSlotEnum? get slot => _$this._slot;
  set slot(PurchaseCheckOutfitPieceSlotEnum? slot) => _$this._slot = slot;

  bool? _garment;
  bool? get garment => _$this._garment;
  set garment(bool? garment) => _$this._garment = garment;

  String? _itemId;
  String? get itemId => _$this._itemId;
  set itemId(String? itemId) => _$this._itemId = itemId;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  PurchaseCheckOutfitPieceBuilder() {
    PurchaseCheckOutfitPiece._defaults(this);
  }

  PurchaseCheckOutfitPieceBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _slot = $v.slot;
      _garment = $v.garment;
      _itemId = $v.itemId;
      _image = $v.image?.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckOutfitPiece other) {
    _$v = other as _$PurchaseCheckOutfitPiece;
  }

  @override
  void update(void Function(PurchaseCheckOutfitPieceBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckOutfitPiece build() => _build();

  _$PurchaseCheckOutfitPiece _build() {
    _$PurchaseCheckOutfitPiece _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckOutfitPiece._(
            slot: BuiltValueNullFieldError.checkNotNull(slot, r'PurchaseCheckOutfitPiece', 'slot'),
            garment: BuiltValueNullFieldError.checkNotNull(garment, r'PurchaseCheckOutfitPiece', 'garment'),
            itemId: itemId,
            image: _image?.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'image';
        _image?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckOutfitPiece', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
