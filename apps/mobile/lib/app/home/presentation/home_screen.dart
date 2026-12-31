import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/session/providers.dart';
import '../../../core/weather/presentation/weather_button.dart';
import '../../../core/weather/presentation/weather_card.dart';
import '../../../core/weather/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/outfit_composition.dart';
import '../../../core/widgets/profile_button.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../features/buying/providers.dart' show buyingLockedProvider, buyingOnProvider;
import '../../../features/outfits/domain/calendar.dart';
import '../../../features/outfits/presentation/candidate_actions.dart';
import '../../../features/outfits/presentation/candidate_card.dart';
import '../../../features/outfits/presentation/generate_controller.dart';
import '../../../features/outfits/presentation/wear_today_button.dart';
import '../../../features/outfits/providers.dart';
import '../../../features/wardrobe/providers.dart';
import '../../reminder/presentation/reminder_widgets.dart';
import '../providers.dart';

/// Today (owner's canvas, 2026-12-30): the greeting, today's outfit, the
/// stylist and this week.
///
/// Today's outfit is asked for once per run of the app, when there are
/// clothes, without a location prompt; weather is refreshed when Home opens
/// or the app resumes and it is older than 30 minutes, also without a prompt
/// (a stored city, or a permission already granted). [HomeController]
/// decides both; this screen tells it when Home is shown and when the app
/// resumes.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  late final AppLifecycleListener _lifecycle;

  /// The time the date and the greeting show: read again at every full hour
  /// (the greeting changes by the hour, the date at midnight) and when the
  /// app comes back from the background.
  late DateTime _now;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _now = ref.read(homeClockProvider)();
    _scheduleTick();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _updateTime();
        if (mounted) ref.read(homeControllerProvider.notifier).resumed();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) ref.read(homeControllerProvider.notifier).opened();
    });
  }

  void _updateTime() {
    if (!mounted) return;
    setState(() => _now = ref.read(homeClockProvider)());
    _scheduleTick();
  }

  void _scheduleTick() {
    _tick?.cancel();
    final nextHour = DateTime(_now.year, _now.month, _now.day, _now.hour + 1);
    _tick = Timer(nextHour.difference(_now) + const Duration(seconds: 1), _updateTime);
  }

  @override
  void dispose() {
    _tick?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _openSuggestions() {
    ref.read(outfitsTabProvider.notifier).show(OutfitsTab.suggest);
    context.go(AtlasRoutes.outfits);
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(homeControllerProvider); // its decisions run while Home is open
    final weatherKnown = ref.watch(weatherControllerProvider.select((s) => s.weather != null));
    return AtlasPage(
      title: context.l10n.homeTitle,
      header: _Header(now: _now),
      onRefresh: () async {
        await Future.wait([
          ref.read(weatherControllerProvider.notifier).refresh(),
          // Home has no wardrobe of its own to pull: a failed load is tried
          // again here (today's outfit waits for it).
          if (ref.read(wardrobeListProvider).overview == null) ref.read(wardrobeListProvider.notifier).refresh(),
        ]);
      },
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 14, AtlasSpacing.screen, AtlasSpacing.md),
          sliver: SliverList.list(
            children: [
              _TodayCard(onOpen: _openSuggestions),
              const SizedBox(height: AtlasSpacing.md),
              const ReminderCard(),
              if (!weatherKnown) ...[const WeatherCard(), const SizedBox(height: AtlasSpacing.md)],
              const _Ways(),
              const SizedBox(height: AtlasSpacing.md),
              _Week(today: CalendarDate.tashkentToday(ref.read(calendarClockProvider)())),
            ],
          ),
        ),
      ],
    );
  }
}

/// "Xayrli tong" … by the hour of the day.
String greetingFor(int hour) => switch (hour) {
  >= 5 && < 12 => AppStrings.current.homeMorning,
  >= 12 && < 18 => AppStrings.current.homeAfternoon,
  >= 18 && < 23 => AppStrings.current.homeEvening,
  _ => AppStrings.current.homeNight,
};

/// The date and the greeting, the weather and the way to the profile.
class _Header extends ConsumerWidget {
  const _Header({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final name = ref.watch(authStateProvider.select((s) => s.user?.name?.trim()));
    final first = name == null || name.isEmpty ? null : name.split(RegExp(r'\s+')).first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.pageTop, AtlasSpacing.screen - 2, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  weekdayDate(now),
                  key: const Key('home.date'),
                  style: text.bodyMedium?.copyWith(fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 2),
                Text(
                  first == null ? greetingFor(now.hour) : '${greetingFor(now.hour)}, $first',
                  key: const Key('home.greeting'),
                  maxLines: MediaQuery.textScalerOf(context).scale(10) > 13 ? 3 : 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineMedium?.copyWith(fontSize: 19, letterSpacing: -0.38),
                ),
              ],
            ),
          ),
          const SizedBox(width: AtlasSpacing.xs),
          const WeatherButton(),
          const SizedBox(width: 6),
          const ProfileButton(),
        ],
      ),
    );
  }
}

