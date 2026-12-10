// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CalendarResponse extends CalendarResponse {
  @override
  final BuiltList<CalendarDay> days;

  factory _$CalendarResponse([void Function(CalendarResponseBuilder)? updates]) =>
      (CalendarResponseBuilder()..update(updates))._build();

  _$CalendarResponse._({required this.days}) : super._();
  @override
  CalendarResponse rebuild(void Function(CalendarResponseBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  CalendarResponseBuilder toBuilder() => CalendarResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CalendarResponse && days == other.days;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, days.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CalendarResponse')..add('days', days)).toString();
  }
}

class CalendarResponseBuilder implements Builder<CalendarResponse, CalendarResponseBuilder> {
  _$CalendarResponse? _$v;

  ListBuilder<CalendarDay>? _days;
  ListBuilder<CalendarDay> get days => _$this._days ??= ListBuilder<CalendarDay>();
  set days(ListBuilder<CalendarDay>? days) => _$this._days = days;

  CalendarResponseBuilder() {
    CalendarResponse._defaults(this);
  }

  CalendarResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _days = $v.days.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CalendarResponse other) {
    _$v = other as _$CalendarResponse;
  }

  @override
  void update(void Function(CalendarResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CalendarResponse build() => _build();

  _$CalendarResponse _build() {
    _$CalendarResponse _$result;
    try {
      _$result = _$v ?? _$CalendarResponse._(days: days.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'days';
        days.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'CalendarResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
