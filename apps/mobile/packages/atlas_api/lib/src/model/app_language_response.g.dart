// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_language_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppLanguageResponse extends AppLanguageResponse {
  @override
  final String? country;
  @override
  final Language? language;

  factory _$AppLanguageResponse([void Function(AppLanguageResponseBuilder)? updates]) =>
      (AppLanguageResponseBuilder()..update(updates))._build();

  _$AppLanguageResponse._({this.country, this.language}) : super._();
  @override
  AppLanguageResponse rebuild(void Function(AppLanguageResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppLanguageResponseBuilder toBuilder() => AppLanguageResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppLanguageResponse && country == other.country && language == other.language;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, country.hashCode);
    _$hash = $jc(_$hash, language.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppLanguageResponse')
          ..add('country', country)
          ..add('language', language))
        .toString();
  }
}

class AppLanguageResponseBuilder implements Builder<AppLanguageResponse, AppLanguageResponseBuilder> {
  _$AppLanguageResponse? _$v;

  String? _country;
  String? get country => _$this._country;
  set country(String? country) => _$this._country = country;

  Language? _language;
  Language? get language => _$this._language;
  set language(Language? language) => _$this._language = language;

  AppLanguageResponseBuilder() {
    AppLanguageResponse._defaults(this);
  }

  AppLanguageResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _country = $v.country;
      _language = $v.language;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppLanguageResponse other) {
    _$v = other as _$AppLanguageResponse;
  }

  @override
  void update(void Function(AppLanguageResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppLanguageResponse build() => _build();

  _$AppLanguageResponse _build() {
    final _$result = _$v ?? _$AppLanguageResponse._(country: country, language: language);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