/// Today's outfit as one picture, why, "Bugun kiydim" and "Ko‘rish": the
/// stylist's choice when the result has one (a user's own request), else the
/// first candidate; with no clothes yet, the way to add some.
class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.onOpen});
  final VoidCallback onOpen;

  static const _height = 276.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    final wardrobe = ref.watch(
      wardrobeListProvider.select((s) => (count: s.overview?.count, failed: s.overview == null && s.failure != null)),
    );
    final empty = wardrobe.count == 0;
    final generate = ref.watch(generateControllerProvider);
    // The stylist's choice once it is here, else the first outfit.
    final shown = generate.today?.featured;
    // Making today's outfit: the automatic request, or the user's own
    // everyday one, before any outfit is here.
    final busy =
        !empty &&
        shown == null &&
        generate.phase == GeneratePhase.generating &&
        (generate.automatic || generate.occasion == GenerateState.everyday);
    // Home's own request failed (it leaves the Outfits screen untouched).
    final failed = !empty && shown == null && generate.automatic && generate.failure != null && !busy;

    if (shown != null) {
      final id = shown.tempId;
      final c = generate.candidate(id);
      return _card(
        context,
        picture: CandidateComposition(candidate: shown, height: _height),
        title: l.homeWearThis,
        // Never the stylist's own words: they are read, and can be reported,
        // on the outfit's page.
        line: generate.today!.showsChoiceText(id)
            ? l.outfitItemsForToday(shown.items.length)
            : shown.explanation ?? l.outfitItemCount(shown.items.length),
        status: c.save == SaveStatus.unknown ? CandidateStatus(tempId: id, state: c) : null,
        actions: _Actions(
          main: WearTodayButton(
            outfitId: c.isSaved ? c.outfitId : null,
            save: () => storeCandidate(context, ref, id, saved: true),
            disabled: c.busy,
          ),
          other: LooklyPillButton(
            key: const Key('home.outfits'),
            label: l.commonView,
            filled: false,
            expand: true,
            onPressed: c.busy ? null : () => openCandidate(context, ref, id),
          ),
        ),
      );
    }
    if (busy) {
      return Semantics(
        container: true,
        liveRegion: true,
        label: l.homeOutfitPreparing,
        child: ExcludeSemantics(
          child: _card(
            context,
            picture: const Skeleton(height: _height, radius: 20),
            title: l.homeWearThis,
            line: l.homeOutfitPreparing,
          ),
        ),
      );
    }
    return _card(
      context,
      picture: const OutfitComposition(pieces: [], semanticLabel: '', height: _height),
      title: l.homeWhatToWear,
      line: empty
          ? l.homeAddClothesLine
          : wardrobe.failed
          ? l.homeWardrobeFailed
          : failed
          ? l.homeOutfitFailedLine
          : l.homeOutfitLine,
      actions: wardrobe.failed
          ? LooklyPillButton(
              key: const Key('home.wardrobe.retry'),
              label: l.commonRetry,
              glyph: LucideGlyph.refresh,
              expand: true,
              onPressed: () => ref.read(wardrobeListProvider.notifier).refresh(),
            )
          : LooklyPillButton(
              key: const Key('home.outfits'),
              label: empty ? l.wardrobeAddItem : l.homeSeeOutfit,
              glyph: empty ? LucideGlyph.plus : null,
              expand: true,
              onPressed: empty ? () => context.push(AtlasRoutes.wardrobeAdd) : onOpen,
            ),
    );
  }

  Widget _card(
    BuildContext context, {
    required Widget picture,
    required String title,
    required String line,
    Widget? status,
    Widget? actions,
  }) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      key: const Key('home.today'),
      padding: const EdgeInsets.all(13),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          picture,
          const SizedBox(height: AtlasSpacing.sm),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Semantics(header: true, child: Text(title, style: text.titleLarge?.copyWith(fontSize: 17))),
                const SizedBox(height: AtlasSpacing.xxs),
                Text(
                  line,
                  key: const Key('home.today.line'),
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
          ?status,
          if (actions != null) ...[const SizedBox(height: AtlasSpacing.sm), actions],
        ],
      ),
    );
  }
}

