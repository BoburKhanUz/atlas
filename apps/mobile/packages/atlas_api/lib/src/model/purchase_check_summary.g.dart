// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_summary.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnum_analysing = const PurchaseCheckSummaryStateEnum._(
  'analysing',
);
const PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnum_ready = const PurchaseCheckSummaryStateEnum._(
  'ready',
);
const PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnum_failed = const PurchaseCheckSummaryStateEnum._(
  'failed',
);
const PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnum_rejected = const PurchaseCheckSummaryStateEnum._(
  'rejected',
);
const PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnum_unknownDefaultOpenApi =
    const PurchaseCheckSummaryStateEnum._('unknownDefaultOpenApi');

PurchaseCheckSummaryStateEnum _$purchaseCheckSummaryStateEnumValueOf(String name) {
  switch (name) {
    case 'analysing':
      return _$purchaseCheckSummaryStateEnum_analysing;
    case 'ready':
      return _$purchaseCheckSummaryStateEnum_ready;
    case 'failed':
      return _$purchaseCheckSummaryStateEnum_failed;
    case 'rejected':
      return _$purchaseCheckSummaryStateEnum_rejected;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckSummaryStateEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckSummaryStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckSummaryStateEnum> _$purchaseCheckSummaryStateEnumValues =
    BuiltSet<PurchaseCheckSummaryStateEnum>(const <PurchaseCheckSummaryStateEnum>[
      _$purchaseCheckSummaryStateEnum_analysing,
      _$purchaseCheckSummaryStateEnum_ready,
      _$purchaseCheckSummaryStateEnum_failed,
      _$purchaseCheckSummaryStateEnum_rejected,
      _$purchaseCheckSummaryStateEnum_unknownDefaultOpenApi,
    ]);

const PurchaseCheckSummaryLevelEnum _$purchaseCheckSummaryLevelEnum_worthIt = const PurchaseCheckSummaryLevelEnum._(
  'worthIt',
);
const PurchaseCheckSummaryLevelEnum _$purchaseCheckSummaryLevelEnum_think = const PurchaseCheckSummaryLevelEnum._(
  'think',
);
const PurchaseCheckSummaryLevelEnum _$purchaseCheckSummaryLevelEnum_skip = const PurchaseCheckSummaryLevelEnum._(
  'skip',
);
const PurchaseCheckSummaryLevelEnum _$purchaseCheckSummaryLevelEnum_unknownDefaultOpenApi =
    const PurchaseCheckSummaryLevelEnum._('unknownDefaultOpenApi');

PurchaseCheckSummaryLevelEnum _$purchaseCheckSummaryLevelEnumValueOf(String name) {
  switch (name) {
    case 'worthIt':
      return _$purchaseCheckSummaryLevelEnum_worthIt;
    case 'think':
      return _$purchaseCheckSummaryLevelEnum_think;
    case 'skip':
      return _$purchaseCheckSummaryLevelEnum_skip;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckSummaryLevelEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckSummaryLevelEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckSummaryLevelEnum> _$purchaseCheckSummaryLevelEnumValues =
    BuiltSet<PurchaseCheckSummaryLevelEnum>(const <PurchaseCheckSummaryLevelEnum>[
      _$purchaseCheckSummaryLevelEnum_worthIt,
      _$purchaseCheckSummaryLevelEnum_think,
      _$purchaseCheckSummaryLevelEnum_skip,
      _$purchaseCheckSummaryLevelEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckSummaryStateEnum> _$purchaseCheckSummaryStateEnumSerializer =
    _$PurchaseCheckSummaryStateEnumSerializer();
Serializer<PurchaseCheckSummaryLevelEnum> _$purchaseCheckSummaryLevelEnumSerializer =
    _$PurchaseCheckSummaryLevelEnumSerializer();

class _$PurchaseCheckSummaryStateEnumSerializer implements PrimitiveSerializer<PurchaseCheckSummaryStateEnum> {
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
  final Iterable<Type> types = const <Type>[PurchaseCheckSummaryStateEnum];
  @override
  final String wireName = 'PurchaseCheckSummaryStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckSummaryStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckSummaryStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckSummaryStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckSummaryLevelEnumSerializer implements PrimitiveSerializer<PurchaseCheckSummaryLevelEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'worthIt': 'worth_it',
    'think': 'think',
    'skip': 'skip',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'worth_it': 'worthIt',
    'think': 'think',
    'skip': 'skip',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckSummaryLevelEnum];
  @override
  final String wireName = 'PurchaseCheckSummaryLevelEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckSummaryLevelEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckSummaryLevelEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckSummaryLevelEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckSummary extends PurchaseCheckSummary {
  @override
  final String id;
  @override
  final PurchaseCheckSummaryStateEnum state;
  @override
  final PurchaseCheckSummaryLevelEnum? level;
  @override
  final String? levelLabel;
  @override
  final String? name;
  @override
  final ImageObject image;
  @override
  final String? addedItemId;
  @override
  final DateTime createdAt;
  @override
  final DateTime expiresAt;

  factory _$PurchaseCheckSummary([void Function(PurchaseCheckSummaryBuilder)? updates]) =>
      (PurchaseCheckSummaryBuilder()..update(updates))._build();

  _$PurchaseCheckSummary._({
    required this.id,
    required this.state,
    this.level,
    this.levelLabel,
    this.name,
    required this.image,
    this.addedItemId,
    required this.createdAt,
    required this.expiresAt,
  }) : super._();
  @override
  PurchaseCheckSummary rebuild(void Function(PurchaseCheckSummaryBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckSummaryBuilder toBuilder() => PurchaseCheckSummaryBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckSummary &&
        id == other.id &&
        state == other.state &&
        level == other.level &&
        levelLabel == other.levelLabel &&
        name == other.name &&
        image == other.image &&
        addedItemId == other.addedItemId &&
        createdAt == other.createdAt &&
        expiresAt == other.expiresAt;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, level.hashCode);
    _$hash = $jc(_$hash, levelLabel.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, image.hashCode);
    _$hash = $jc(_$hash, addedItemId.hashCode);
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, expiresAt.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckSummary')
          ..add('id', id)
          ..add('state', state)
          ..add('level', level)
          ..add('levelLabel', levelLabel)
          ..add('name', name)
          ..add('image', image)
          ..add('addedItemId', addedItemId)
          ..add('createdAt', createdAt)
          ..add('expiresAt', expiresAt))
        .toString();
  }
}

class PurchaseCheckSummaryBuilder implements Builder<PurchaseCheckSummary, PurchaseCheckSummaryBuilder> {
  _$PurchaseCheckSummary? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  PurchaseCheckSummaryStateEnum? _state;
  PurchaseCheckSummaryStateEnum? get state => _$this._state;
  set state(PurchaseCheckSummaryStateEnum? state) => _$this._state = state;

  PurchaseCheckSummaryLevelEnum? _level;
  PurchaseCheckSummaryLevelEnum? get level => _$this._level;
  set level(PurchaseCheckSummaryLevelEnum? level) => _$this._level = level;

  String? _levelLabel;
  String? get levelLabel => _$this._levelLabel;
  set levelLabel(String? levelLabel) => _$this._levelLabel = levelLabel;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  ImageObjectBuilder? _image;
  ImageObjectBuilder get image => _$this._image ??= ImageObjectBuilder();
  set image(ImageObjectBuilder? image) => _$this._image = image;

  String? _addedItemId;
  String? get addedItemId => _$this._addedItemId;
  set addedItemId(String? addedItemId) => _$this._addedItemId = addedItemId;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  DateTime? _expiresAt;
  DateTime? get expiresAt => _$this._expiresAt;
  set expiresAt(DateTime? expiresAt) => _$this._expiresAt = expiresAt;

  PurchaseCheckSummaryBuilder() {
    PurchaseCheckSummary._defaults(this);
  }

  PurchaseCheckSummaryBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _state = $v.state;
      _level = $v.level;
      _levelLabel = $v.levelLabel;
      _name = $v.name;
      _image = $v.image.toBuilder();
      _addedItemId = $v.addedItemId;
      _createdAt = $v.createdAt;
      _expiresAt = $v.expiresAt;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckSummary other) {
    _$v = other as _$PurchaseCheckSummary;
  }

  @override
  void update(void Function(PurchaseCheckSummaryBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckSummary build() => _build();

  _$PurchaseCheckSummary _build() {
    _$PurchaseCheckSummary _$result;
    try {
      _$result =
          _$v ??
          _$PurchaseCheckSummary._(
            id: BuiltValueNullFieldError.checkNotNull(id, r'PurchaseCheckSummary', 'id'),
            state: BuiltValueNullFieldError.checkNotNull(state, r'PurchaseCheckSummary', 'state'),
            level: level,
            levelLabel: levelLabel,
            name: name,
            image: image.build(),
            addedItemId: addedItemId,
            createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'PurchaseCheckSummary', 'createdAt'),
            expiresAt: BuiltValueNullFieldError.checkNotNull(expiresAt, r'PurchaseCheckSummary', 'expiresAt'),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'image';
        image.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PurchaseCheckSummary', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
