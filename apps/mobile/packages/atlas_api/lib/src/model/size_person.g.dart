// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_person.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

const SizePersonRelationEnum _$sizePersonRelationEnum_self = const SizePersonRelationEnum._('self');
const SizePersonRelationEnum _$sizePersonRelationEnum_spouse = const SizePersonRelationEnum._('spouse');
const SizePersonRelationEnum _$sizePersonRelationEnum_child = const SizePersonRelationEnum._('child');
const SizePersonRelationEnum _$sizePersonRelationEnum_parent = const SizePersonRelationEnum._('parent');
const SizePersonRelationEnum _$sizePersonRelationEnum_other = const SizePersonRelationEnum._('other');
const SizePersonRelationEnum _$sizePersonRelationEnum_unknownDefaultOpenApi = const SizePersonRelationEnum._(
  'unknownDefaultOpenApi',
);

SizePersonRelationEnum _$sizePersonRelationEnumValueOf(String name) {
  switch (name) {
    case 'self':
      return _$sizePersonRelationEnum_self;
    case 'spouse':
      return _$sizePersonRelationEnum_spouse;
    case 'child':
      return _$sizePersonRelationEnum_child;
    case 'parent':
      return _$sizePersonRelationEnum_parent;
    case 'other':
      return _$sizePersonRelationEnum_other;
    case 'unknownDefaultOpenApi':
      return _$sizePersonRelationEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonRelationEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonRelationEnum> _$sizePersonRelationEnumValues = BuiltSet<SizePersonRelationEnum>(
  const <SizePersonRelationEnum>[
    _$sizePersonRelationEnum_self,
    _$sizePersonRelationEnum_spouse,
    _$sizePersonRelationEnum_child,
    _$sizePersonRelationEnum_parent,
    _$sizePersonRelationEnum_other,
    _$sizePersonRelationEnum_unknownDefaultOpenApi,
  ],
);

const SizePersonBodyEnum _$sizePersonBodyEnum_woman = const SizePersonBodyEnum._('woman');
const SizePersonBodyEnum _$sizePersonBodyEnum_man = const SizePersonBodyEnum._('man');
const SizePersonBodyEnum _$sizePersonBodyEnum_girl = const SizePersonBodyEnum._('girl');
const SizePersonBodyEnum _$sizePersonBodyEnum_boy = const SizePersonBodyEnum._('boy');
const SizePersonBodyEnum _$sizePersonBodyEnum_unknownDefaultOpenApi = const SizePersonBodyEnum._(
  'unknownDefaultOpenApi',
);

SizePersonBodyEnum _$sizePersonBodyEnumValueOf(String name) {
  switch (name) {
    case 'woman':
      return _$sizePersonBodyEnum_woman;
    case 'man':
      return _$sizePersonBodyEnum_man;
    case 'girl':
      return _$sizePersonBodyEnum_girl;
    case 'boy':
      return _$sizePersonBodyEnum_boy;
    case 'unknownDefaultOpenApi':
      return _$sizePersonBodyEnum_unknownDefaultOpenApi;
    default:
      return _$sizePersonBodyEnum_unknownDefaultOpenApi;
  }
}

final BuiltSet<SizePersonBodyEnum> _$sizePersonBodyEnumValues = BuiltSet<SizePersonBodyEnum>(const <SizePersonBodyEnum>[
  _$sizePersonBodyEnum_woman,
  _$sizePersonBodyEnum_man,
  _$sizePersonBodyEnum_girl,
  _$sizePersonBodyEnum_boy,
  _$sizePersonBodyEnum_unknownDefaultOpenApi,
]);

Serializer<SizePersonRelationEnum> _$sizePersonRelationEnumSerializer = _$SizePersonRelationEnumSerializer();
Serializer<SizePersonBodyEnum> _$sizePersonBodyEnumSerializer = _$SizePersonBodyEnumSerializer();

class _$SizePersonRelationEnumSerializer implements PrimitiveSerializer<SizePersonRelationEnum> {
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
  final Iterable<Type> types = const <Type>[SizePersonRelationEnum];
  @override
  final String wireName = 'SizePersonRelationEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonRelationEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonRelationEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonRelationEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePersonBodyEnumSerializer implements PrimitiveSerializer<SizePersonBodyEnum> {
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
  final Iterable<Type> types = const <Type>[SizePersonBodyEnum];
  @override
  final String wireName = 'SizePersonBodyEnum';

  @override
  Object serialize(
    Serializers serializers,
    SizePersonBodyEnum object, {
    FullType specifiedType = FullType.unspecified,
  }) => _toWire[object.name] ?? object.name;

  @override
  SizePersonBodyEnum deserialize(
    Serializers serializers,
    Object serialized, {
    FullType specifiedType = FullType.unspecified,
  }) => SizePersonBodyEnum.valueOf(_fromWire[serialized] ?? (serialized is String ? serialized : ''));
}

class _$SizePerson extends SizePerson {
  @override
  final String id;
  @override
  final String name;
  @override
  final SizePersonRelationEnum relation;
  @override
  final SizePersonBodyEnum body;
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
  @override
  final SizeSet sizes;

  factory _$SizePerson([void Function(SizePersonBuilder)? updates]) => (SizePersonBuilder()..update(updates))._build();

  _$SizePerson._({
    required this.id,
    required this.name,
    required this.relation,
    required this.body,
    this.heightCm,
    this.chestCm,
    this.waistCm,
    this.hipsCm,
    this.insideLegCm,
    this.footCm,
    required this.sizes,
  }) : super._();
  @override
  SizePerson rebuild(void Function(SizePersonBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  SizePersonBuilder toBuilder() => SizePersonBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePerson &&
        id == other.id &&
        name == other.name &&
        relation == other.relation &&
        body == other.body &&
        heightCm == other.heightCm &&
        chestCm == other.chestCm &&
        waistCm == other.waistCm &&
        hipsCm == other.hipsCm &&
        insideLegCm == other.insideLegCm &&
        footCm == other.footCm &&
        sizes == other.sizes;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, relation.hashCode);
    _$hash = $jc(_$hash, body.hashCode);
    _$hash = $jc(_$hash, heightCm.hashCode);
    _$hash = $jc(_$hash, chestCm.hashCode);
    _$hash = $jc(_$hash, waistCm.hashCode);
    _$hash = $jc(_$hash, hipsCm.hashCode);
    _$hash = $jc(_$hash, insideLegCm.hashCode);
    _$hash = $jc(_$hash, footCm.hashCode);
    _$hash = $jc(_$hash, sizes.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePerson')
          ..add('id', id)
          ..add('name', name)
          ..add('relation', relation)
          ..add('body', body)
          ..add('heightCm', heightCm)
          ..add('chestCm', chestCm)
          ..add('waistCm', waistCm)
          ..add('hipsCm', hipsCm)
          ..add('insideLegCm', insideLegCm)
          ..add('footCm', footCm)
          ..add('sizes', sizes))
        .toString();
  }
}

class SizePersonBuilder implements Builder<SizePerson, SizePersonBuilder> {
  _$SizePerson? _$v;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  SizePersonRelationEnum? _relation;
  SizePersonRelationEnum? get relation => _$this._relation;
  set relation(SizePersonRelationEnum? relation) => _$this._relation = relation;

  SizePersonBodyEnum? _body;
  SizePersonBodyEnum? get body => _$this._body;
  set body(SizePersonBodyEnum? body) => _$this._body = body;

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

  SizeSetBuilder? _sizes;
  SizeSetBuilder get sizes => _$this._sizes ??= SizeSetBuilder();
  set sizes(SizeSetBuilder? sizes) => _$this._sizes = sizes;

  SizePersonBuilder() {
    SizePerson._defaults(this);
  }

  SizePersonBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _id = $v.id;
      _name = $v.name;
      _relation = $v.relation;
      _body = $v.body;
      _heightCm = $v.heightCm;
      _chestCm = $v.chestCm;
      _waistCm = $v.waistCm;
      _hipsCm = $v.hipsCm;
      _insideLegCm = $v.insideLegCm;
      _footCm = $v.footCm;
      _sizes = $v.sizes.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePerson other) {
    _$v = other as _$SizePerson;
  }

  @override
  void update(void Function(SizePersonBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePerson build() => _build();

  _$SizePerson _build() {
    _$SizePerson _$result;
    try {
      _$result =
          _$v ??
          _$SizePerson._(
            id: BuiltValueNullFieldError.checkNotNull(id, r'SizePerson', 'id'),
            name: BuiltValueNullFieldError.checkNotNull(name, r'SizePerson', 'name'),
            relation: BuiltValueNullFieldError.checkNotNull(relation, r'SizePerson', 'relation'),
            body: BuiltValueNullFieldError.checkNotNull(body, r'SizePerson', 'body'),
            heightCm: heightCm,
            chestCm: chestCm,
            waistCm: waistCm,
            hipsCm: hipsCm,
            insideLegCm: insideLegCm,
            footCm: footCm,
            sizes: sizes.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'sizes';
        sizes.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizePerson', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
