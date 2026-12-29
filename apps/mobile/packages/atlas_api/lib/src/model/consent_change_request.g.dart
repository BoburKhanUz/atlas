// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'consent_change_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ConsentChangeRequest extends ConsentChangeRequest {
  @override
  final bool granted;
  @override
  final String? acceptedLegalVersion;

  factory _$ConsentChangeRequest([void Function(ConsentChangeRequestBuilder)? updates]) =>
      (ConsentChangeRequestBuilder()..update(updates))._build();

  _$ConsentChangeRequest._({required this.granted, this.acceptedLegalVersion}) : super._();
  @override
  ConsentChangeRequest rebuild(void Function(ConsentChangeRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  ConsentChangeRequestBuilder toBuilder() => ConsentChangeRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ConsentChangeRequest &&
        granted == other.granted &&
        acceptedLegalVersion == other.acceptedLegalVersion;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, granted.hashCode);
    _$hash = $jc(_$hash, acceptedLegalVersion.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ConsentChangeRequest')
          ..add('granted', granted)
          ..add('acceptedLegalVersion', acceptedLegalVersion))
        .toString();
  }
}

class ConsentChangeRequestBuilder implements Builder<ConsentChangeRequest, ConsentChangeRequestBuilder> {
  _$ConsentChangeRequest? _$v;

  bool? _granted;
  bool? get granted => _$this._granted;
  set granted(bool? granted) => _$this._granted = granted;

  String? _acceptedLegalVersion;
  String? get acceptedLegalVersion => _$this._acceptedLegalVersion;
  set acceptedLegalVersion(String? acceptedLegalVersion) => _$this._acceptedLegalVersion = acceptedLegalVersion;

  ConsentChangeRequestBuilder() {
    ConsentChangeRequest._defaults(this);
  }

  ConsentChangeRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _granted = $v.granted;
      _acceptedLegalVersion = $v.acceptedLegalVersion;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ConsentChangeRequest other) {
    _$v = other as _$ConsentChangeRequest;
  }

  @override
  void update(void Function(ConsentChangeRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ConsentChangeRequest build() => _build();

  _$ConsentChangeRequest _build() {
    final _$result =
        _$v ??
        _$ConsentChangeRequest._(
          granted: BuiltValueNullFieldError.checkNotNull(granted, r'ConsentChangeRequest', 'granted'),
          acceptedLegalVersion: acceptedLegalVersion,
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
