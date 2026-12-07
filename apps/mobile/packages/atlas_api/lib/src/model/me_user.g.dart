// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'me_user.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$MeUser extends MeUser {
  @override
  final DateTime createdAt;
  @override
  final String? email;
  @override
  final String id;
  @override
  final String? name;
  @override
  final String? phone;

  factory _$MeUser([void Function(MeUserBuilder)? updates]) => (MeUserBuilder()..update(updates))._build();

  _$MeUser._({required this.createdAt, this.email, required this.id, this.name, this.phone}) : super._();
  @override
  MeUser rebuild(void Function(MeUserBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  MeUserBuilder toBuilder() => MeUserBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is MeUser &&
        createdAt == other.createdAt &&
        email == other.email &&
        id == other.id &&
        name == other.name &&
        phone == other.phone;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, createdAt.hashCode);
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'MeUser')
          ..add('createdAt', createdAt)
          ..add('email', email)
          ..add('id', id)
          ..add('name', name)
          ..add('phone', phone))
        .toString();
  }
}

class MeUserBuilder implements Builder<MeUser, MeUserBuilder> {
  _$MeUser? _$v;

  DateTime? _createdAt;
  DateTime? get createdAt => _$this._createdAt;
  set createdAt(DateTime? createdAt) => _$this._createdAt = createdAt;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  MeUserBuilder() {
    MeUser._defaults(this);
  }

  MeUserBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _createdAt = $v.createdAt;
      _email = $v.email;
      _id = $v.id;
      _name = $v.name;
      _phone = $v.phone;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(MeUser other) {
    _$v = other as _$MeUser;
  }

  @override
  void update(void Function(MeUserBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  MeUser build() => _build();

  _$MeUser _build() {
    final _$result =
        _$v ??
        _$MeUser._(
          createdAt: BuiltValueNullFieldError.checkNotNull(createdAt, r'MeUser', 'createdAt'),
          email: email,
          id: BuiltValueNullFieldError.checkNotNull(id, r'MeUser', 'id'),
          name: name,
          phone: phone,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
