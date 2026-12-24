// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'purchase_check_text.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const PurchaseCheckTextStateEnum _$purchaseCheckTextStateEnum_none = const PurchaseCheckTextStateEnum._('none');
const PurchaseCheckTextStateEnum _$purchaseCheckTextStateEnum_pending = const PurchaseCheckTextStateEnum._('pending');
const PurchaseCheckTextStateEnum _$purchaseCheckTextStateEnum_done = const PurchaseCheckTextStateEnum._('done');
const PurchaseCheckTextStateEnum _$purchaseCheckTextStateEnum_unknownDefaultOpenApi =
    const PurchaseCheckTextStateEnum._('unknownDefaultOpenApi');

PurchaseCheckTextStateEnum _$purchaseCheckTextStateEnumValueOf(String name) {
  switch (name) {
    case 'none':
      return _$purchaseCheckTextStateEnum_none;
    case 'pending':
      return _$purchaseCheckTextStateEnum_pending;
    case 'done':
      return _$purchaseCheckTextStateEnum_done;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckTextStateEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckTextStateEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckTextStateEnum> _$purchaseCheckTextStateEnumValues = BuiltSet<PurchaseCheckTextStateEnum>(
  const <PurchaseCheckTextStateEnum>[
    _$purchaseCheckTextStateEnum_none,
    _$purchaseCheckTextStateEnum_pending,
    _$purchaseCheckTextStateEnum_done,
    _$purchaseCheckTextStateEnum_unknownDefaultOpenApi,
  ],
);

const PurchaseCheckTextSource_Enum _$purchaseCheckTextSourceEnum_rules = const PurchaseCheckTextSource_Enum._('rules');
const PurchaseCheckTextSource_Enum _$purchaseCheckTextSourceEnum_ai = const PurchaseCheckTextSource_Enum._('ai');
const PurchaseCheckTextSource_Enum _$purchaseCheckTextSourceEnum_unknownDefaultOpenApi =
    const PurchaseCheckTextSource_Enum._('unknownDefaultOpenApi');

PurchaseCheckTextSource_Enum _$purchaseCheckTextSourceEnumValueOf(String name) {
  switch (name) {
    case 'rules':
      return _$purchaseCheckTextSourceEnum_rules;
    case 'ai':
      return _$purchaseCheckTextSourceEnum_ai;
    case 'unknownDefaultOpenApi':
      return _$purchaseCheckTextSourceEnum_unknownDefaultOpenApi;
    default:
      return _$purchaseCheckTextSourceEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<PurchaseCheckTextSource_Enum> _$purchaseCheckTextSourceEnumValues =
    BuiltSet<PurchaseCheckTextSource_Enum>(const <PurchaseCheckTextSource_Enum>[
      _$purchaseCheckTextSourceEnum_rules,
      _$purchaseCheckTextSourceEnum_ai,
      _$purchaseCheckTextSourceEnum_unknownDefaultOpenApi,
    ]);

Serializer<PurchaseCheckTextStateEnum> _$purchaseCheckTextStateEnumSerializer =
    _$PurchaseCheckTextStateEnumSerializer();
Serializer<PurchaseCheckTextSource_Enum> _$purchaseCheckTextSourceEnumSerializer =
    _$PurchaseCheckTextSource_EnumSerializer();

class _$PurchaseCheckTextStateEnumSerializer implements PrimitiveSerializer<PurchaseCheckTextStateEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'none': 'none',
    'pending': 'pending',
    'done': 'done',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'none': 'none',
    'pending': 'pending',
    'done': 'done',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckTextStateEnum];
  @override
  final String wireName = 'PurchaseCheckTextStateEnum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckTextStateEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckTextStateEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckTextStateEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckTextSource_EnumSerializer implements PrimitiveSerializer<PurchaseCheckTextSource_Enum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'rules': 'rules',
    'ai': 'ai',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'rules': 'rules',
    'ai': 'ai',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[PurchaseCheckTextSource_Enum];
  @override
  final String wireName = 'PurchaseCheckTextSource_Enum';

  @override
  Object serialize(
    Serializers serializers,
    PurchaseCheckTextSource_Enum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  PurchaseCheckTextSource_Enum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => PurchaseCheckTextSource_Enum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$PurchaseCheckText extends PurchaseCheckText {
  @override
  final PurchaseCheckTextStateEnum state;
  @override
  final PurchaseCheckTextSource_Enum source_;
  @override
  final String text;

  factory _$PurchaseCheckText([void Function(PurchaseCheckTextBuilder)? updates]) =>
      (PurchaseCheckTextBuilder()..update(updates))._build();

  _$PurchaseCheckText._({required this.state, required this.source_, required this.text}) : super._();
  @override
  PurchaseCheckText rebuild(void Function(PurchaseCheckTextBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  PurchaseCheckTextBuilder toBuilder() => PurchaseCheckTextBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PurchaseCheckText && state == other.state && source_ == other.source_ && text == other.text;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, state.hashCode);
    _$hash = $jc(_$hash, source_.hashCode);
    _$hash = $jc(_$hash, text.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PurchaseCheckText')
          ..add('state', state)
          ..add('source_', source_)
          ..add('text', text))
        .toString();
  }
}

class PurchaseCheckTextBuilder implements Builder<PurchaseCheckText, PurchaseCheckTextBuilder> {
  _$PurchaseCheckText? _$v;

  PurchaseCheckTextStateEnum? _state;
  PurchaseCheckTextStateEnum? get state => _$this._state;
  set state(PurchaseCheckTextStateEnum? state) => _$this._state = state;

  PurchaseCheckTextSource_Enum? _source_;
  PurchaseCheckTextSource_Enum? get source_ => _$this._source_;
  set source_(PurchaseCheckTextSource_Enum? source_) => _$this._source_ = source_;

  String? _text;
  String? get text => _$this._text;
  set text(String? text) => _$this._text = text;

  PurchaseCheckTextBuilder() {
    PurchaseCheckText._defaults(this);
  }

  PurchaseCheckTextBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _state = $v.state;
      _source_ = $v.source_;
      _text = $v.text;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PurchaseCheckText other) {
    _$v = other as _$PurchaseCheckText;
  }

  @override
  void update(void Function(PurchaseCheckTextBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PurchaseCheckText build() => _build();

  _$PurchaseCheckText _build() {
    final _$result =
        _$v ??
        _$PurchaseCheckText._(
          state: BuiltValueNullFieldError.checkNotNull(state, r'PurchaseCheckText', 'state'),
          source_: BuiltValueNullFieldError.checkNotNull(source_, r'PurchaseCheckText', 'source_'),
          text: BuiltValueNullFieldError.checkNotNull(text, r'PurchaseCheckText', 'text'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
