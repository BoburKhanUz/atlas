// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'size_people_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$SizePeopleResponse extends SizePeopleResponse {
  @override
  final BuiltList<SizePerson> people;

  factory _$SizePeopleResponse([void Function(SizePeopleResponseBuilder)? updates]) =>
      (SizePeopleResponseBuilder()..update(updates))._build();

  _$SizePeopleResponse._({required this.people}) : super._();
  @override
  SizePeopleResponse rebuild(void Function(SizePeopleResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  SizePeopleResponseBuilder toBuilder() => SizePeopleResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is SizePeopleResponse && people == other.people;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, people.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'SizePeopleResponse')..add('people', people)).toString();
  }
}

class SizePeopleResponseBuilder implements Builder<SizePeopleResponse, SizePeopleResponseBuilder> {
  _$SizePeopleResponse? _$v;

  ListBuilder<SizePerson>? _people;
  ListBuilder<SizePerson> get people => _$this._people ??= ListBuilder<SizePerson>();
  set people(ListBuilder<SizePerson>? people) => _$this._people = people;

  SizePeopleResponseBuilder() {
    SizePeopleResponse._defaults(this);
  }

  SizePeopleResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _people = $v.people.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(SizePeopleResponse other) {
    _$v = other as _$SizePeopleResponse;
  }

  @override
  void update(void Function(SizePeopleResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  SizePeopleResponse build() => _build();

  _$SizePeopleResponse _build() {
    _$SizePeopleResponse _$result;
    try {
      _$result = _$v ?? _$SizePeopleResponse._(people: people.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'people';
        people.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'SizePeopleResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
