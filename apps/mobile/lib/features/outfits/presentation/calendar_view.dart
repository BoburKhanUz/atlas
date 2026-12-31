import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/calendar.dart';
import '../domain/outfit.dart';
import '../domain/outfit_title.dart';
import '../providers.dart';
import 'calendar_controller.dart';
import 'outfit_images.dart';
import 'outfit_list_controller.dart';

/// "Dekabr 2026".
String _monthTitle(CalendarDate m) => monthTitle(m.year, m.month);

DateTime _local(CalendarDate d) => DateTime(d.year, d.month, d.day);

/// The Kalendar tab (docs/plan/G3.md): one month, Monday first; a day with
/// an outfit shows its first picture, a tick when it was worn; today is
/// ringed. Tapping a day opens its sheet.
class CalendarTab extends ConsumerWidget {
  const CalendarTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(calendarControllerProvider);
    final c = ref.read(calendarControllerProvider.notifier);
    // A day tapped in Home's week: its month, then its sheet once it is read.
    final wanted = ref.watch(calendarDayProvider);
    if (wanted != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!context.mounted || ref.read(calendarDayProvider) != wanted) return;
        final asked = ref.read(calendarDayProvider.notifier);
        if (!TickerMode.valuesOf(context).enabled) {
          asked.done(); // the user went elsewhere: no sheet later, unasked
          return;
        }
        switch (c.openMonthOf(wanted)) {
          case CalendarStatus.loading:
            break;
          case CalendarStatus.failed:
            asked.done();
          case CalendarStatus.ready:
            asked.done();
            unawaited(showDaySheet(context, wanted));
        }
      });
    }
    Widget boxed(Widget child) => SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
      sliver: SliverToBoxAdapter(child: child),
    );
    if (s.status == CalendarStatus.failed) {
      return boxed(
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 420),
          child: switch (s.failure) {
            NoNetworkFailure() => OfflineStateView(onRetry: c.refresh),
            // The owner made the calendar Premium-only (B11): no retry.
            final f? when f.needsPremium => PremiumStateView(message: f.userMessage),
            final f => ErrorStateView(message: f?.userMessage ?? context.l10n.commonLoadFailed, onRetry: c.refresh),
          },
        ),
      );
    }
    return boxed(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (s.status == CalendarStatus.ready && s.failure != null)
            RefreshFailedBanner(message: s.failure!.userMessage, onRetry: c.refresh),
          LooklyCard(
            key: const Key('calendar.month'),
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.sm, AtlasSpacing.xs, AtlasSpacing.sm, AtlasSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MonthBar(
                  title: _monthTitle(s.month),
                  onPrevious: c.previousMonth,
                  onNext: s.canGoForward ? c.nextMonth : null,
                ),
                const SizedBox(height: AtlasSpacing.xs),
                if (s.status == CalendarStatus.loading)
                  const SizedBox(height: 300, child: LoadingView())
                else
                  _Grid(state: s, onExpired: c.refreshImages, onTap: (d) => showDaySheet(context, d)),
              ],
            ),
          ),
          const SizedBox(height: AtlasSpacing.sm),
          Text(
            context.l10n.calendarHint,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.title, required this.onPrevious, required this.onNext});
  final String title;
  final VoidCallback onPrevious;

  /// Null on the last month a plan can reach.
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget arrow(LucideGlyph glyph, String label, VoidCallback? onTap, Key key) => Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkResponse(
        key: key,
        onTap: onTap,
        radius: 24,
        child: SizedBox.square(
          dimension: 48,
          child: Center(
            child: LucideIcon(glyph, color: onTap == null ? context.palette.textDisabled : context.palette.accent),
          ),
        ),
      ),
    );
    return Row(
      children: [
        arrow(LucideGlyph.chevronLeft, context.l10n.calendarPrevious, onPrevious, const Key('calendar.previous')),
        Expanded(
          child: Semantics(
            header: true,
            liveRegion: true,
            child: Text(
              title,
              key: const Key('calendar.title'),
              textAlign: TextAlign.center,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 20),
            ),
          ),
        ),
        arrow(LucideGlyph.chevronRight, context.l10n.calendarNext, onNext, const Key('calendar.next')),
      ],
    );
  }
}

