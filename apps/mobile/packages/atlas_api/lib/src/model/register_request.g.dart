// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'register_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$RegisterRequest extends RegisterRequest {
  @override
  final String acceptedLegalVersion;
  @override
  final bool? ageConfirmed;
  @override
  final bool? guardianConsent;
  @override
  final String? deviceName;
  @override
  final String email;
  @override
  final String? name;
  @override
  final String password;
  @override
  final bool? aiProcessingConsent;
  @override
  final bool? crossBorderConsent;
  @override
  final Date birthDate;
  @override
  final String? emailCode;
  @override
  final Language? language;

  factory _$RegisterRequest([void Function(RegisterRequestBuilder)? updates]) =>
      (RegisterRequestBuilder()..update(updates))._build();

  _$RegisterRequest._({
    required this.acceptedLegalVersion,
    this.ageConfirmed,
    this.guardianConsent,
    this.deviceName,
    required this.email,
    this.name,
    required this.password,
    this.aiProcessingConsent,
    this.crossBorderConsent,
    required this.birthDate,
    this.emailCode,
    this.language,
  }) : super._();
  @override
  RegisterRequest rebuild(void Function(RegisterRequestBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  RegisterRequestBuilder toBuilder() => RegisterRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is RegisterRequest &&
        acceptedLegalVersion == other.acceptedLegalVersion &&
        ageConfirmed == other.ageConfirmed &&
        guardianConsent == other.guardianConsent &&
        deviceName == other.deviceName &&
        email == other.email &&
        name == other.name &&
        password == other.password &&
        aiProcessingConsent == other.aiProcessingConsent &&
        crossBorderConsent == other.crossBorderConsent &&
        birthDate == other.birthDate &&
        emailCode == other.emailCode &&
        language == other.language;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, acceptedLegalVersion.hashCode);
    _$hash = $jc(_$hash, ageConfirmed.hashCode);
    _$hash = $jc(_$hash, guardianConsent.hashCode);
    _$hash = $jc(_$hash, deviceName.hashCode);
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, name.hashCode);
    _$hash = $jc(_$hash, password.hashCode);
    _$hash = $jc(_$hash, aiProcessingConsent.hashCode);
    _$hash = $jc(_$hash, crossBorderConsent.hashCode);
    _$hash = $jc(_$hash, birthDate.hashCode);
    _$hash = $jc(_$hash, emailCode.hashCode);
    _$hash = $jc(_$hash, language.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'RegisterRequest')
          ..add('acceptedLegalVersion', acceptedLegalVersion)
          ..add('ageConfirmed', ageConfirmed)
          ..add('guardianConsent', guardianConsent)
          ..add('deviceName', deviceName)
          ..add('email', email)
          ..add('name', name)
          ..add('password', password)
          ..add('aiProcessingConsent', aiProcessingConsent)
          ..add('crossBorderConsent', crossBorderConsent)
          ..add('birthDate', birthDate)
          ..add('emailCode', emailCode)
          ..add('language', language))
        .toString();
  }
}

class RegisterRequestBuilder implements Builder<RegisterRequest, RegisterRequestBuilder> {
  _$RegisterRequest? _$v;

  String? _acceptedLegalVersion;
  String? get acceptedLegalVersion => _$this._acceptedLegalVersion;
  set acceptedLegalVersion(String? acceptedLegalVersion) => _$this._acceptedLegalVersion = acceptedLegalVersion;

  bool? _ageConfirmed;
  bool? get ageConfirmed => _$this._ageConfirmed;
  set ageConfirmed(bool? ageConfirmed) => _$this._ageConfirmed = ageConfirmed;

  bool? _guardianConsent;
  bool? get guardianConsent => _$this._guardianConsent;
  set guardianConsent(bool? guardianConsent) => _$this._guardianConsent = guardianConsent;

  String? _deviceName;
  String? get deviceName => _$this._deviceName;
  set deviceName(String? deviceName) => _$this._deviceName = deviceName;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _name;
  String? get name => _$this._name;
  set name(String? name) => _$this._name = name;

  String? _password;
  String? get password => _$this._password;
  set password(String? password) => _$this._password = password;

  bool? _aiProcessingConsent;
  bool? get aiProcessingConsent => _$this._aiProcessingConsent;
  set aiProcessingConsent(bool? aiProcessingConsent) => _$this._aiProcessingConsent = aiProcessingConsent;

  bool? _crossBorderConsent;
  bool? get crossBorderConsent => _$this._crossBorderConsent;
  set crossBorderConsent(bool? crossBorderConsent) => _$this._crossBorderConsent = crossBorderConsent;

  Date? _birthDate;
  Date? get birthDate => _$this._birthDate;
  set birthDate(Date? birthDate) => _$this._birthDate = birthDate;

  String? _emailCode;
  String? get emailCode => _$this._emailCode;
  set emailCode(String? emailCode) => _$this._emailCode = emailCode;

  Language? _language;
  Language? get language => _$this._language;
  set language(Language? language) => _$this._language = language;

  RegisterRequestBuilder() {
    RegisterRequest._defaults(this);
  }

  RegisterRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _acceptedLegalVersion = $v.acceptedLegalVersion;
      _ageConfirmed = $v.ageConfirmed;
      _guardianConsent = $v.guardianConsent;
      _deviceName = $v.deviceName;
      _email = $v.email;
      _name = $v.name;
      _password = $v.password;
      _aiProcessingConsent = $v.aiProcessingConsent;
      _crossBorderConsent = $v.crossBorderConsent;
      _birthDate = $v.birthDate;
      _emailCode = $v.emailCode;
      _language = $v.language;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(RegisterRequest other) {
    _$v = other as _$RegisterRequest;
  }

  @override
  void update(void Function(RegisterRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  RegisterRequest build() => _build();

  _$RegisterRequest _build() {
    final _$result =
        _$v ??
        _$RegisterRequest._(
          acceptedLegalVersion: BuiltValueNullFieldError.checkNotNull(
            acceptedLegalVersion,
            r'RegisterRequest',
            'acceptedLegalVersion',
          ),
          ageConfirmed: ageConfirmed,
          guardianConsent: guardianConsent,
          deviceName: deviceName,
          email: BuiltValueNullFieldError.checkNotNull(email, r'RegisterRequest', 'email'),
          name: name,
          password: BuiltValueNullFieldError.checkNotNull(password, r'RegisterRequest', 'password'),
          aiProcessingConsent: aiProcessingConsent,
          crossBorderConsent: crossBorderConsent,
          birthDate: BuiltValueNullFieldError.checkNotNull(birthDate, r'RegisterRequest', 'birthDate'),
          emailCode: emailCode,
          language: language,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
