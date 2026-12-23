// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'payme_response_error.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$PaymeResponseError extends PaymeResponseError {
  @override
  final int code;
  @override
  final PaymeResponseErrorMessage message;
  @override
  final String? data;

  factory _$PaymeResponseError([void Function(PaymeResponseErrorBuilder)? updates]) =>
      (PaymeResponseErrorBuilder()..update(updates))._build();

  _$PaymeResponseError._({required this.code, required this.message, this.data}) : super._();
  @override
  PaymeResponseError rebuild(void Function(PaymeResponseErrorBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  PaymeResponseErrorBuilder toBuilder() => PaymeResponseErrorBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is PaymeResponseError && code == other.code && message == other.message && data == other.data;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, code.hashCode);
    _$hash = $jc(_$hash, message.hashCode);
    _$hash = $jc(_$hash, data.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'PaymeResponseError')
          ..add('code', code)
          ..add('message', message)
          ..add('data', data))
        .toString();
  }
}

class PaymeResponseErrorBuilder implements Builder<PaymeResponseError, PaymeResponseErrorBuilder> {
  _$PaymeResponseError? _$v;

  int? _code;
  int? get code => _$this._code;
  set code(int? code) => _$this._code = code;

  PaymeResponseErrorMessageBuilder? _message;
  PaymeResponseErrorMessageBuilder get message => _$this._message ??= PaymeResponseErrorMessageBuilder();
  set message(PaymeResponseErrorMessageBuilder? message) => _$this._message = message;

  String? _data;
  String? get data => _$this._data;
  set data(String? data) => _$this._data = data;

  PaymeResponseErrorBuilder() {
    PaymeResponseError._defaults(this);
  }

  PaymeResponseErrorBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _code = $v.code;
      _message = $v.message.toBuilder();
      _data = $v.data;
      _$v = null;
    }
    return this;
  }

  @override
  void replace(PaymeResponseError other) {
    _$v = other as _$PaymeResponseError;
  }

  @override
  void update(void Function(PaymeResponseErrorBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  PaymeResponseError build() => _build();

  _$PaymeResponseError _build() {
    _$PaymeResponseError _$result;
    try {
      _$result =
          _$v ??
          _$PaymeResponseError._(
            code: BuiltValueNullFieldError.checkNotNull(code, r'PaymeResponseError', 'code'),
            message: message.build(),
            data: data,
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'message';
        message.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'PaymeResponseError', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
