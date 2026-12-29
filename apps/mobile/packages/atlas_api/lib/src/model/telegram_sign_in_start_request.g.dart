// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'telegram_sign_in_start_request.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$TelegramSignInStartRequest extends TelegramSignInStartRequest {
  @override
  final Language? language;

  factory _$TelegramSignInStartRequest([void Function(TelegramSignInStartRequestBuilder)? updates]) =>
      (TelegramSignInStartRequestBuilder()..update(updates))._build();

  _$TelegramSignInStartRequest._({this.language}) : super._();
  @override
  TelegramSignInStartRequest rebuild(void Function(TelegramSignInStartRequestBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  TelegramSignInStartRequestBuilder toBuilder() => TelegramSignInStartRequestBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is TelegramSignInStartRequest && language == other.language;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, language.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'TelegramSignInStartRequest')..add('language', language)).toString();
  }
}

class TelegramSignInStartRequestBuilder
    implements Builder<TelegramSignInStartRequest, TelegramSignInStartRequestBuilder> {
  _$TelegramSignInStartRequest? _$v;

  Language? _language;
  Language? get language => _$this._language;
  set language(Language? language) => _$this._language = language;

  TelegramSignInStartRequestBuilder() {
    TelegramSignInStartRequest._defaults(this);
  }

  TelegramSignInStartRequestBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _language = $v.language;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(TelegramSignInStartRequest other) {
    _$v = other as _$TelegramSignInStartRequest;
  }

  @override
  void update(void Function(TelegramSignInStartRequestBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  TelegramSignInStartRequest build() => _build();

  _$TelegramSignInStartRequest _build() {
    final _$result = _$v ?? _$TelegramSignInStartRequest._(language: language);
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
