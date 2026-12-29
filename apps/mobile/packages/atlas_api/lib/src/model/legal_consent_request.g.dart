// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'legal_consent_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$LegalConsentRequest extends LegalConsentRequest {
  @override
  final String acceptedLegalVersion;
  @override
  final bool? ageConfirmed;
  @override
  final bool? guardianConsent;
  @override
  final bool? aiProcessingConsent;
  @override
  final bool? crossBorderConsent;
  @override
  final Date? birthDate;

  factory _$LegalConsentRequest([void Function(LegalConsentRequestBuilder)? updates]) =>
      (LegalConsentRequestBuilder()..update(updates))._build();

  _$LegalConsentRequest._({
    required this.acceptedLegalVersion,
    this.ageConfirmed,
    this.guardianConsent,
    this.aiProcessingConsent,
    this.crossBorderConsent,
    this.birthDate,
  }) : super._();
  @override
  LegalConsentRequest rebuild(void Function(LegalConsentRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  LegalConsentRequestBuilder toBuilder() => LegalConsentRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is LegalConsentRequest &&
        acceptedLegalVersion == other.acceptedLegalVersion &&
        ageConfirmed == other.ageConfirmed &&
        guardianConsent == other.guardianConsent &&
        aiProcessingConsent == other.aiProcessingConsent &&
        crossBorderConsent == other.crossBorderConsent &&
        birthDate == other.birthDate;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, acceptedLegalVersion.hashCode);
    _$hash = $jc(_$hash, ageConfirmed.hashCode);
    _$hash = $jc(_$hash, guardianConsent.hashCode);
    _$hash = $jc(_$hash, aiProcessingConsent.hashCode);
    _$hash = $jc(_$hash, crossBorderConsent.hashCode);
    _$hash = $jc(_$hash, birthDate.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'LegalConsentRequest')
          ..add('acceptedLegalVersion', acceptedLegalVersion)
          ..add('ageConfirmed', ageConfirmed)
          ..add('guardianConsent', guardianConsent)
          ..add('aiProcessingConsent', aiProcessingConsent)
          ..add('crossBorderConsent', crossBorderConsent)
          ..add('birthDate', birthDate))
        .toString();
  }
}

class LegalConsentRequestBuilder implements Builder<LegalConsentRequest, LegalConsentRequestBuilder> {
  _$LegalConsentRequest? _$v;

  String? _acceptedLegalVersion;
  String? get acceptedLegalVersion => _$this._acceptedLegalVersion;
  set acceptedLegalVersion(String? acceptedLegalVersion) => _$this._acceptedLegalVersion = acceptedLegalVersion;

  bool? _ageConfirmed;
  bool? get ageConfirmed => _$this._ageConfirmed;
  set ageConfirmed(bool? ageConfirmed) => _$this._ageConfirmed = ageConfirmed;

  bool? _guardianConsent;
  bool? get guardianConsent => _$this._guardianConsent;
  set guardianConsent(bool? guardianConsent) => _$this._guardianConsent = guardianConsent;

  bool? _aiProcessingConsent;
  bool? get aiProcessingConsent => _$this._aiProcessingConsent;
  set aiProcessingConsent(bool? aiProcessingConsent) => _$this._aiProcessingConsent = aiProcessingConsent;

  bool? _crossBorderConsent;
  bool? get crossBorderConsent => _$this._crossBorderConsent;
  set crossBorderConsent(bool? crossBorderConsent) => _$this._crossBorderConsent = crossBorderConsent;

  Date? _birthDate;
  Date? get birthDate => _$this._birthDate;
  set birthDate(Date? birthDate) => _$this._birthDate = birthDate;

  LegalConsentRequestBuilder() {
    LegalConsentRequest._defaults(this);
  }

  LegalConsentRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _acceptedLegalVersion = $v.acceptedLegalVersion;
      _ageConfirmed = $v.ageConfirmed;
      _guardianConsent = $v.guardianConsent;
      _aiProcessingConsent = $v.aiProcessingConsent;
      _crossBorderConsent = $v.crossBorderConsent;
      _birthDate = $v.birthDate;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(LegalConsentRequest other) {
    _$v = other as _$LegalConsentRequest;
  }

  @override
  void update(void Function(LegalConsentRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  LegalConsentRequest build() => _build();

  _$LegalConsentRequest _build() {
    final _$result =
        _$v ??
        _$LegalConsentRequest._(
          acceptedLegalVersion: BuiltValueNullFieldError.checkNotNull(
            acceptedLegalVersion,
            r'LegalConsentRequest',
            'acceptedLegalVersion',
          ),
          ageConfirmed: ageConfirmed,
          guardianConsent: guardianConsent,
          aiProcessingConsent: aiProcessingConsent,
          crossBorderConsent: crossBorderConsent,
          birthDate: birthDate,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
