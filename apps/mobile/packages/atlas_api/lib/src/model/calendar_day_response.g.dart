// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_day_response.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CalendarDayResponse extends CalendarDayResponse {
  @override
  final CalendarDay day;

  factory _$CalendarDayResponse([void Function(CalendarDayResponseBuilder)? updates]) =>
      (CalendarDayResponseBuilder()..update(updates))._build();

  _$CalendarDayResponse._({required this.day}) : super._();
  @override
  CalendarDayResponse rebuild(void Function(CalendarDayResponseBuilder) updates) =>
      (toBuilder()..update(updates)).build();

  @override
  CalendarDayResponseBuilder toBuilder() => CalendarDayResponseBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CalendarDayResponse && day == other.day;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, day.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CalendarDayResponse')..add('day', day)).toString();
  }
}

class CalendarDayResponseBuilder implements Builder<CalendarDayResponse, CalendarDayResponseBuilder> {
  _$CalendarDayResponse? _$v;

  CalendarDayBuilder? _day;
  CalendarDayBuilder get day => _$this._day ??= CalendarDayBuilder();
  set day(CalendarDayBuilder? day) => _$this._day = day;

  CalendarDayResponseBuilder() {
    CalendarDayResponse._defaults(this);
  }

  CalendarDayResponseBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _day = $v.day.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CalendarDayResponse other) {
    _$v = other as _$CalendarDayResponse;
  }

  @override
  void update(void Function(CalendarDayResponseBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CalendarDayResponse build() => _build();

  _$CalendarDayResponse _build() {
    _$CalendarDayResponse _$result;
    try {
      _$result = _$v ?? _$CalendarDayResponse._(day: day.build());
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'day';
        day.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'CalendarDayResponse', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
