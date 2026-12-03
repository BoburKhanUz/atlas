// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_support_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$AppSupportResponse extends AppSupportResponse {
  @override
  final String? email;
  @override
  final String? faqUrl;
  @override
  final String? telegram;

  factory _$AppSupportResponse([void Function(AppSupportResponseBuilder)? updates]) =>
      (AppSupportResponseBuilder()..update(updates))._build();

  _$AppSupportResponse._({this.email, this.faqUrl, this.telegram}) : super._();
  @override
  AppSupportResponse rebuild(void Function(AppSupportResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  AppSupportResponseBuilder toBuilder() => AppSupportResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is AppSupportResponse && email == other.email && faqUrl == other.faqUrl && telegram == other.telegram;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, email.hashCode);
    _$hash = $jc(_$hash, faqUrl.hashCode);
    _$hash = $jc(_$hash, telegram.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'AppSupportResponse')
          ..add('email', email)
          ..add('faqUrl', faqUrl)
          ..add('telegram', telegram))
        .toString();
  }
}

class AppSupportResponseBuilder implements Builder<AppSupportResponse, AppSupportResponseBuilder> {
  _$AppSupportResponse? _$v;

  String? _email;
  String? get email => _$this._email;
  set email(String? email) => _$this._email = email;

  String? _faqUrl;
  String? get faqUrl => _$this._faqUrl;
  set faqUrl(String? faqUrl) => _$this._faqUrl = faqUrl;

  String? _telegram;
  String? get telegram => _$this._telegram;
  set telegram(String? telegram) => _$this._telegram = telegram;

  AppSupportResponseBuilder() {
    AppSupportResponse._defaults(this);
  }

  AppSupportResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _email = $v.email;
      _faqUrl = $v.faqUrl;
      _telegram = $v.telegram;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(AppSupportResponse other) {
    _$v = other as _$AppSupportResponse;
  }

  @override
  void update(void Function(AppSupportResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  AppSupportResponse build() => _build();

  _$AppSupportResponse _build() {
    final _$result = _$v ?? _$AppSupportResponse._(email: email, faqUrl: faqUrl, telegram: telegram);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
