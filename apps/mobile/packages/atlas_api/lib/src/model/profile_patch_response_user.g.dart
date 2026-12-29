// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'profile_patch_response_user.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ProfilePatchResponseUser extends ProfilePatchResponseUser {
  @override
  final String? email;
  @override
  final bool? emailVerified;
  @override
  final String id;
  @override
  final String? name;
  @override
  final PreferencesRow? preferences;
  @override
  final ProfileRow? profile;
  @override
  final Date? birthDate;
  @override
  final String? phone;
  @override
  final Language? language;

  factory _$ProfilePatchResponseUser([void Function(ProfilePatchResponseUserBuilder)? updates]) =>
      (ProfilePatchResponseUserBuilder()..update(updates))._build();

  _$ProfilePatchResponseUser._({
    this.email,
    this.emailVerified,
    required this.id,
    this.name,
    this.preferences,
    this.profile,
    this.birthDate,
    this.phone,
    this.language,
  }) : super._();
  @override
  ProfilePatchResponseUser rebuild(void Function(ProfilePatchResponseUserBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  ProfilePatchResponseUserBuilder toBuilder() => ProfilePatchResponseUserBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ProfilePatchResponseUser &&
        email == other.email &&
        emailVerified == other.emailVerified &&
        id == other.id &&
        name == other.name &&
        preferences == other.preferences &&
        profile == other.profile &&
        birthDate == other.birthDate &&
        phone == other.phone &&
        language == other.language;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, emailVerified.hashCode);
    _$hash = $jc(_$hash, id.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, preferences.hashCode);
    _$hash = $jc(_$hash, profile.hashCode);
    _$hash = $jc(_$hash, birthDate.hashCode);
    _$hash = $jc(_$hash, phone.hashCode);
    _$hash = $jc(_$hash, language.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ProfilePatchResponseUser')
          ..add('email', email)
          ..add('emailVerified', emailVerified)
          ..add('id', id)
          ..add('name', name)
          ..add('preferences', preferences)
          ..add('profile', profile)
          ..add('birthDate', birthDate)
          ..add('phone', phone)
          ..add('language', language))
        .toString();
  }
}

class ProfilePatchResponseUserBuilder implements Builder<ProfilePatchResponseUser, ProfilePatchResponseUserBuilder> {
  _$ProfilePatchResponseUser? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  bool? _emailVerified;
  bool? get emailVerified => _$this._emailVerified;
  set emailVerified(bool? emailVerified) => _$this._emailVerified = emailVerified;

  String? _id;
  String? get id => _$this._id;
  set id(String? id) => _$this._id = id;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  PreferencesRowBuilder? _preferences;
  PreferencesRowBuilder get preferences => _$this._preferences ??= PreferencesRowBuilder();
  set preferences(PreferencesRowBuilder? preferences) => _$this._preferences = preferences;

  ProfileRowBuilder? _profile;
  ProfileRowBuilder get profile => _$this._profile ??= ProfileRowBuilder();
  set profile(ProfileRowBuilder? profile) => _$this._profile = profile;

  Date? _birthDate;
  Date? get birthDate => _$this._birthDate;
  set birthDate(Date? birthDate) => _$this._birthDate = birthDate;

  String? _phone;
  String? get phone => _$this._phone;
  set phone(String? phone) => _$this._phone = phone;

  Language? _language;
  Language? get language => _$this._language;
  set language(Language? language) => _$this._language = language;

  ProfilePatchResponseUserBuilder() {
    ProfilePatchResponseUser._defaults(this);
  }

  ProfilePatchResponseUserBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _emailVerified = $v.emailVerified;
      _id = $v.id;
      _name = $v.name;
      _preferences = $v.preferences?.toBuilder();
      _profile = $v.profile?.toBuilder();
      _birthDate = $v.birthDate;
      _phone = $v.phone;
      _language = $v.language;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ProfilePatchResponseUser other) {
    _$v = other as _$ProfilePatchResponseUser;
  }

  @override
  void update(void Function(ProfilePatchResponseUserBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ProfilePatchResponseUser build() => _build();

  _$ProfilePatchResponseUser _build() {
    _$ProfilePatchResponseUser _$result;
    try {
      _$result =
          _$v ??
          _$ProfilePatchResponseUser._(
            email: email,
            emailVerified: emailVerified,
            id: BuiltValueNullFieldError.checkNotNull(id, r'ProfilePatchResponseUser', 'id'),
            name: name,
            preferences: _preferences?.build(),
            profile: _profile?.build(),
            birthDate: birthDate,
            phone: phone,
            language: language,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'preferences';
        _preferences?.build();
        _$failedField = 'profile';
        _profile?.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'ProfilePatchResponseUser', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
