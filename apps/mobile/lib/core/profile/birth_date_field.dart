import 'dart:math' as math;

import 'package:flutter/semantics.dart' show CustomSemanticsAction;
import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../format/app_date.dart';
import '../l10n/l10n.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';
import 'birth_date_rules.dart';
import 'providers.dart';

/// Lookly is for people of 13 or older (owner decision, 2026-12-03); the
/// server refuses a younger birth date with the same words.
String get tooYoungMessage => AppStrings.current.birthTooYoung;

/// An optional birth date (registration, the profile): a field that opens a
/// picker with day, month and year wheels in Uzbek; a cross clears it. The
/// value is a calendar date (local midnight); null when not given; the form
/// holds it ([value], [onChanged]). A date of someone under 13 is said
/// under the field ([tooYoungMessage]) unless it is the one already
/// [accepted]; the form checks it with [tooYoungToSend] before sending. Its keys start with [keyPrefix] (`<prefix>.birthDate`,
/// `<prefix>.birthDate.clear`). The name stands above the field, so it wraps
/// instead of being cut at a large text size: on registration's page
/// (`design/m8-register-short.jpg`) a white field with a hint, as the
/// e-mail and password above it; with [titled] (the profile editor's cards)
/// a lilac field, as "Ism" there.
class BirthDateField extends ConsumerWidget {
  const BirthDateField({
    super.key,
    required this.keyPrefix,
    required this.value,
    required this.onChanged,
    this.enabled = true,
    this.errorText,
    this.titled = false,
    this.accepted,
  });

  final String keyPrefix;
  final bool titled;

  /// The date the server already holds (the profile editor): not judged
  /// again, so the under-13 message never shows for it.
  final DateTime? accepted;
  final DateTime? value;
  final ValueChanged<DateTime?> onChanged;
  final bool enabled;

  /// The server's refusal of the date, when it has one (shown when the
  /// date itself is old enough).
  final String? errorText;

  static String get _label => AppStrings.current.birthLabelOptional;

  Future<void> _pick(BuildContext context, WidgetRef ref) async {
    final today = tashkentToday(ref.read(birthDateClockProvider)());
    final picked = await showBirthDatePicker(context, initial: value, today: today);
    if (picked != null && context.mounted) onChanged(picked);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = this.value;
    final text = Theme.of(context).textTheme;
    final tooYoung = tooYoungToSend(value, tashkentToday(ref.watch(birthDateClockProvider)()), accepted: accepted);
    return Semantics(
      button: true,
      label: _label,
      value: value == null ? context.l10n.birthNotChosenValue : fullDate(value),
      hint: tooYoung ? tooYoungMessage : errorText ?? context.l10n.birthHidden,
      enabled: enabled,
      excludeSemantics: true,
      onTap: enabled ? () => _pick(context, ref) : null,
      // The cross is inside the excluded part: its action is offered here.
      customSemanticsActions: value == null || !enabled
          ? null
          : {CustomSemanticsAction(label: context.l10n.birthClear): () => onChanged(null)},
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (titled)
            Text(context.l10n.birthLabel, style: text.bodyLarge?.copyWith(color: context.palette.textSecondary))
          else
            AuthFieldLabel(_label),
          const SizedBox(height: AtlasSpacing.xs),
          _field(context, ref, value, tooYoung, text),
        ],
      ),
    );
  }

  Widget _field(BuildContext context, WidgetRef ref, DateTime? value, bool tooYoung, TextTheme text) {
    final clear = value == null || !enabled
        ? null
        : IconButton(
            key: Key('$keyPrefix.birthDate.clear'),
            tooltip: context.l10n.birthClear,
            icon: LucideIcon(LucideGlyph.x, size: 22, color: context.palette.textSecondary),
            onPressed: () => onChanged(null),
          );
    final decoration = titled
        ? _titledDecoration(context, clear, empty: value == null)
        : authFieldDecoration(
            glyph: LucideGlyph.calendar,
            // Only while empty: hidden behind a date it would still be laid
            // out (and split) beside the clear button at a large text size.
            hintText: value == null ? context.l10n.birthPick : null,
            helperText: context.l10n.birthHidden,
            suffixIcon: clear,
          );
    return InkWell(
      key: Key('$keyPrefix.birthDate'),
      onTap: enabled ? () => _pick(context, ref) : null,
      borderRadius: BorderRadius.circular(AtlasRadii.md),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: decoration.copyWith(
          enabled: enabled,
          errorText: tooYoung ? tooYoungMessage : errorText,
          errorMaxLines: 3,
        ),
        child: Text(
          value == null ? '' : fullDate(value),
          style: titled
              ? text.bodyLarge?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w600)
              : text.bodyLarge,
        ),
      ),
    );
  }

  static String get _helper => AppStrings.current.birthHelper;

  /// The profile editor's field: lilac, no border, as its name field.
  /// The hint only while empty: hidden behind a date it would still be laid
  /// out (and split) beside the clear button at a large text size.
  static InputDecoration _titledDecoration(BuildContext context, Widget? clear, {required bool empty}) =>
      InputDecoration(
        hintText: empty ? AppStrings.current.birthNotChosen : null,
        helperText: _helper,
        helperMaxLines: 3,
        filled: true,
        fillColor: context.palette.lilac,
        border: const OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
        enabledBorder: const OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
        disabledBorder: const OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
        prefixIcon: Align(
          widthFactor: 1,
          heightFactor: 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
            child: LucideIcon(LucideGlyph.calendar, size: 22, color: context.palette.textSecondary),
          ),
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        suffixIcon: clear,
      );
}

/// The picker sheet: the date it shows on top, day / month / year wheels,
/// "Tayyor". Returns the chosen date, or null when dismissed. A date after
/// [today] becomes [today]; a day past the month's end becomes its last day.
Future<DateTime?> showBirthDatePicker(BuildContext context, {required DateTime? initial, required DateTime today}) =>
    showModalBottomSheet<DateTime>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.palette.background,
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
          child: Text(label(i), style: text.titleMedium?.copyWith(color: context.palette.ink)),
        ),
      );
      void step(int by) {
        final to = controller.selectedItem + by;
        // Reduced motion: the wheel jumps rather than spins.
        if (AtlasMotion.enabled(context)) {
          controller.animateToItem(to, duration: AtlasMotion.fast, curve: Curves.easeOut);
        } else {
          controller.jumpToItem(to);
        }
      }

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
              context.l10n.birthLabel,
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            Semantics(
              liveRegion: true,
              child: Text(
                fullDate(_date),
                key: const Key('birthDate.value'),
                textAlign: TextAlign.center,
                style: text.bodyLarge?.copyWith(color: context.palette.accent, fontWeight: FontWeight.w700),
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
                        color: context.palette.accentSoft,
                        borderRadius: BorderRadius.circular(AtlasRadii.md),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      wheel(
                        key: const Key('birthDate.day'),
                        name: context.l10n.birthDay,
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
                        name: context.l10n.birthMonth,
                        controller: _months,
                        count: 12,
                        loop: true,
                        selected: _month - 1,
                        label: (i) => monthName(i + 1),
                        onSelected: (i) => _changed(() => _month = i + 1),
                        flex: 4,
                      ),
                      wheel(
                        key: const Key('birthDate.year'),
                        name: context.l10n.birthYear,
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
              label: context.l10n.commonDone,
              expand: true,
              onPressed: () => Navigator.pop(context, _date),
            ),
          ],
        ),
      ),
    );
  }
}
