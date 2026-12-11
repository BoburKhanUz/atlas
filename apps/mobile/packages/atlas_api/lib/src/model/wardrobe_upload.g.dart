// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'wardrobe_upload.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_aiUnavailable = const WardrobeUploadReasonEnum._(
  'aiUnavailable',
);
const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_multipleGarments = const WardrobeUploadReasonEnum._(
  'multipleGarments',
);
const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_noGarment = const WardrobeUploadReasonEnum._('noGarment');
const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_unclear = const WardrobeUploadReasonEnum._('unclear');
const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_imageRejected = const WardrobeUploadReasonEnum._(
  'imageRejected',
);
const WardrobeUploadReasonEnum _$wardrobeUploadReasonEnum_unknownDefaultOpenApi = const WardrobeUploadReasonEnum._(
  'unknownDefaultOpenApi',
);

WardrobeUploadReasonEnum _$wardrobeUploadReasonEnumValueOf(String name) {
  switch (name) {
    case 'aiUnavailable':
      return _$wardrobeUploadReasonEnum_aiUnavailable;
    case 'multipleGarments':
      return _$wardrobeUploadReasonEnum_multipleGarments;
    case 'noGarment':
      return _$wardrobeUploadReasonEnum_noGarment;
    case 'unclear':
      return _$wardrobeUploadReasonEnum_unclear;
    case 'imageRejected':
      return _$wardrobeUploadReasonEnum_imageRejected;
    case 'unknownDefaultOpenApi':
      return _$wardrobeUploadReasonEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeUploadReasonEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeUploadReasonEnum> _$wardrobeUploadReasonEnumValues = BuiltSet<WardrobeUploadReasonEnum>(
  const <WardrobeUploadReasonEnum>[
    _$wardrobeUploadReasonEnum_aiUnavailable,
    _$wardrobeUploadReasonEnum_multipleGarments,
    _$wardrobeUploadReasonEnum_noGarment,
    _$wardrobeUploadReasonEnum_unclear,
    _$wardrobeUploadReasonEnum_imageRejected,
    _$wardrobeUploadReasonEnum_unknownDefaultOpenApi,
  ],
);

const WardrobeUploadStateEnum _$wardrobeUploadStateEnum_analysing = const WardrobeUploadStateEnum._('analysing');
const WardrobeUploadStateEnum _$wardrobeUploadStateEnum_failed = const WardrobeUploadStateEnum._('failed');
const WardrobeUploadStateEnum _$wardrobeUploadStateEnum_rejected = const WardrobeUploadStateEnum._('rejected');
const WardrobeUploadStateEnum _$wardrobeUploadStateEnum_done = const WardrobeUploadStateEnum._('done');
const WardrobeUploadStateEnum _$wardrobeUploadStateEnum_unknownDefaultOpenApi = const WardrobeUploadStateEnum._(
  'unknownDefaultOpenApi',
);

WardrobeUploadStateEnum _$wardrobeUploadStateEnumValueOf(String name) {
  switch (name) {
    case 'analysing':
      return _$wardrobeUploadStateEnum_analysing;
    case 'failed':
      return _$wardrobeUploadStateEnum_failed;
    case 'rejected':
      return _$wardrobeUploadStateEnum_rejected;
    case 'done':
      return _$wardrobeUploadStateEnum_done;
    case 'unknownDefaultOpenApi':
      return _$wardrobeUploadStateEnum_unknownDefaultOpenApi;
    default:
      return _$wardrobeUploadStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<WardrobeUploadStateEnum> _$wardrobeUploadStateEnumValues = BuiltSet<WardrobeUploadStateEnum>(
  const <WardrobeUploadStateEnum>[
    _$wardrobeUploadStateEnum_analysing,
    _$wardrobeUploadStateEnum_failed,
    _$wardrobeUploadStateEnum_rejected,
    _$wardrobeUploadStateEnum_done,
    _$wardrobeUploadStateEnum_unknownDefaultOpenApi,
  ],
);

Serializer<WardrobeUploadReasonEnum> _$wardrobeUploadReasonEnumSerializer = _$WardrobeUploadReasonEnumSerializer();
Serializer<WardrobeUploadStateEnum> _$wardrobeUploadStateEnumSerializer = _$WardrobeUploadStateEnumSerializer();

class _$WardrobeUploadReasonEnumSerializer implements PrimitiveSerializer<WardrobeUploadReasonEnum> {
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
  final Iterable<Type> types = const <Type>[WardrobeUploadReasonEnum];
  @override
  final String wireName = 'WardrobeUploadReasonEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeUploadReasonEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeUploadReasonEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeUploadReasonEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeUploadStateEnumSerializer implements PrimitiveSerializer<WardrobeUploadStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'analysing': 'analysing',
    'failed': 'failed',
    'rejected': 'rejected',
    'done': 'done',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'analysing': 'analysing',
    'failed': 'failed',
    'rejected': 'rejected',
    'done': 'done',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[WardrobeUploadStateEnum];
  @override
  final String wireName = 'WardrobeUploadStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    WardrobeUploadStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  WardrobeUploadStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => WardrobeUploadStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$WardrobeUpload extends WardrobeUpload {
  @override
  final DateTime createdAt;
  @override
  final String id;
  @override
  final ImageObject image;
  @override
  final String? message;
  @override
  final WardrobeUploadReasonEnum? reason;
  @override
  final WardrobeUploadStateEnum state;
  @override
  final DateTime updatedAt;

  factory _$WardrobeUpload([void Function(WardrobeUploadBuilder)? updates]) =>
      (WardrobeUploadBuilder()..update(updates))._build();

  _$WardrobeUpload._({
    required this.createdAt,
    required this.id,
    required this.image,
    this.message,
    this.reason,
    required this.state,
    required this.updatedAt,
  }) : super._();
  @override
  WardrobeUpload rebuild(void Function(WardrobeUploadBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  WardrobeUploadBuilder toBuilder() => WardrobeUploadBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is WardrobeUpload &&
        createdAt == other.createdAt &&
        id == other.id &&
        image == other.image &&
        message == other.message &&
        reason == other.reason &&
        state == other.state &&
        updatedAt == other.updatedAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jc(_$hash, reason.hashCode);
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, updatedAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'WardrobeUpload')
          ..add('createdAt', createdAt)
          ..add('id', id)
          ..add('image', image)
          ..add('message', message)
          ..add('reason', reason)
          ..add('state', state)
          ..add('updatedAt', updatedAt))
        .toString();
  }
}

class WardrobeUploadBuilder implements Builder<WardrobeUpload, WardrobeUploadBuilder> {
  _$WardrobeUpload? _$v;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  String? _message;
  String? get message => _$this._message;
  set message(String? message) => _$this._message = message;

  WardrobeUploadReasonEnum? _reason;
  WardrobeUploadReasonEnum? get reason => _$this._reason;
  set reason(WardrobeUploadReasonEnum? reason) => _$this._reason = reason;

  WardrobeUploadStateEnum? _state;
  WardrobeUploadStateEnum? get state => _$this._state;
  set state(WardrobeUploadStateEnum? state) => _$this._state = state;

  DateTime? _updatedAt;
  DateTime? get updatedAt => _$this._updatedAt;
  set updatedAt(DateTime? updatedAt) => _$this._updatedAt = updatedAt;

  WardrobeUploadBuilder() {
    WardrobeUpload._defaults(this);
  }

  WardrobeUploadBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _createdAt = $v.createdAt;
      _id = $v.id;
      _image = $v.image.toBuilder();
      _message = $v.message;
      _reason = $v.reason;
      _state = $v.state;
      _updatedAt = $v.updatedAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(WardrobeUpload other) {
    _$v = other as _$WardrobeUpload;
  }

  @override
  void update(void Function(WardrobeUploadBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  WardrobeUpload build() => _build();

  _$WardrobeUpload _build() {
    _$WardrobeUpload _$result;
    try {
      _$result =
          _$v ??
          _$WardrobeUpload._(
            createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'WardrobeUpload', 'createdAt'),
            id: BuiltValueNullFieldError.checkNotNull(id, r'WardrobeUpload', 'id'),
            image: image.build(),
            message: message,
            reason: reason,
            state: BuiltValueNullFieldError.checkNotNull(state, r'WardrobeUpload', 'state'),
            updatedAt: BuiltValueNullFieldError.checkNotNull(updatedAt, r'WardrobeUpload', 'updatedAt'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'image';
        image.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'WardrobeUpload', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
