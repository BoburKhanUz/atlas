// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'consents_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$ConsentsResponse extends ConsentsResponse {
  @override
  final BuiltList<Consent> consents;

  factory _$ConsentsResponse([void Function(ConsentsResponseBuilder)? updates]) =>
      (ConsentsResponseBuilder()..update(updates))._build();

  _$ConsentsResponse._({required this.consents}) : super._();
  @override
  ConsentsResponse rebuild(void Function(ConsentsResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  ConsentsResponseBuilder toBuilder() => ConsentsResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is ConsentsResponse && consents == other.consents;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, consents.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'ConsentsResponse')..add('consents', consents)).toString();
  }
}

class ConsentsResponseBuilder implements Builder<ConsentsResponse, ConsentsResponseBuilder> {
  _$ConsentsResponse? _$v;

  ListBuilder<Consent>? _consents;
  ListBuilder<Consent> get consents => _$this._consents ??= ListBuilder<Consent>();
  set consents(ListBuilder<Consent>? consents) => _$this._consents = consents;

  ConsentsResponseBuilder() {
    ConsentsResponse._defaults(this);
  }

  ConsentsResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _consents = $v.consents.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(ConsentsResponse other) {
    _$v = other as _$ConsentsResponse;
  }

  @override
  void update(void Function(ConsentsResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  ConsentsResponse build() => _build();

  _$ConsentsResponse _build() {
    _$ConsentsResponse _$result;
    try {
      _$result = _$v ?? _$ConsentsResponse._(consents: consents.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'consents';
        consents.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'ConsentsResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
