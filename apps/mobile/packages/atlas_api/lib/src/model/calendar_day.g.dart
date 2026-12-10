// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'calendar_day.dart';

// **************************************************************************
// BuiltValueGenerator
// **************************************************************************

class _$CalendarDay extends CalendarDay {
  @override
  final Date date;
  @override
  final bool worn;
  @override
  final OutfitSummary outfit;

  factory _$CalendarDay([void Function(CalendarDayBuilder)? updates]) =>
      (CalendarDayBuilder()..update(updates))._build();

  _$CalendarDay._({required this.date, required this.worn, required this.outfit}) : super._();
  @override
  CalendarDay rebuild(void Function(CalendarDayBuilder) updates) => (toBuilder()..update(updates)).build();

  @override
  CalendarDayBuilder toBuilder() => CalendarDayBuilder()..replace(this);

  @override
  bool operator ==(Object other) {
    if (identical(other, this)) return true;
    return other is CalendarDay && date == other.date && worn == other.worn && outfit == other.outfit;
  }

  @override
  int get hashCode {
    var _$hash = 0;
    _$hash = $jc(_$hash, date.hashCode);
    _$hash = $jc(_$hash, worn.hashCode);
    _$hash = $jc(_$hash, outfit.hashCode);
    _$hash = $jf(_$hash);
    return _$hash;
  }

  @override
  String toString() {
    return (newBuiltValueToStringHelper(r'CalendarDay')
          ..add('date', date)
          ..add('worn', worn)
          ..add('outfit', outfit))
        .toString();
  }
}

class CalendarDayBuilder implements Builder<CalendarDay, CalendarDayBuilder> {
  _$CalendarDay? _$v;

  Date? _date;
  Date? get date => _$this._date;
  set date(Date? date) => _$this._date = date;

  bool? _worn;
  bool? get worn => _$this._worn;
  set worn(bool? worn) => _$this._worn = worn;

  OutfitSummaryBuilder? _outfit;
  OutfitSummaryBuilder get outfit => _$this._outfit ??= OutfitSummaryBuilder();
  set outfit(OutfitSummaryBuilder? outfit) => _$this._outfit = outfit;

  CalendarDayBuilder() {
    CalendarDay._defaults(this);
  }

  CalendarDayBuilder get _$this {
    final $v = _$v;
    if ($v != null) {
      _date = $v.date;
      _worn = $v.worn;
      _outfit = $v.outfit.toBuilder();
      _$v = null;
    }
    return this;
  }

  @override
  void replace(CalendarDay other) {
    _$v = other as _$CalendarDay;
  }

  @override
  void update(void Function(CalendarDayBuilder)? updates) {
    if (updates != null) updates(this);
  }

  @override
  CalendarDay build() => _build();

  _$CalendarDay _build() {
    _$CalendarDay _$result;
    try {
      _$result =
          _$v ??
          _$CalendarDay._(
            date: BuiltValueNullFieldError.checkNotNull(date, r'CalendarDay', 'date'),
            worn: BuiltValueNullFieldError.checkNotNull(worn, r'CalendarDay', 'worn'),
            outfit: outfit.build(),
          );
    } catch (_) {
      late String _$failedField;
      try {
        _$failedField = 'outfit';
        outfit.build();
      } catch (e) {
        throw BuiltValueNestedFieldError(r'CalendarDay', _$failedField, e.toString());
      }
      rethrow;
    }
    replace(_$result);
    return _$result;
  }
}

// ignore_for_file: deprecated_member_use_from_same_package,type=lint
