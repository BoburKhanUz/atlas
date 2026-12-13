// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'outfit_pick.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const OutfitPickStateEnum _$outfitPickStateEnum_pending = const OutfitPickStateEnum._('pending');
const OutfitPickStateEnum _$outfitPickStateEnum_done = const OutfitPickStateEnum._('done');
const OutfitPickStateEnum _$outfitPickStateEnum_none = const OutfitPickStateEnum._('none');
const OutfitPickStateEnum _$outfitPickStateEnum_unknownDefaultOpenApi = const OutfitPickStateEnum._(
  'unknownDefaultOpenApi',
);

OutfitPickStateEnum _$outfitPickStateEnumValueOf(String name) {
  switch (name) {
    case 'pending':
      return _$outfitPickStateEnum_pending;
    case 'done':
      return _$outfitPickStateEnum_done;
    case 'none':
      return _$outfitPickStateEnum_none;
    case 'unknownDefaultOpenApi':
      return _$outfitPickStateEnum_unknownDefaultOpenApi;
    default:
      return _$outfitPickStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<OutfitPickStateEnum> _$outfitPickStateEnumValues = BuiltSet<OutfitPickStateEnum>(
  const <OutfitPickStateEnum>[
    _$outfitPickStateEnum_pending,
    _$outfitPickStateEnum_done,
    _$outfitPickStateEnum_none,
    _$outfitPickStateEnum_unknownDefaultOpenApi,
  ],
);

Serializer<OutfitPickStateEnum> _$outfitPickStateEnumSerializer = _$OutfitPickStateEnumSerializer();

class _$OutfitPickStateEnumSerializer implements PrimitiveSerializer<OutfitPickStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'pending': 'pending',
    'done': 'done',
    'none': 'none',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'pending': 'pending',
    'done': 'done',
    'none': 'none',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[OutfitPickStateEnum];
  @override
  final String wireName = 'OutfitPickStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    OutfitPickStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  OutfitPickStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => OutfitPickStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$OutfitPick extends OutfitPick {
  @override
  final OutfitPickStateEnum state;
  @override
  final String? tempId;
  @override
  final String? explanation;

  factory _$OutfitPick([void Function(OutfitPickBuilder)? updates]) => (OutfitPickBuilder()..update(updates))._build();

  _$OutfitPick._({required this.state, this.tempId, this.explanation}) : super._();
  @override
  OutfitPick rebuild(void Function(OutfitPickBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  OutfitPickBuilder toBuilder() => OutfitPickBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is OutfitPick && state == other.state && tempId == other.tempId && explanation == other.explanation;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, tempId.hashCode);
    _$hash = $jc(_$hash, explanation.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'OutfitPick')
          ..add('state', state)
          ..add('tempId', tempId)
          ..add('explanation', explanation))
        .toString();
  }
}

class OutfitPickBuilder implements Builder<OutfitPick, OutfitPickBuilder> {
  _$OutfitPick? _$v;

  OutfitPickStateEnum? _state;
  OutfitPickStateEnum? get state => _$this._state;
  set state(OutfitPickStateEnum? state) => _$this._state = state;

  String? _tempId;
  String? get tempId => _$this._tempId;
  set tempId(String? tempId) => _$this._tempId = tempId;

  String? _explanation;
  String? get explanation => _$this._explanation;
  set explanation(String? explanation) => _$this._explanation = explanation;

  OutfitPickBuilder() {
    OutfitPick._defaults(this);
  }

  OutfitPickBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _state = $v.state;
      _tempId = $v.tempId;
      _explanation = $v.explanation;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(OutfitPick other) {
    _$v = other as _$OutfitPick;
  }

  @override
  void update(void Function(OutfitPickBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  OutfitPick build() => _build();

  _$OutfitPick _build() {
    final _$result =
        _$v ??
        _$OutfitPick._(
          state: BuiltValueNullFieldError.checkNotNull(state, r'OutfitPick', 'state'),
          tempId: tempId,
          explanation: explanation,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
