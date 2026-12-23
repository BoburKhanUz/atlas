// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payme_response_error_message.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaymeResponseErrorMessage extends PaymeResponseErrorMessage {
  @override
  final String ru;
  @override
  final String uz;
  @override
  final String en;

  factory _$PaymeResponseErrorMessage([void Function(PaymeResponseErrorMessageBuilder)? updates]) =>
      (PaymeResponseErrorMessageBuilder()..update(updates))._build();

  _$PaymeResponseErrorMessage._({required this.ru, required this.uz, required this.en}) : super._();
  @override
  PaymeResponseErrorMessage rebuild(void Function(PaymeResponseErrorMessageBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PaymeResponseErrorMessageBuilder toBuilder() => PaymeResponseErrorMessageBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymeResponseErrorMessage && ru == other.ru && uz == other.uz && en == other.en;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, ru.hashCode);
    _$hash = $jc(_$hash, uz.hashCode);
    _$hash = $jc(_$hash, en.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymeResponseErrorMessage')
          ..add('ru', ru)
          ..add('uz', uz)
          ..add('en', en))
        .toString();
  }
}

class PaymeResponseErrorMessageBuilder implements Builder<PaymeResponseErrorMessage, PaymeResponseErrorMessageBuilder> {
  _$PaymeResponseErrorMessage? _$v;

  String? _ru;
  String? get ru => _$this._ru;
  set ru(String? ru) => _$this._ru = ru;

  String? _uz;
  String? get uz => _$this._uz;
  set uz(String? uz) => _$this._uz = uz;

  String? _en;
  String? get en => _$this._en;
  set en(String? en) => _$this._en = en;

  PaymeResponseErrorMessageBuilder() {
    PaymeResponseErrorMessage._defaults(this);
  }

  PaymeResponseErrorMessageBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _ru = $v.ru;
      _uz = $v.uz;
      _en = $v.en;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymeResponseErrorMessage other) {
    _$v = other as _$PaymeResponseErrorMessage;
  }

  @override
  void update(void Function(PaymeResponseErrorMessageBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymeResponseErrorMessage build() => _build();

  _$PaymeResponseErrorMessage _build() {
    final _$result =
        _$v ??
        _$PaymeResponseErrorMessage._(
          ru: BuiltValueNullFieldError.checkNotNull(ru, r'PaymeResponseErrorMessage', 'ru'),
          uz: BuiltValueNullFieldError.checkNotNull(uz, r'PaymeResponseErrorMessage', 'uz'),
          en: BuiltValueNullFieldError.checkNotNull(en, r'PaymeResponseErrorMessage', 'en'),
        );
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