class _Grid extends StatelessWidget {
  const _Grid({required this.state, required this.onExpired, required this.onTap});
  final CalendarState state;
  final VoidCallback onExpired;
  final ValueChanged<CalendarDate> onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cells = monthGrid(state.month);
    final heads = text.labelMedium?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w700);
    return LayoutBuilder(
      builder: (context, box) {
        const gap = 4.0;
        final width = (box.maxWidth - 6 * gap) / 7;
        return Column(
          children: [
            ExcludeSemantics(
              child: Row(
                children: [
                  for (final (i, h) in context.l10n.calendarWeekdays.split(' ').indexed) ...[
                    if (i > 0) const SizedBox(width: gap),
                    SizedBox(
                      width: width,
                      child: Text(h, textAlign: TextAlign.center, maxLines: 1, softWrap: false, style: heads),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            for (var row = 0; row < cells.length; row += 7) ...[
              if (row > 0) const SizedBox(height: gap),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (var i = row; i < row + 7; i++) ...[
                    if (i > row) const SizedBox(width: gap),
                    SizedBox(
                      width: width,
                      child: switch (cells[i]) {
                        final day? => _DayCell(
                          date: day,
                          today: state.today,
                          entry: state.days[day],
                          busy: state.busy == day,
                          width: width,
                          onExpired: onExpired,
                          onTap: () => onTap(day),
                        ),
                        null => const SizedBox.shrink(),
                      },
                    ),
                  ],
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _DayCell extends StatelessWidget {
  const _DayCell({
    required this.date,
    required this.today,
    required this.entry,
    required this.busy,
    required this.width,
    required this.onExpired,
    required this.onTap,
  });
  final CalendarDate date;
  final CalendarDate today;
  final CalendarEntry? entry;
  final bool busy;
  final double width;
  final VoidCallback onExpired;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final scaler = MediaQuery.textScalerOf(context);
    final isToday = date == today;
    final open = CalendarWindow.canChange(date, today);
    final entry = this.entry;
    final picture = width - 8;
    final numberStyle = text.labelLarge?.copyWith(
      fontWeight: isToday ? FontWeight.w800 : FontWeight.w600,
      color: isToday
          ? context.palette.accent
          : open || entry != null
          ? context.palette.ink
          // A day that cannot be changed: still information, so read at 4.5:1.
          : context.palette.textSecondary,
      fontSize: 13,
    );
    final spoken = [
      weekdayDate(_local(date)),
      if (isToday) context.l10n.calendarSpokenToday,
      if (entry != null) ...[
        outfitTitle(entry.outfit),
        entry.worn ? context.l10n.calendarSpokenWorn : context.l10n.calendarSpokenPlanned,
      ],
    ].join(', ');
    return Semantics(
      button: true,
      label: spoken,
      excludeSemantics: true,
      onTap: onTap,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('calendar.day.$date'),
          borderRadius: AtlasRadii.field,
          onTap: onTap,
          child: Ink(
            decoration: BoxDecoration(
              color: entry == null ? null : context.palette.lilac,
              borderRadius: AtlasRadii.field,
              border: isToday ? Border.all(color: context.palette.accentVivid, width: 2) : null,
            ),
            child: ConstrainedBox(
              // At least a 48 pt tap target, whatever the column width.
              constraints: BoxConstraints(minHeight: math.max(48, scaler.scale(16) + 8 + picture * 0.9)),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('${date.day}', maxLines: 1, softWrap: false, style: numberStyle),
                    if (entry != null) ...[
                      const SizedBox(height: 2),
                      SizedBox(
                        width: picture,
                        height: picture * 0.9,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Positioned.fill(
                              child: busy
                                  ? const Center(
                                      child: SizedBox.square(
                                        dimension: 16,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      ),
                                    )
                                  : StoredItemImage(
                                      image: entry.outfit.items.firstOrNull?.image,
                                      onExpired: onExpired,
                                      fit: BoxFit.contain,
                                    ),
                            ),
                            if (entry.worn)
                              Positioned(
                                right: -3,
                                bottom: -3,
                                child: Container(
                                  key: Key('calendar.worn.$date'),
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    color: context.palette.accentBright,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Center(
                                    child: LucideIcon(LucideGlyph.check, size: 11, color: context.palette.onAccent),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Opens [date]'s sheet over the calendar.
Future<void> showDaySheet(BuildContext context, CalendarDate date) {
  unawaited(HapticFeedback.selectionClick());
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    // Over the whole app: the tab bar would cover the sheet's buttons.
    useRootNavigator: true,
    backgroundColor: context.palette.surface,
    barrierColor: context.palette.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => DaySheet(date: date),
  );
}

/// One day: its outfit with "Kiydim", "Almashtirish" and "Olib tashlash",
/// or "Obraz tanlash"; read-only outside the windows. Choosing lists the
/// saved outfits in the same sheet.
class DaySheet extends ConsumerStatefulWidget {
  const DaySheet({super.key, required this.date});
  final CalendarDate date;

  @override
  ConsumerState<DaySheet> createState() => _DaySheetState();
}

class _DaySheetState extends ConsumerState<DaySheet> {
  bool _choosing = false;
  String? _error;

  Future<void> _run(Future<ApiFailure?> Function(CalendarController c) change, {bool confirm = false}) async {
    setState(() => _error = null);
    final failure = await change(ref.read(calendarControllerProvider.notifier));
    if (!mounted) return;
    if (failure == null && confirm) unawaited(HapticFeedback.mediumImpact());
    setState(() {
      _error = failure?.userMessage;
      if (failure == null) _choosing = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(calendarControllerProvider);
    final date = widget.date;
    final entry = s.days[date];
    final busy = s.busy != null;
    final isToday = date == s.today;
    final canPlan = CalendarWindow.canPlan(date, s.today);
    final canWorn = CalendarWindow.canMarkWorn(date, s.today);
    final open = canPlan || canWorn;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.8;

    final Widget body;
    if (_choosing) {
      body = _Picker(
        past: date.isBefore(s.today),
        busy: busy,
        currentId: entry?.outfit.id,
        onChoose: (o) => _run((c) => c.choose(date, o), confirm: true),
        onBack: () => setState(() => _choosing = false),
      );
    } else {
      body = SliverList.list(
        children: [
          if (entry != null) ...[
            _OutfitTile(
              key: const Key('calendar.sheet.outfit'),
              outfit: entry.outfit,
              trailing: LucideGlyph.chevronRight,
              onExpired: ref.read(calendarControllerProvider.notifier).refreshImages,
              onTap: () {
                Navigator.of(context).pop();
                context.push(AtlasRoutes.outfitDetail(entry.outfit.id));
              },
            ),
            const SizedBox(height: AtlasSpacing.md),
            if (canWorn)
              entry.worn
                  ? _WornRow(busy: busy, onUndo: () => _run((c) => c.setWorn(date, worn: false)))
                  : LooklyPillButton(
                      key: const Key('calendar.sheet.worn'),
                      label: context.l10n.calendarWore,
                      glyph: LucideGlyph.circleCheck,
                      expand: true,
                      loading: busy,
                      onPressed: busy ? null : () => _run((c) => c.setWorn(date, worn: true), confirm: true),
                    ),
            if (open) ...[
              const SizedBox(height: AtlasSpacing.xs),
              LooklyPillButton(
                key: const Key('calendar.sheet.change'),
                label: context.l10n.calendarReplace,
                glyph: LucideGlyph.refresh,
                filled: false,
                expand: true,
                onPressed: busy ? null : () => setState(() => _choosing = true),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              LooklyPillButton(
                key: const Key('calendar.sheet.remove'),
                label: context.l10n.calendarRemove,
                glyph: LucideGlyph.trash,
                filled: false,
                danger: true,
                expand: true,
                onPressed: busy ? null : () => _run((c) => c.clear(date)),
              ),
            ],
          ] else if (open) ...[
            Text(
              date.isBefore(s.today) ? context.l10n.calendarPastHint : context.l10n.calendarFutureHint,
              style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
            ),
            const SizedBox(height: AtlasSpacing.md),
            LooklyPillButton(
              key: const Key('calendar.sheet.choose'),
              label: context.l10n.calendarChoose,
              glyph: LucideGlyph.plus,
              expand: true,
              onPressed: busy ? null : () => setState(() => _choosing = true),
            ),
          ],
          if (!open)
            Padding(
              padding: EdgeInsets.only(top: entry == null ? 0 : AtlasSpacing.xs),
              child: Text(
                key: const Key('calendar.sheet.readOnly'),
                date.isBefore(s.today) ? context.l10n.calendarTooOld : context.l10n.calendarTooFar,
                style: text.bodyLarge?.copyWith(color: context.palette.textSecondary),
              ),
            ),
        ],
      );
    }

    // Slivers: the saved-outfit picker builds only the tiles in view; the
    // sheet still sizes itself to short content (shrinkWrap). The reason a
    // change was refused sits below the scrolling part, so it is in view
    // and announced wherever the list was scrolled to.
    final bottom = AtlasSpacing.lg + MediaQuery.viewPaddingOf(context).bottom;
    final error = _error;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: CustomScrollView(
              key: Key('calendar.sheet.$date'),
              shrinkWrap: true,
              slivers: [
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    AtlasSpacing.screen,
                    0,
                    AtlasSpacing.screen,
                    error == null ? bottom : AtlasSpacing.sm,
                  ),
                  sliver: SliverMainAxisGroup(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Semantics(
                          header: true,
                          child: Text(
                            isToday ? context.l10n.calendarToday(dayMonth(_local(date))) : weekdayDate(_local(date)),
                            style: text.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: context.palette.ink,
                            ),
                          ),
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: AtlasSpacing.md)),
                      body,
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (error != null)
            Padding(
              padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, bottom),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  error,
                  key: const Key('calendar.sheet.error'),
                  style: text.bodyMedium?.copyWith(color: context.palette.error, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// "Kiyildi" with a way to take it back.
class _WornRow extends StatelessWidget {
  const _WornRow({required this.busy, required this.onUndo});
  final bool busy;
  final VoidCallback onUndo;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      key: const Key('calendar.sheet.wornMark'),
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.xxs, AtlasSpacing.xxs, AtlasSpacing.xxs),
      decoration: BoxDecoration(color: context.palette.successSoft, borderRadius: AtlasRadii.control),
      child: Row(
        children: [
          LucideIcon(LucideGlyph.circleCheck, color: context.palette.success),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Text(
              context.l10n.calendarWorn,
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.success),
            ),
          ),
          TextButton(
            key: const Key('calendar.sheet.unworn'),
            onPressed: busy ? null : onUndo,
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: Text(context.l10n.commonCancel),
          ),
        ],
      ),
    );
  }
}

/// An outfit as a row: up to four pictures and its title.
class _OutfitTile extends StatelessWidget {
  const _OutfitTile({
    super.key,
    required this.outfit,
    required this.onTap,
    required this.trailing,
    required this.onExpired,
    this.selected = false,
  });
  final OutfitSummary outfit;
  final VoidCallback onExpired;
  final VoidCallback? onTap;
  final LucideGlyph? trailing;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final title = outfitTitle(outfit);
    return Semantics(
      button: onTap != null,
      selected: selected,
      label: title,
      excludeSemantics: true,
      onTap: onTap,
      child: LooklyCard(
        padding: const EdgeInsets.all(AtlasSpacing.xs),
        onTap: onTap,
        child: Row(
          children: [
            for (final item in outfit.items.take(3)) ...[
              ClipRRect(
                borderRadius: AtlasRadii.field,
                child: ColoredBox(
                  color: context.palette.cutout,
                  child: SizedBox.square(
                    dimension: 44,
                    child: Padding(
                      padding: const EdgeInsets.all(3),
                      child: StoredItemImage(image: item.image, onExpired: onExpired, fit: BoxFit.contain),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AtlasSpacing.xxs),
            ],
            const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
              ),
            ),
            if (selected)
              LucideIcon(LucideGlyph.circleCheck, color: context.palette.accentVivid)
            else if (trailing case final g?)
              LucideIcon(g, color: context.palette.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// The saved outfits to choose from, as slivers of the day sheet.
class _Picker extends ConsumerWidget {
  const _Picker({
    required this.past,
    required this.busy,
    required this.currentId,
    required this.onChoose,
    required this.onBack,
  });
  final bool past;
  final bool busy;
  final String? currentId;
  final ValueChanged<OutfitSummary> onChoose;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final provider = outfitListProvider(true);
    final s = ref.watch(provider);
    final header = Row(
      children: [
        Semantics(
          button: true,
          label: context.l10n.commonBack,
          excludeSemantics: true,
          onTap: onBack,
          child: InkResponse(
            key: const Key('calendar.picker.back'),
            onTap: onBack,
            radius: 24,
            child: SizedBox.square(
              dimension: 48,
              child: Center(child: LucideIcon(LucideGlyph.chevronLeft, color: context.palette.accent)),
            ),
          ),
        ),
        Expanded(
          child: Text(
            context.l10n.calendarSaved,
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 18),
          ),
        ),
      ],
    );
    final Widget content;
    if (s.status == OutfitListStatus.loading) {
      content = const SliverToBoxAdapter(child: SizedBox(height: 200, child: LoadingView()));
    } else if (s.status == OutfitListStatus.failed) {
      content = SliverToBoxAdapter(
        child: s.failure is NoNetworkFailure
            ? OfflineStateView(onRetry: ref.read(provider.notifier).refresh)
            : ErrorStateView(
                message: s.failure?.userMessage ?? context.l10n.commonLoadFailed,
                onRetry: ref.read(provider.notifier).refresh,
              ),
      );
    } else if (s.outfits.isEmpty) {
      content = SliverToBoxAdapter(
        child: Column(
          key: const Key('calendar.picker.empty'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.l10n.calendarNoSaved, style: text.bodyLarge?.copyWith(color: context.palette.textSecondary)),
            const SizedBox(height: AtlasSpacing.md),
            LooklyPillButton(
              key: const Key('calendar.picker.suggest'),
              label: context.l10n.calendarToSuggestions,
              glyph: LucideGlyph.sparkles,
              expand: true,
              onPressed: () {
                Navigator.of(context).pop();
                ref.read(outfitsTabProvider.notifier).show(OutfitsTab.suggest);
              },
            ),
          ],
        ),
      );
    } else {
      final outfits = s.outfits;
      content = SliverMainAxisGroup(
        slivers: [
          if (past)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: AtlasSpacing.sm),
                child: Text(
                  context.l10n.calendarPastPickNote,
                  style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                ),
              ),
            ),
          SliverList.separated(
            itemCount: outfits.length,
            separatorBuilder: (_, _) => const SizedBox(height: AtlasSpacing.xs),
            itemBuilder: (_, i) {
              final o = outfits[i];
              return _OutfitTile(
                key: Key('calendar.picker.${o.id}'),
                outfit: o,
                selected: o.id == currentId,
                trailing: null,
                onExpired: ref.read(provider.notifier).refreshImages,
                onTap: busy || o.id == currentId ? null : () => onChoose(o),
              );
            },
          ),
        ],
      );
    }
    return SliverMainAxisGroup(
      slivers: [
        SliverToBoxAdapter(child: header),
        const SliverToBoxAdapter(child: SizedBox(height: AtlasSpacing.xs)),
        content,
      ],
    );
  }
}
