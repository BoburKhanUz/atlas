// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckStateEnum _$purchaseCheckStateEnum_analysing = const PurchaseCheckStateEnum._('analysing');
const PurchaseCheckStateEnum _$purchaseCheckStateEnum_ready = const PurchaseCheckStateEnum._('ready');
const PurchaseCheckStateEnum _$purchaseCheckStateEnum_failed = const PurchaseCheckStateEnum._('failed');
const PurchaseCheckStateEnum _$purchaseCheckStateEnum_rejected = const PurchaseCheckStateEnum._('rejected');
const PurchaseCheckStateEnum _$purchaseCheckStateEnum_unknownDefaultOpenApi = const PurchaseCheckStateEnum._(
  'unknownDefaultOpenApi',
);

PurchaseCheckStateEnum _$purchaseCheckStateEnumValueOf(String name) {
  switch (name) {
    case 'analysing':
      return _$purchaseCheckStateEnum_analysing;
    case 'ready':
      return _$purchaseCheckStateEnum_ready;
    case 'failed':
      return _$purchaseCheckStateEnum_failed;
    case 'rejected':
      return _$purchaseCheckStateEnum_rejected;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckStateEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckStateEnum> _$purchaseCheckStateEnumValues = BuiltSet<PurchaseCheckStateEnum>(
  const <PurchaseCheckStateEnum>[
    _$purchaseCheckStateEnum_analysing,
    _$purchaseCheckStateEnum_ready,
    _$purchaseCheckStateEnum_failed,
    _$purchaseCheckStateEnum_rejected,
    _$purchaseCheckStateEnum_unknownDefaultOpenApi,
  ],
);

const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_aiUnavailable = const PurchaseCheckReasonEnum._(
  'aiUnavailable',
);
const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_multipleGarments = const PurchaseCheckReasonEnum._(
  'multipleGarments',
);
const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_noGarment = const PurchaseCheckReasonEnum._('noGarment');
const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_unclear = const PurchaseCheckReasonEnum._('unclear');
const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_imageRejected = const PurchaseCheckReasonEnum._(
  'imageRejected',
);
const PurchaseCheckReasonEnum _$purchaseCheckReasonEnum_unknownDefaultOpenApi = const PurchaseCheckReasonEnum._(
  'unknownDefaultOpenApi',
);

PurchaseCheckReasonEnum _$purchaseCheckReasonEnumValueOf(String name) {
  switch (name) {
    case 'aiUnavailable':
      return _$purchaseCheckReasonEnum_aiUnavailable;
    case 'multipleGarments':
      return _$purchaseCheckReasonEnum_multipleGarments;
    case 'noGarment':
      return _$purchaseCheckReasonEnum_noGarment;
    case 'unclear':
      return _$purchaseCheckReasonEnum_unclear;
    case 'imageRejected':
      return _$purchaseCheckReasonEnum_imageRejected;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckReasonEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckReasonEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckReasonEnum> _$purchaseCheckReasonEnumValues = BuiltSet<PurchaseCheckReasonEnum>(
  const <PurchaseCheckReasonEnum>[
    _$purchaseCheckReasonEnum_aiUnavailable,
    _$purchaseCheckReasonEnum_multipleGarments,
    _$purchaseCheckReasonEnum_noGarment,
    _$purchaseCheckReasonEnum_unclear,
    _$purchaseCheckReasonEnum_imageRejected,
    _$purchaseCheckReasonEnum_unknownDefaultOpenApi,
  ],
);

Serializer<PurchaseCheckStateEnum> _$purchaseCheckStateEnumSerializer = _$PurchaseCheckStateEnumSerializer();
Serializer<PurchaseCheckReasonEnum> _$purchaseCheckReasonEnumSerializer = _$PurchaseCheckReasonEnumSerializer();

class _$PurchaseCheckStateEnumSerializer implements PrimitiveSerializer<PurchaseCheckStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'analysing': 'analysing',
    'ready': 'ready',
    'failed': 'failed',
    'rejected': 'rejected',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'analysing': 'analysing',
    'ready': 'ready',
    'failed': 'failed',
    'rejected': 'rejected',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckStateEnum];
  @override
  final String wireName = 'PurchaseCheckStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckReasonEnumSerializer implements PrimitiveSerializer<PurchaseCheckReasonEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'aiUnavailable': 'ai_unavailable',
    'multipleGarments': 'multiple_garments',
    'noGarment': 'no_garment',
    'unclear': 'unclear',
    'imageRejected': 'image_rejected',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'ai_unavailable': 'aiUnavailable',
    'multiple_garments': 'multipleGarments',
    'no_garment': 'noGarment',
    'unclear': 'unclear',
    'image_rejected': 'imageRejected',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckReasonEnum];
  @override
  final String wireName = 'PurchaseCheckReasonEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckReasonEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckReasonEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckReasonEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheck extends PurchaseCheck {
  @override
  final String id;
  @override
  final PurchaseCheckStateEnum state;
  @override
  final PurchaseCheckReasonEnum? reason;
  @override
  final String? message;
  @override
  final ImageObject image;
  @override
  final PurchaseCheckGarment? garment;
  @override
  final PurchaseCheckAdvice? result;
  @override
  final String? addedItemId;
  @override
  final DateTime createdAt;
  @override
  final DateTime updatedAt;
  @override
  final DateTime expiresAt;

  factory _$PurchaseCheck([void Function(PurchaseCheckBuilder)? updates]) =>
      (PurchaseCheckBuilder()..update(updates))._build();

  _$PurchaseCheck._({
    required this.id,
    required this.state,
    this.reason,
    this.message,
    required this.image,
    this.garment,
    this.result,
    this.addedItemId,
    required this.createdAt,
    required this.updatedAt,
    required this.expiresAt,
  }) : super._();
  @override
  PurchaseCheck rebuild(void Function(PurchaseCheckBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckBuilder toBuilder() => PurchaseCheckBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheck &&
        id == other.id &&
        state == other.state &&
        reason == other.reason &&
        message == other.message &&
        image == other.image &&
        garment == other.garment &&
        result == other.result &&
        addedItemId == other.addedItemId &&
        createdAt == other.createdAt &&
        updatedAt == other.updatedAt &&
        expiresAt == other.expiresAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, reason.hashCode);
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jc(_$hash, garment.hashCode);
    _$hash = $jc(_$hash, result.hashCode);
    _$hash = $jc(_$hash, addedItemId.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, updatedAt.hashCode);
    _$hash = $jc(_$hash, expiresAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheck')
          ..add('id', id)
          ..add('state', state)
          ..add('reason', reason)
          ..add('message', message)
          ..add('image', image)
          ..add('garment', garment)
          ..add('result', result)
          ..add('addedItemId', addedItemId)
          ..add('createdAt', createdAt)
          ..add('updatedAt', updatedAt)
          ..add('expiresAt', expiresAt))
        .toString();
  }
}

class PurchaseCheckBuilder implements Builder<PurchaseCheck, PurchaseCheckBuilder> {
  _$PurchaseCheck? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  PurchaseCheckStateEnum? _state;
  PurchaseCheckStateEnum? get state => _$this._state;
  set state(PurchaseCheckStateEnum? state) => _$this._state = state;

  PurchaseCheckReasonEnum? _reason;
  PurchaseCheckReasonEnum? get reason => _$this._reason;
  set reason(PurchaseCheckReasonEnum? reason) => _$this._reason = reason;

  String? _message;
  String? get message => _$this._message;
  set message(String? message) => _$this._message = message;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  PurchaseCheckGarmentBuilder? _garment;
  PurchaseCheckGarmentBuilder get garment => _$this._garment ??= PurchaseCheckGarmentBuilder();
  set garment(PurchaseCheckGarmentBuilder? garment) => _$this._garment = garment;

  PurchaseCheckAdviceBuilder? _result;
  PurchaseCheckAdviceBuilder get result => _$this._result ??= PurchaseCheckAdviceBuilder();
  set result(PurchaseCheckAdviceBuilder? result) => _$this._result = result;

  String? _addedItemId;
  String? get addedItemId => _$this._addedItemId;
  set addedItemId(String? addedItemId) => _$this._addedItemId = addedItemId;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  DateTime? _updatedAt;
  DateTime? get updatedAt => _$this._updatedAt;
  set updatedAt(DateTime? updatedAt) => _$this._updatedAt = updatedAt;

  DateTime? _expiresAt;
  DateTime? get expiresAt => _$this._expiresAt;
  set expiresAt(DateTime? expiresAt) => _$this._expiresAt = expiresAt;

  PurchaseCheckBuilder() {
    PurchaseCheck._defaults(this);
  }

  PurchaseCheckBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _state = $v.state;
      _reason = $v.reason;
      _message = $v.message;
      _image = $v.image.toBuilder();
      _garment = $v.garment?.toBuilder();
      _result = $v.result?.toBuilder();
      _addedItemId = $v.addedItemId;
      _createdAt = $v.createdAt;
      _updatedAt = $v.updatedAt;
      _expiresAt = $v.expiresAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheck other) {
    _$v = other as _$PurchaseCheck;
  }

  @override
  void update(void Function(PurchaseCheckBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheck build() => _build();

  _$PurchaseCheck _build() {
    _$PurchaseCheck _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheck._(
            id: BuiltValueNullFieldError.checkNotNull(id, r'PurchaseCheck', 'id'),
            state: BuiltValueNullFieldError.checkNotNull(state, r'PurchaseCheck', 'state'),
            reason: reason,
            message: message,
            image: image.build(),
            garment: _garment?.build(),
            result: _result?.build(),
            addedItemId: addedItemId,
            createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'PurchaseCheck', 'createdAt'),
            updatedAt: BuiltValueNullFieldError.checkNotNull(updatedAt, r'PurchaseCheck', 'updatedAt'),
            expiresAt: BuiltValueNullFieldError.checkNotNull(expiresAt, r'PurchaseCheck', 'expiresAt'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'image';
        image.build();
        _$failedField = 'garment';
        _garment?.build();
        _$failedField = 'result';
        _result?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheck', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
