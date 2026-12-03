import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/format/uzbek_date.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';

/// The phone's clock for the birth date picker (tests use a fixed one).
final birthDateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The earliest birth date the server accepts.
final DateTime earliestBirthDate = DateTime(1900);

/// An optional birth date (registration): a field that opens a picker with
/// day, month and year wheels in Uzbek; a cross clears it. The value is a
/// calendar date (local midnight); null when not given.
class BirthDateField extends ConsumerStatefulWidget {
  const BirthDateField({super.key, required this.onChanged, this.enabled = true});

  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  @override
  ConsumerState<BirthDateField> createState() => _BirthDateFieldState();
}

class _BirthDateFieldState extends ConsumerState<BirthDateField> {
  static const _label = 'Tug‘ilgan sana (ixtiyoriy)';
  DateTime? _value;

  void _set(DateTime? v) {
    setState(() => _value = v);
    widget.onChanged(v);
  }

  Future<void> _pick() async {
    final today = ref.read(birthDateClockProvider)();
    final picked = await showBirthDatePicker(context, initial: _value, today: today);
    if (picked != null && mounted) _set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: _label,
      value: value == null ? 'tanlanmagan' : uzbekFullDate(value),
      hint: 'Boshqalarga ko‘rinmaydi.',
      enabled: widget.enabled,
      excludeSemantics: true,
      onTap: widget.enabled ? _pick : null,
      child: InkWell(
        key: const Key('register.birthDate'),
        onTap: widget.enabled ? _pick : null,
        borderRadius: BorderRadius.circular(AtlasRadii.md),
        child: InputDecorator(
          isEmpty: value == null,
          // "(ixtiyoriy)" in the line under it: the label is one line and
          // the whole phrase does not fit a narrow field at a large text size.
          decoration: authFieldDecoration(
            label: 'Tug‘ilgan sana',
            glyph: LucideGlyph.calendar,
            helperText: 'Ixtiyoriy. Boshqalarga ko‘rinmaydi.',
            suffixIcon: value == null || !widget.enabled
                ? null
                : IconButton(
                    key: const Key('register.birthDate.clear'),
                    tooltip: 'Sanani olib tashlash',
                    icon: const LucideIcon(LucideGlyph.x, size: 22, color: AtlasColors.textSecondary),
                    onPressed: () => _set(null),
                  ),
          ).copyWith(enabled: widget.enabled),
          child: Text(value == null ? '' : uzbekFullDate(value), style: text.bodyLarge),
        ),
      ),
    );
  }
}

/// The picker sheet: the date it shows on top, day / month / year wheels,
/// "Tayyor". Returns the chosen date, or null when dismissed. A date after
/// [today] becomes [today]; a day past the month's end becomes its last day.
Future<DateTime?> showBirthDatePicker(BuildContext context, {required DateTime? initial, required DateTime today}) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AtlasColors.background,
      builder: (context) => _BirthDateSheet(
        initial: initial ?? DateTime(today.year - 20),
        today: DateTime(today.year, today.month, today.day),
      ),
    );

class _BirthDateSheet extends StatefulWidget {
  const _BirthDateSheet({required this.initial, required this.today});

  final DateTime initial;
  final DateTime today;

  @override
  State<_BirthDateSheet> createState() => _BirthDateSheetState();
}

class _BirthDateSheetState extends State<_BirthDateSheet> {
  late int _year = widget.initial.year;
  late int _month = widget.initial.month;
  late int _day = widget.initial.day;
  late final _days = FixedExtentScrollController(initialItem: _day - 1);
  late final _months = FixedExtentScrollController(initialItem: _month - 1);
  late final _years = FixedExtentScrollController(initialItem: _year - earliestBirthDate.year);

  @override
  void dispose() {
    _days.dispose();
    _months.dispose();
    _years.dispose();
    super.dispose();
  }

  static int _daysIn(int year, int month) => DateUtils.getDaysInMonth(year, month);

  /// The wheels' date, kept within the month and not after today.
  DateTime get _date {
    final d = DateTime(_year, _month, math.min(_day, _daysIn(_year, _month)));
    return d.isAfter(widget.today) ? widget.today : d;
  }

  void _changed(VoidCallback change) {
    setState(change);
    // February after the 31st: the day wheel now has fewer days.
    final last = _daysIn(_year, _month);
    if (_day > last) {
      _day = last;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_days.hasClients) _days.jumpToItem(last - 1);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final extent = math.max(44.0, scaler.scale(20) * 1.9);
    final years = widget.today.year - earliestBirthDate.year + 1;
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget wheel({
      required Key key,
      required FixedExtentScrollController controller,
      required int count,
      required String Function(int index) label,
      required ValueChanged<int> onSelected,
      required int flex,
    }) => Expanded(
      flex: flex,
      child: ListWheelScrollView.useDelegate(
        key: key,
        controller: controller,
        itemExtent: extent,
        diameterRatio: 1.6,
        physics: const FixedExtentScrollPhysics(),
        onSelectedItemChanged: onSelected,
        childDelegate: ListWheelChildBuilderDelegate(
          childCount: count,
          builder: (context, i) => Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label(i), style: text.titleMedium?.copyWith(color: AtlasColors.ink)),
            ),
          ),
        ),
      ),
    );

    return SingleChildScrollView(
      child: Padding(
        padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md + bottom),
        child: Column(
          key: const Key('birthDate.sheet'),
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Tug‘ilgan sana',
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Semantics(
              liveRegion: true,
              child: Text(
                uzbekFullDate(_date),
                key: const Key('birthDate.value'),
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: AtlasColors.accent, fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            SizedBox(
              height: extent * 5,
              child: Stack(
                children: [
                  // The band of the chosen row.
                  Center(
                    child: Container(
                      height: extent,
                      decoration: BoxDecoration(
                        color: AtlasColors.accentSoft,
                        borderRadius: BorderRadius.circular(AtlasRadii.md),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      wheel(
                        key: const Key('birthDate.day'),
                        controller: _days,
                        count: _daysIn(_year, _month),
                        label: (i) => '${i + 1}',
                        onSelected: (i) => _changed(() => _day = i + 1),
                        flex: 2,
                      ),
                      wheel(
                        key: const Key('birthDate.month'),
                        controller: _months,
                        count: 12,
                        label: (i) => uzbekMonthName(i + 1),
                        onSelected: (i) => _changed(() => _month = i + 1),
                        flex: 4,
                      ),
                      wheel(
                        key: const Key('birthDate.year'),
                        controller: _years,
                        count: years,
                        label: (i) => '${earliestBirthDate.year + i}',
                        onSelected: (i) => _changed(() => _year = earliestBirthDate.year + i),
                        flex: 3,
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
            LooklyPillButton(
              key: const Key('birthDate.done'),
              label: 'Tayyor',
              expand: true,
              onPressed: () => Navigator.pop(context, _date),
            ),
          ],
        ),
      ),
    );
  }
}
