// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_person_create.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_self = const SizePersonCreateRelationEnum._('self');
const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_spouse = const SizePersonCreateRelationEnum._(
  'spouse',
);
const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_child = const SizePersonCreateRelationEnum._('child');
const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_parent = const SizePersonCreateRelationEnum._(
  'parent',
);
const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_other = const SizePersonCreateRelationEnum._('other');
const SizePersonCreateRelationEnum _$sizePersonCreateRelationEnum_unknownDefaultOpenApi =
    const SizePersonCreateRelationEnum._('unknownDefaultOpenApi');

SizePersonCreateRelationEnum _$sizePersonCreateRelationEnumValueOf(String name) {
  switch (name) {
    case 'self':
      return _$sizePersonCreateRelationEnum_self;
    case 'spouse':
      return _$sizePersonCreateRelationEnum_spouse;
    case 'child':
      return _$sizePersonCreateRelationEnum_child;
    case 'parent':
      return _$sizePersonCreateRelationEnum_parent;
    case 'other':
      return _$sizePersonCreateRelationEnum_other;
    case 'unknownDefaultOpenApi':
      return _$sizePersonCreateRelationEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonCreateRelationEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonCreateRelationEnum> _$sizePersonCreateRelationEnumValues =
    BuiltSet<SizePersonCreateRelationEnum>(const <SizePersonCreateRelationEnum>[
      _$sizePersonCreateRelationEnum_self,
      _$sizePersonCreateRelationEnum_spouse,
      _$sizePersonCreateRelationEnum_child,
      _$sizePersonCreateRelationEnum_parent,
      _$sizePersonCreateRelationEnum_other,
      _$sizePersonCreateRelationEnum_unknownDefaultOpenApi,
    ]);

const SizePersonCreateBodyEnum _$sizePersonCreateBodyEnum_woman = const SizePersonCreateBodyEnum._('woman');
const SizePersonCreateBodyEnum _$sizePersonCreateBodyEnum_man = const SizePersonCreateBodyEnum._('man');
const SizePersonCreateBodyEnum _$sizePersonCreateBodyEnum_girl = const SizePersonCreateBodyEnum._('girl');
const SizePersonCreateBodyEnum _$sizePersonCreateBodyEnum_boy = const SizePersonCreateBodyEnum._('boy');
const SizePersonCreateBodyEnum _$sizePersonCreateBodyEnum_unknownDefaultOpenApi = const SizePersonCreateBodyEnum._(
  'unknownDefaultOpenApi',
);

SizePersonCreateBodyEnum _$sizePersonCreateBodyEnumValueOf(String name) {
  switch (name) {
    case 'woman':
      return _$sizePersonCreateBodyEnum_woman;
    case 'man':
      return _$sizePersonCreateBodyEnum_man;
    case 'girl':
      return _$sizePersonCreateBodyEnum_girl;
    case 'boy':
      return _$sizePersonCreateBodyEnum_boy;
    case 'unknownDefaultOpenApi':
      return _$sizePersonCreateBodyEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonCreateBodyEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonCreateBodyEnum> _$sizePersonCreateBodyEnumValues = BuiltSet<SizePersonCreateBodyEnum>(
  const <SizePersonCreateBodyEnum>[
    _$sizePersonCreateBodyEnum_woman,
    _$sizePersonCreateBodyEnum_man,
    _$sizePersonCreateBodyEnum_girl,
    _$sizePersonCreateBodyEnum_boy,
    _$sizePersonCreateBodyEnum_unknownDefaultOpenApi,
  ],
);

Serializer<SizePersonCreateRelationEnum> _$sizePersonCreateRelationEnumSerializer =
    _$SizePersonCreateRelationEnumSerializer();
Serializer<SizePersonCreateBodyEnum> _$sizePersonCreateBodyEnumSerializer = _$SizePersonCreateBodyEnumSerializer();

class _$SizePersonCreateRelationEnumSerializer implements PrimitiveSerializer<SizePersonCreateRelationEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'self': 'self',
    'spouse': 'spouse',
    'child': 'child',
    'parent': 'parent',
    'other': 'other',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'self': 'self',
    'spouse': 'spouse',
    'child': 'child',
    'parent': 'parent',
    'other': 'other',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SizePersonCreateRelationEnum];
  @override
  final String wireName = 'SizePersonCreateRelationEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonCreateRelationEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonCreateRelationEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonCreateRelationEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePersonCreateBodyEnumSerializer implements PrimitiveSerializer<SizePersonCreateBodyEnum> {
  static const Map<String, Object> _toWire = const <String, Object>{
    'woman': 'woman',
    'man': 'man',
    'girl': 'girl',
    'boy': 'boy',
    'unknownDefaultOpenApi': 'unknown_default_open_api',
  };
  static const Map<Object, String> _fromWire = const <Object, String>{
    'woman': 'woman',
    'man': 'man',
    'girl': 'girl',
    'boy': 'boy',
    'unknown_default_open_api': 'unknownDefaultOpenApi',
  };

  @override
  final Iterable<Type> types = const <Type>[SizePersonCreateBodyEnum];
  @override
  final String wireName = 'SizePersonCreateBodyEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonCreateBodyEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonCreateBodyEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonCreateBodyEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePersonCreate extends SizePersonCreate {
  @override
  final String name;
  @override
  final SizePersonCreateRelationEnum relation;
  @override
  final SizePersonCreateBodyEnum body;
  @override
  final int? heightCm;
  @override
  final int? chestCm;
  @override
  final int? waistCm;
  @override
  final int? hipsCm;
  @override
  final int? insideLegCm;
  @override
  final num? footCm;

  factory _$SizePersonCreate([void Function(SizePersonCreateBuilder)? updates]) =>
      (SizePersonCreateBuilder()..update(updates))._build();

  _$SizePersonCreate._({
    required this.name,
    required this.relation,
    required this.body,
    this.heightCm,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.insideLegCm,
    this.footCm,
  }) : super._();
  @override
  SizePersonCreate rebuild(void Function(SizePersonCreateBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizePersonCreateBuilder toBuilder() => SizePersonCreateBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePersonCreate &&
        name == other.name &&
        relation == other.relation &&
        body == other.body &&
        heightCm == other.heightCm &&
        chestCm == other.chestCm &&
        waistCm == other.waistCm &&
        hipsCm == other.hipsCm &&
        insideLegCm == other.insideLegCm &&
        footCm == other.footCm;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, relation.hashCode);
    _$hash = $jc(_$hash, body.hashCode);
    _$hash = $jc(_$hash, heightCm.hashCode);
    _$hash = $jc(_$hash, chestCm.hashCode);
    _$hash = $jc(_$hash, waistCm.hashCode);
    _$hash = $jc(_$hash, hipsCm.hashCode);
    _$hash = $jc(_$hash, insideLegCm.hashCode);
    _$hash = $jc(_$hash, footCm.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePersonCreate')
          ..add('name', name)
          ..add('relation', relation)
          ..add('body', body)
          ..add('heightCm', heightCm)
          ..add('chestCm', chestCm)
          ..add('waistCm', waistCm)
          ..add('hipsCm', hipsCm)
          ..add('insideLegCm', insideLegCm)
          ..add('footCm', footCm))
        .toString();
  }
}

class SizePersonCreateBuilder implements Builder<SizePersonCreate, SizePersonCreateBuilder> {
  _$SizePersonCreate? _$v;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  SizePersonCreateRelationEnum? _relation;
  SizePersonCreateRelationEnum? get relation => _$this._relation;
  set relation(SizePersonCreateRelationEnum? relation) => _$this._relation = relation;

  SizePersonCreateBodyEnum? _body;
  SizePersonCreateBodyEnum? get body => _$this._body;
  set body(SizePersonCreateBodyEnum? body) => _$this._body = body;

  int? _heightCm;
  int? get heightCm => _$this._heightCm;
  set heightCm(int? heightCm) => _$this._heightCm = heightCm;

  int? _chestCm;
  int? get chestCm => _$this._chestCm;
  set chestCm(int? chestCm) => _$this._chestCm = chestCm;

  int? _waistCm;
  int? get waistCm => _$this._waistCm;
  set waistCm(int? waistCm) => _$this._waistCm = waistCm;

  int? _hipsCm;
  int? get hipsCm => _$this._hipsCm;
  set hipsCm(int? hipsCm) => _$this._hipsCm = hipsCm;

  int? _insideLegCm;
  int? get insideLegCm => _$this._insideLegCm;
  set insideLegCm(int? insideLegCm) => _$this._insideLegCm = insideLegCm;

  num? _footCm;
  num? get footCm => _$this._footCm;
  set footCm(num? footCm) => _$this._footCm = footCm;

  SizePersonCreateBuilder() {
    SizePersonCreate._defaults(this);
  }

  SizePersonCreateBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _name = $v.name;
      _relation = $v.relation;
      _body = $v.body;
      _heightCm = $v.heightCm;
      _chestCm = $v.chestCm;
      _waistCm = $v.waistCm;
      _hipsCm = $v.hipsCm;
      _insideLegCm = $v.insideLegCm;
      _footCm = $v.footCm;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePersonCreate other) {
    _$v = other as _$SizePersonCreate;
  }

  @override
  void update(void Function(SizePersonCreateBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePersonCreate build() => _build();

  _$SizePersonCreate _build() {
    final _$result =
        _$v ??
        _$SizePersonCreate._(
          name: BuiltValueNullFieldError.checkNotNull(name, r'SizePersonCreate', 'name'),
          relation: BuiltValueNullFieldError.checkNotNull(relation, r'SizePersonCreate', 'relation'),
          body: BuiltValueNullFieldError.checkNotNull(body, r'SizePersonCreate', 'body'),
          heightCm: heightCm,
          chestCm: chestCm,
          waistCm: waistCm,
          hipsCm: hipsCm,
          insideLegCm: insideLegCm,
          footCm: footCm,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
