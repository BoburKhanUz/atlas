import 'dart:math' as math;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/format/uzbek_date.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';

/// The clock for the birth date picker (tests use a fixed one).
final birthDateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// Today in Tashkent (UTC+5, no daylight saving): the server refuses a birth
/// date after it, whatever the phone's time zone.
DateTime tashkentToday(DateTime now) {
  final t = now.toUtc().add(const Duration(hours: 5));
  return DateTime(t.year, t.month, t.day);
}

/// The earliest birth date the server accepts.
final DateTime earliestBirthDate = DateTime(1900);

/// Lookly is for people of 13 or older (owner decision, 2026-12-03); the
/// server refuses a younger birth date with the same words.
const tooYoungMessage = 'Lookly’dan 13 yoshdan boshlab foydalanish mumkin.';

/// Whether someone born on [birth] is 13 on [today] (calendar dates), as the
/// server judges it: the age goes up on the month and day of birth, so
/// someone born on 29 February is 13 on 1 March in a year without one.
bool oldEnough(DateTime birth, DateTime today) {
  final latest = (today.year - 13, today.month, today.day);
  if (birth.year != latest.$1) return birth.year < latest.$1;
  if (birth.month != latest.$2) return birth.month < latest.$2;
  return birth.day <= latest.$3;
}

/// An optional birth date (registration): a field that opens a picker with
/// day, month and year wheels in Uzbek; a cross clears it. The value is a
/// calendar date (local midnight); null when not given. A date of someone
/// under 13 is said under the field ([tooYoungMessage]); the form checks it
/// with [oldEnough] before sending.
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
    final today = tashkentToday(ref.read(birthDateClockProvider)());
    final picked = await showBirthDatePicker(context, initial: _value, today: today);
    if (picked != null && mounted) _set(picked);
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final text = Theme.of(context).textTheme;
    final tooYoung = value != null && !oldEnough(value, tashkentToday(ref.watch(birthDateClockProvider)()));
    return Semantics(
      button: true,
      label: _label,
      value: value == null ? 'tanlanmagan' : uzbekFullDate(value),
      hint: tooYoung ? tooYoungMessage : 'Boshqalarga ko‘rinmaydi.',
      enabled: widget.enabled,
      excludeSemantics: true,
      onTap: widget.enabled ? _pick : null,
      // The cross is inside the excluded part: its action is offered here.
      customSemanticsActions: value == null || !widget.enabled
          ? null
          : {const CustomSemanticsAction(label: 'Sanani olib tashlash'): () => _set(null)},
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
          ).copyWith(enabled: widget.enabled, errorText: tooYoung ? tooYoungMessage : null, errorMaxLines: 3),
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
  // Day and month wheels loop (after 31 comes 1, after dekabr yanvar): a
  // wheel item is a value's index plus any multiple of the count.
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

  int get _dayCount => _daysIn(_year, _month);
  int get _yearCount => widget.today.year - earliestBirthDate.year + 1;

  /// The wheels' date, not after today.
  DateTime get _date {
    final d = DateTime(_year, _month, _day);
    return d.isAfter(widget.today) ? widget.today : d;
  }

  void _changed(VoidCallback change) {
    final before = _dayCount;
    setState(change);
    HapticFeedback.selectionClick();
    final count = _dayCount;
    if (count == before) return;
    // Another month length: the day stays (or becomes the month's last), and
    // the looping wheel is moved to show it under the new count.
    if (_day > count) _day = count;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_days.hasClients) return;
      final item = _days.selectedItem;
      final target = item - item % count + _day - 1;
      if (target != item) _days.jumpToItem(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final extent = math.max(44.0, scaler.scale(20) * 1.9);
    final bottom = MediaQuery.paddingOf(context).bottom;

    Widget wheel({
      required Key key,
      required String name,
      required FixedExtentScrollController controller,
      required int count,
      required bool loop,
      required int selected,
      required String Function(int index) label,
      required ValueChanged<int> onSelected,
      required int flex,
    }) {
      Widget item(int i) => Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(label(i), style: text.titleMedium?.copyWith(color: AtlasColors.ink)),
        ),
      );
      void step(int by) => controller.animateToItem(
        controller.selectedItem + by,
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
      );
      final canUp = loop || selected < count - 1;
      final canDown = loop || selected > 0;
      return Expanded(
        flex: flex,
        // Read out as "Oy, mart"; swipe up or down to change it.
        child: Semantics(
          container: true,
          label: name,
          value: label(selected),
          increasedValue: canUp ? label((selected + 1) % count) : null,
          decreasedValue: canDown ? label((selected - 1) % count) : null,
          onIncrease: canUp ? () => step(1) : null,
          onDecrease: canDown ? () => step(-1) : null,
          child: ExcludeSemantics(
            child: ListWheelScrollView.useDelegate(
              key: key,
              controller: controller,
              itemExtent: extent,
              diameterRatio: 1.6,
              overAndUnderCenterOpacity: 0.45,
              physics: const FixedExtentScrollPhysics(),
              onSelectedItemChanged: (i) => onSelected(i % count),
              childDelegate: loop
                  ? ListWheelChildLoopingListDelegate(children: [for (var i = 0; i < count; i++) item(i)])
                  : ListWheelChildBuilderDelegate(childCount: count, builder: (context, i) => item(i)),
            ),
          ),
        ),
      );
    }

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
                        name: 'Kun',
                        controller: _days,
                        count: _dayCount,
                        loop: true,
                        selected: _day - 1,
                        label: (i) => '${i + 1}',
                        onSelected: (i) => _changed(() => _day = i + 1),
                        flex: 2,
                      ),
                      wheel(
                        key: const Key('birthDate.month'),
                        name: 'Oy',
                        controller: _months,
                        count: 12,
                        loop: true,
                        selected: _month - 1,
                        label: (i) => uzbekMonthName(i + 1),
                        onSelected: (i) => _changed(() => _month = i + 1),
                        flex: 4,
                      ),
                      wheel(
                        key: const Key('birthDate.year'),
                        name: 'Yil',
                        controller: _years,
                        count: _yearCount,
                        loop: false,
                        selected: _year - earliestBirthDate.year,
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
