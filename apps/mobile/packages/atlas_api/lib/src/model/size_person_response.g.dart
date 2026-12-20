// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_person_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizePersonResponse extends SizePersonResponse {
  @override
  final SizePerson person;

  factory _$SizePersonResponse([void Function(SizePersonResponseBuilder)? updates]) =>
      (SizePersonResponseBuilder()..update(updates))._build();

  _$SizePersonResponse._({required this.person}) : super._();
  @override
  SizePersonResponse rebuild(void Function(SizePersonResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SizePersonResponseBuilder toBuilder() => SizePersonResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePersonResponse && person == other.person;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, person.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePersonResponse')..add('person', person)).toString();
  }
}

class SizePersonResponseBuilder implements Builder<SizePersonResponse, SizePersonResponseBuilder> {
  _$SizePersonResponse? _$v;

  SizePersonBuilder? _person;
  SizePersonBuilder get person => _$this._person ??= SizePersonBuilder();
  set person(SizePersonBuilder? person) => _$this._person = person;

  SizePersonResponseBuilder() {
    SizePersonResponse._defaults(this);
  }

  SizePersonResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _person = $v.person.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePersonResponse other) {
    _$v = other as _$SizePersonResponse;
  }

  @override
  void update(void Function(SizePersonResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePersonResponse build() => _build();

  _$SizePersonResponse _build() {
    _$SizePersonResponse _$result;
    try {
      _$result = _$v ?? _$SizePersonResponse._(person: person.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'person';
        person.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizePersonResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