/// The main action with a smaller one beside it (108 pt); one under the
/// other where the words would not fit whole.
class _Actions extends StatelessWidget {
  const _Actions({required this.main, required this.other});
  final Widget main;
  final Widget other;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= MediaQuery.textScalerOf(context).scale(240)
        ? Row(
            children: [
              Expanded(child: main),
              const SizedBox(width: AtlasSpacing.xs),
              SizedBox(width: math.max(108, MediaQuery.textScalerOf(context).scale(90)), child: other),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              main,
              const SizedBox(height: AtlasSpacing.xs),
              other,
            ],
          ),
  );
}

/// "Stilistdan so‘rash", the way to the Stylist tab; while the buying check
/// is on, with "Olishga arziydimi?" beside it.
class _Ways extends ConsumerWidget {
  const _Ways();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(buyingOnProvider)) return const _AskStylist();
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _WayTile(
              tapKey: const Key('home.stylist'),
              glyph: LucideGlyph.sparkles,
              label: context.l10n.homeAskStylistAction,
              onTap: () => context.go(AtlasRoutes.stylist),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _WayTile(
              tapKey: const Key('home.buying'),
              premium: ref.watch(buyingLockedProvider) ? const Key('home.buying.premium') : null,
              glyph: LucideGlyph.shoppingBag,
              label: context.l10n.buyingTitle,
              onTap: () => context.push(AtlasRoutes.check),
            ),
          ),
        ],
      ),
    );
  }
}

class _WayTile extends StatelessWidget {
  const _WayTile({required this.tapKey, required this.glyph, required this.label, required this.onTap, this.premium});
  final Key tapKey;
  final LucideGlyph glyph;
  final String label;
  final VoidCallback onTap;

  /// The key of the Premium mark; null: not Premium-only for the user.
  final Key? premium;

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return Semantics(
      button: true,
      child: Material(
        color: context.palette.accentSoft,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: tapKey,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 84),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: AtlasSpacing.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      LucideIcon(glyph, size: 22, color: accent),
                      if (premium case final key?)
                        Semantics(
                          key: key,
                          label: context.l10n.premiumStateTitle,
                          child: LucideIcon(LucideGlyph.gem, size: 18, color: accent),
                        ),
                    ],
                  ),
                  const SizedBox(height: AtlasSpacing.xs),
                  Text(label, style: Theme.of(context).textTheme.labelLarge?.copyWith(height: 1.25, color: accent)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// The way to the Stylist tab across the page.
class _AskStylist extends StatelessWidget {
  const _AskStylist();

  @override
  Widget build(BuildContext context) {
    final accent = context.palette.accent;
    return Semantics(
      button: true,
      child: Material(
        color: context.palette.accentSoft,
        borderRadius: AtlasRadii.control,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('home.stylist'),
          onTap: () => context.go(AtlasRoutes.stylist),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
              child: Row(
                children: [
                  LucideIcon(LucideGlyph.sparkles, size: 20, color: accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      context.l10n.homeAskStylistAction,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15, color: accent),
                    ),
                  ),
                  const SizedBox(width: 10),
                  LucideIcon(LucideGlyph.chevronRight, size: 20, color: accent),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// This week, Monday first, [today] filled: a day opens in the outfit calendar.
class _Week extends ConsumerWidget {
  const _Week({required this.today});
  final CalendarDate today;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final monday = today.addDays(1 - today.weekday);
    final names = context.l10n.calendarWeekdays.split(' ');
    void open(CalendarDate day) {
      ref.read(calendarDayProvider.notifier).open(day);
      ref.read(outfitsTabProvider.notifier).show(OutfitsTab.calendar);
      context.go(AtlasRoutes.outfits);
    }

    return Row(
      children: [
        for (var i = 0; i < 7; i++) ...[
          if (i > 0) const SizedBox(width: 2),
          Expanded(
            child: () {
              final day = monday.addDays(i);
              final on = day == today;
              return Semantics(
                button: true,
                selected: on,
                label: weekdayDate(DateTime(day.year, day.month, day.day)),
                onTap: () => open(day),
                excludeSemantics: true,
                child: Material(
                  color: on ? p.accentFill : Colors.transparent,
                  borderRadius: AtlasRadii.box,
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    key: Key('home.week.${i + 1}'),
                    onTap: () => open(day),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 60),
                      padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.xxs),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(
                              names[i],
                              style: text.bodySmall?.copyWith(
                                fontSize: 12,
                                letterSpacing: 0,
                                fontWeight: FontWeight.w600,
                                color: on ? p.onAccent : p.textSecondary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${day.day}',
                              style: text.titleMedium?.copyWith(fontSize: 15, color: on ? p.onAccent : p.textPrimary),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              );
            }(),
          ),
        ],
      ],
    );
  }
}
