// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_person_patch.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_self = const SizePersonPatchRelationEnum._('self');
const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_spouse = const SizePersonPatchRelationEnum._('spouse');
const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_child = const SizePersonPatchRelationEnum._('child');
const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_parent = const SizePersonPatchRelationEnum._('parent');
const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_other = const SizePersonPatchRelationEnum._('other');
const SizePersonPatchRelationEnum _$sizePersonPatchRelationEnum_unknownDefaultOpenApi =
    const SizePersonPatchRelationEnum._('unknownDefaultOpenApi');

SizePersonPatchRelationEnum _$sizePersonPatchRelationEnumValueOf(String name) {
  switch (name) {
    case 'self':
      return _$sizePersonPatchRelationEnum_self;
    case 'spouse':
      return _$sizePersonPatchRelationEnum_spouse;
    case 'child':
      return _$sizePersonPatchRelationEnum_child;
    case 'parent':
      return _$sizePersonPatchRelationEnum_parent;
    case 'other':
      return _$sizePersonPatchRelationEnum_other;
    case 'unknownDefaultOpenApi':
      return _$sizePersonPatchRelationEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonPatchRelationEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonPatchRelationEnum> _$sizePersonPatchRelationEnumValues = BuiltSet<SizePersonPatchRelationEnum>(
  const <SizePersonPatchRelationEnum>[
    _$sizePersonPatchRelationEnum_self,
    _$sizePersonPatchRelationEnum_spouse,
    _$sizePersonPatchRelationEnum_child,
    _$sizePersonPatchRelationEnum_parent,
    _$sizePersonPatchRelationEnum_other,
    _$sizePersonPatchRelationEnum_unknownDefaultOpenApi,
  ],
);

const SizePersonPatchBodyEnum _$sizePersonPatchBodyEnum_woman = const SizePersonPatchBodyEnum._('woman');
const SizePersonPatchBodyEnum _$sizePersonPatchBodyEnum_man = const SizePersonPatchBodyEnum._('man');
const SizePersonPatchBodyEnum _$sizePersonPatchBodyEnum_girl = const SizePersonPatchBodyEnum._('girl');
const SizePersonPatchBodyEnum _$sizePersonPatchBodyEnum_boy = const SizePersonPatchBodyEnum._('boy');
const SizePersonPatchBodyEnum _$sizePersonPatchBodyEnum_unknownDefaultOpenApi = const SizePersonPatchBodyEnum._(
  'unknownDefaultOpenApi',
);

SizePersonPatchBodyEnum _$sizePersonPatchBodyEnumValueOf(String name) {
  switch (name) {
    case 'woman':
      return _$sizePersonPatchBodyEnum_woman;
    case 'man':
      return _$sizePersonPatchBodyEnum_man;
    case 'girl':
      return _$sizePersonPatchBodyEnum_girl;
    case 'boy':
      return _$sizePersonPatchBodyEnum_boy;
    case 'unknownDefaultOpenApi':
      return _$sizePersonPatchBodyEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonPatchBodyEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonPatchBodyEnum> _$sizePersonPatchBodyEnumValues = BuiltSet<SizePersonPatchBodyEnum>(
  const <SizePersonPatchBodyEnum>[
    _$sizePersonPatchBodyEnum_woman,
    _$sizePersonPatchBodyEnum_man,
    _$sizePersonPatchBodyEnum_girl,
    _$sizePersonPatchBodyEnum_boy,
    _$sizePersonPatchBodyEnum_unknownDefaultOpenApi,
  ],
);

Serializer<SizePersonPatchRelationEnum> _$sizePersonPatchRelationEnumSerializer =
    _$SizePersonPatchRelationEnumSerializer();
Serializer<SizePersonPatchBodyEnum> _$sizePersonPatchBodyEnumSerializer = _$SizePersonPatchBodyEnumSerializer();

class _$SizePersonPatchRelationEnumSerializer implements PrimitiveSerializer<SizePersonPatchRelationEnum> {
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
  final Iterable<Type> types = const <Type>[SizePersonPatchRelationEnum];
  @override
  final String wireName = 'SizePersonPatchRelationEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonPatchRelationEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonPatchRelationEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonPatchRelationEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePersonPatchBodyEnumSerializer implements PrimitiveSerializer<SizePersonPatchBodyEnum> {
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
  final Iterable<Type> types = const <Type>[SizePersonPatchBodyEnum];
  @override
  final String wireName = 'SizePersonPatchBodyEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonPatchBodyEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonPatchBodyEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonPatchBodyEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePersonPatch extends SizePersonPatch {
  @override
  final String? name;
  @override
  final SizePersonPatchRelationEnum? relation;
  @override
  final SizePersonPatchBodyEnum? body;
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

  factory _$SizePersonPatch([void Function(SizePersonPatchBuilder)? updates]) =>
      (SizePersonPatchBuilder()..update(updates))._build();

  _$SizePersonPatch._({
    this.name,
    this.relation,
    this.body,
    this.heightCm,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.insideLegCm,
    this.footCm,
  }) : super._();
  @override
  SizePersonPatch rebuild(void Function(SizePersonPatchBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizePersonPatchBuilder toBuilder() => SizePersonPatchBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePersonPatch &&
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
    return (newBuiltValueToStringHelper(r'SizePersonPatch')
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

class SizePersonPatchBuilder implements Builder<SizePersonPatch, SizePersonPatchBuilder> {
  _$SizePersonPatch? _$v;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  SizePersonPatchRelationEnum? _relation;
  SizePersonPatchRelationEnum? get relation => _$this._relation;
  set relation(SizePersonPatchRelationEnum? relation) => _$this._relation = relation;

  SizePersonPatchBodyEnum? _body;
  SizePersonPatchBodyEnum? get body => _$this._body;
  set body(SizePersonPatchBodyEnum? body) => _$this._body = body;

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

  SizePersonPatchBuilder() {
    SizePersonPatch._defaults(this);
  }

  SizePersonPatchBuilder get _$this {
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
  void replace(SizePersonPatch other) {
    _$v = other as _$SizePersonPatch;
  }

  @override
  void update(void Function(SizePersonPatchBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePersonPatch build() => _build();

  _$SizePersonPatch _build() {
    final _$result =
        _$v ??
        _$SizePersonPatch._(
          name: name,
          relation: relation,
          body: body,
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
