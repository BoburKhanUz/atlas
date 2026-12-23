import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/outfit_labels.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/design/weather_visuals.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/session/providers.dart';
import '../../../core/weather/presentation/weather_card.dart';
import '../../../core/weather/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/sparkle_cluster.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../../../features/outfits/presentation/generate_controller.dart';
import '../../../features/outfits/presentation/outfit_images.dart';
import '../../../features/outfits/providers.dart';
import '../../../features/wardrobe/domain/wardrobe_item.dart';
import '../../../features/wardrobe/domain/wardrobe_list.dart';
import '../../../features/wardrobe/presentation/item_images.dart';
import '../../../features/wardrobe/providers.dart';
import '../../reminder/presentation/reminder_widgets.dart';
import '../domain/weather_tip.dart';
import '../providers.dart';

/// Today, built to the owner's mockup (apps/mobile/design/m5-home.png): a
/// greeting, today's outfit, the weather and the wardrobe side by side,
/// quick occasions and the stylist.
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

  void _openSuggestions({String? occasion, bool generate = false}) {
    final outfits = ref.read(generateControllerProvider.notifier);
    if (occasion != null) outfits.chooseOccasion(occasion);
    ref.read(outfitsTabProvider.notifier).show(OutfitsTab.suggest);
    context.go(AtlasRoutes.outfits);
    if (generate) outfits.generate();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(homeControllerProvider); // its decisions run while Home is open
    final weatherKnown = ref.watch(weatherControllerProvider.select((s) => s.weather != null));
    return AtlasPage(
      title: context.l10n.homeTitle,
      backdrop: context.palette.homeBackdrop,
      header: _Header(now: _now),
      onRefresh: () => ref.read(weatherControllerProvider.notifier).refresh(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xl),
          sliver: SliverList.list(
            children: [
              _TodayCard(onOpen: _openSuggestions),
              const SizedBox(height: AtlasCards.gap),
              const ReminderCard(),
              if (weatherKnown)
                // Side by side as in the mockup while each tile keeps its words
                // whole; on a narrow phone or with large text, one under the other.
                LayoutBuilder(
                  builder: (context, box) => box.maxWidth >= MediaQuery.textScalerOf(context).scale(320)
                      ? const IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(child: _WeatherTile(inRow: true)),
                              SizedBox(width: AtlasCards.gap),
                              Expanded(child: _WardrobeTile()),
                            ],
                          ),
                        )
                      : const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _WeatherTile(),
                            SizedBox(height: AtlasCards.gap),
                            _WardrobeTile(),
                          ],
                        ),
                )
              else ...[
                const WeatherCard(),
                const SizedBox(height: AtlasCards.gap),
                const _WardrobeTile(),
              ],
              const SizedBox(height: AtlasCards.gap),
              _Occasions(onPick: (o) => _openSuggestions(occasion: o, generate: true)),
              const SizedBox(height: AtlasCards.gap),
              const _StylistCard(),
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

class _Header extends ConsumerWidget {
  const _Header({required this.now});
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final name = ref.watch(authStateProvider.select((s) => s.user?.name?.trim()));
    final first = name == null || name.isEmpty ? null : name.split(RegExp(r'\s+')).first;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, AtlasSpacing.sm),
      child: LooklyCard(
        padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasSpacing.sm, AtlasSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(weekdayDate(now), key: const Key('home.date'), style: text.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    first == null ? '${greetingFor(now.hour)}!' : '${greetingFor(now.hour)}, $first!',
                    key: const Key('home.greeting'),
                    style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AtlasSpacing.sm),
            Semantics(
              button: true,
              label: context.l10n.profileTitle,
              excludeSemantics: true,
              child: InkWell(
                key: const Key('home.profile'),
                customBorder: const CircleBorder(),
                onTap: () => context.go(AtlasRoutes.profile),
                child: Container(
                  width: 50,
                  height: 50,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.palette.accentSoft,
                    border: Border.all(color: context.palette.surface, width: 3),
                    boxShadow: context.shadows.lift,
                  ),
                  child: first == null
                      ? LucideIcon(LucideGlyph.userRound, color: context.palette.accentStrong)
                      : Text(
                          first.characters.first.toUpperCase(),
                          style: text.titleLarge?.copyWith(
                            color: context.palette.accentStrong,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The violet card of today's outfit: the stylist's choice when the result
/// has one (a user's request without an occasion), else the first
/// candidate, on a light platform and the way to all of them; with no
/// clothes yet, the way to add some.
class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.onOpen});
  final void Function({String? occasion, bool generate}) onOpen;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final count = ref.watch(wardrobeListProvider.select((s) => s.overview?.count));
    final empty = count == 0;
    final generate = ref.watch(generateControllerProvider);
    // The stylist's choice once it is here, else the first outfit.
    final shown = generate.today?.featured;
    // Making today's outfit: the automatic request, or the user's own
    // without an occasion, before any outfit is here.
    final busy =
        !empty &&
        shown == null &&
        generate.phase == GeneratePhase.generating &&
        (generate.automatic || generate.occasion == null);
    // Home's own request failed (it leaves the Outfits screen untouched).
    final failed = !empty && shown == null && generate.automatic && generate.failure != null && !busy;
    final String line;
    if (empty) {
      line = context.l10n.homeAddClothesLine;
    } else if (failed) {
      line = context.l10n.homeOutfitFailedLine;
    } else if (shown == null && !busy) {
      line = context.l10n.homeOutfitLine;
    } else {
      line = '';
    }
    final Widget? stage = shown != null
        ? _Platform(
            children: [
              for (final item in shown.items.take(4))
                GeneratedItemImage(
                  itemId: item.id,
                  imageUrl: item.imageUrl,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                ),
            ],
          )
        : busy
        ? Semantics(
            container: true,
            liveRegion: true,
            label: context.l10n.homeOutfitPreparing,
            child: ExcludeSemantics(
              child: _Platform(
                children: [for (var i = 0; i < 3; i++) const Skeleton(height: double.infinity, radius: AtlasRadii.lg)],
              ),
            ),
          )
        : null;
    final button = FilledButton(
      key: const Key('home.outfits'),
      style: FilledButton.styleFrom(
        backgroundColor: context.palette.surface,
        foregroundColor: context.palette.accent,
        minimumSize: const Size(196, 48),
        shape: const StadiumBorder(),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      onPressed: empty ? () => context.push(AtlasRoutes.wardrobeAdd) : () => onOpen(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(empty ? context.l10n.wardrobeAddItem : context.l10n.homeSeeOutfit)),
          const SizedBox(width: AtlasSpacing.xs),
          LucideIcon(empty ? LucideGlyph.camera : LucideGlyph.chevronRight, size: 22, color: context.palette.accent),
        ],
      ),
    );
    return Container(
      key: const Key('home.today'),
      decoration: BoxDecoration(
        gradient: context.palette.violetCard,
        borderRadius: AtlasCards.shape,
        boxShadow: context.shadows.glow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // A soft light in the top corner (the mockup's sheen).
          Positioned(
            top: -80,
            right: -60,
            width: 220,
            height: 220,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [context.palette.sheen, context.palette.sheenClear]),
              ),
            ),
          ),
          const Positioned(top: 14, right: 16, child: _Sparkles()),
          Padding(
            padding: const EdgeInsets.all(AtlasCards.padding),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 4),
                  decoration: BoxDecoration(
                    color: context.palette.surface.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SparkleCluster(size: 14, color: context.palette.onAccent),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          context.l10n.homeTodayOverline,
                          style: AtlasType.overline.copyWith(color: context.palette.onAccent),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AtlasSpacing.sm),
                Text(
                  context.l10n.homeWhatToWear,
                  style: text.headlineMedium?.copyWith(
                    color: context.palette.onAccent,
                    fontWeight: FontWeight.w800,
                    fontSize: 24,
                    height: 1.15,
                  ),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: AtlasSpacing.xs),
                  Text(
                    line,
                    key: failed ? const Key('home.today.failed') : null,
                    style: text.bodyLarge?.copyWith(color: context.palette.onInkMuted),
                  ),
                ],
                if (stage == null) ...[
                  const SizedBox(height: AtlasSpacing.sm),
                  Center(child: button),
                ] else
                  // The button sits on the stage's lower edge, as in the mockup.
                  Padding(
                    padding: const EdgeInsets.only(top: AtlasSpacing.sm),
                    child: Stack(
                      children: [
                        Padding(padding: const EdgeInsets.only(bottom: 24), child: stage),
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Center(
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                borderRadius: const BorderRadius.all(Radius.circular(AtlasRadii.pill)),
                                boxShadow: context.shadows.lift,
                              ),
                              child: button,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The clothes of today's outfit standing side by side on one light stage,
/// with a soft floor shadow. The stage has the colour cut-out photos are
/// placed on, so those garments show without a box around them.
class _Platform extends StatelessWidget {
  const _Platform({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    // As tall as the card's width allows (about 190 on a 390 pt iPhone), so
    // the clothes keep their size on a narrow phone, within 150–210 (a
    // tablet does not get a giant stage).
    return LayoutBuilder(
      builder: (context, box) => SizedBox(height: (box.maxWidth / 1.65).clamp(150.0, 210.0), child: _stage(context)),
    );
  }

  Widget _stage(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AtlasColors.cutout,
        borderRadius: BorderRadius.circular(AtlasCards.inner),
        border: Border.all(color: context.palette.glassEdge.withValues(alpha: 0.6), width: 2),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // The podium the clothes stand on: a flat oval drawn by its rim and
          // a soft shade (its face is the stage colour, so the photos' own
          // background meets it without an edge).
          const Positioned(
            left: 10,
            right: 10,
            bottom: 6,
            height: 32,
            child: DecoratedBox(
              decoration: ShapeDecoration(
                // The stage stays light in both looks (the photos' own
                // backdrop): so do its podium's rim and shade.
                color: AtlasColors.cutout,
                shape: OvalBorder(side: BorderSide(color: AtlasColors.hairline, width: 1.5)),
                shadows: AtlasShadows.podium,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.xxs, AtlasSpacing.sm, AtlasSpacing.xxs, 22),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) const SizedBox(width: 2),
                  Expanded(child: child),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Sparkles extends StatelessWidget {
  const _Sparkles();

  @override
  Widget build(BuildContext context) {
    return Opacity(opacity: 0.9, child: SparkleCluster(size: 40, color: context.palette.onAccent));
  }
}

/// The weather beside the wardrobe: the owner's 3D icon, the temperature,
/// the place and one short tip.
class _WeatherTile extends ConsumerWidget {
  const _WeatherTile({this.inRow = false});

  /// Beside the wardrobe tile: as tall as it, the tip at the bottom.
  final bool inRow;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(weatherControllerProvider);
    final c = ref.read(weatherControllerProvider.notifier);
    final w = s.weather!;
    final icon = weatherIconCondition(w.condition);
    final place = s.source == LocationSource.city
        ? (s.city?.name ?? context.l10n.homeCity)
        : context.l10n.weatherYourLocation;
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    return LooklyCard(
      key: const Key('home.weather'),
      // The full card (a city, my location, a retry) in a sheet.
      onTap: () => showWeatherSheet(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The 3D icon a little larger than the number, centred on it: the
          // two weigh the same (the drawing fills about 3/4 of its square).
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                weatherIconAsset(w.condition),
                key: Key('home.weather.icon.$icon'),
                width: 68,
                height: 68,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: AtlasSpacing.xxs),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    signedTemperature(w.temperature),
                    key: const Key('weather.temp'),
                    semanticsLabel: spokenTemperature(w.temperature),
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
                      fontSize: 34,
                      letterSpacing: -1,
                      height: 1,
                    ),
                  ),
                ),
              ),
              if (busy) const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: AtlasSpacing.xxs),
          Text('$place · ${w.conditionLabel}', style: text.bodySmall, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (c.isStale || s.status == WeatherStatus.failed)
            Text(
              context.l10n.homeStale,
              key: const Key('weather.stale'),
              style: text.bodySmall?.copyWith(color: context.palette.warning),
            ),
          if (inRow) const Spacer(),
          const SizedBox(height: AtlasSpacing.xs),
          Container(
            key: const Key('home.weather.tip'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: context.palette.accentSoft,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                LucideIcon(LucideGlyph.shirt, size: 14, color: context.palette.accentStrong),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    weatherTip(w.temperature, w.precipitationProbability),
                    style: text.labelSmall?.copyWith(color: context.palette.accentStrong, fontWeight: FontWeight.w700),
                    maxLines: 2,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// The wardrobe's count and its newest clothes.
class _WardrobeTile extends ConsumerWidget {
  const _WardrobeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(wardrobeListProvider);
    final overview = s.overview;
    // Not known: still loading, or the first load failed (the tile says so
    // and offers to try again), or the Wardrobe tab showed one category
    // before the whole wardrobe was ever loaded.
    final failed = overview == null && s.failure != null;
    final count = overview?.count;
    final thumbs = [for (final item in overview?.newest ?? const <WardrobeItem>[]) ?itemThumbnail(item)];
    return LooklyCard(
      key: const Key('home.wardrobe'),
      onTap: () => context.go(AtlasRoutes.wardrobe),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        // Beside the weather: the title at the top, the count at the bottom.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            context.l10n.wardrobeMine,
            key: const Key('home.wardrobe.title'),
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    count == null ? '…' : (overview!.more ? '$count+' : '$count'),
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.accent,
                      fontSize: 36,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AtlasSpacing.xxs),
              Flexible(child: Text(context.l10n.homeItemsUnit(count ?? 0), style: text.bodySmall, maxLines: 1)),
            ],
          ),
          if (thumbs.isNotEmpty) _Thumbnails(images: thumbs),
          if (failed) ...[
            const SizedBox(height: AtlasSpacing.xs),
            Text(context.l10n.homeWardrobeFailed, style: text.bodySmall?.copyWith(color: context.palette.error)),
            const SizedBox(height: AtlasSpacing.xs),
            // Full width and without an icon: the tile beside the weather is
            // narrow, and each word stays whole.
            LooklyPillButton(
              key: const Key('home.wardrobe.retry'),
              label: context.l10n.commonRetry,
              filled: false,
              expand: true,
              onPressed: () => ref.read(wardrobeListProvider.notifier).refresh(),
            ),
          ],
          if (count == 0) ...[
            const SizedBox(height: AtlasSpacing.xs),
            // Full width and without an icon: the tile beside the weather is
            // narrow, and each word stays whole.
            LooklyPillButton(
              key: const Key('home.addItem'),
              label: context.l10n.wardrobeAdd,
              filled: false,
              expand: true,
              onPressed: () => context.push(AtlasRoutes.wardrobeAdd),
            ),
          ],
        ],
      ),
    );
  }
}

/// The newest clothes side by side, each whole in its own square.
class _Thumbnails extends StatelessWidget {
  const _Thumbnails({required this.images});
  final List<SignedImageRef> images;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Row(
        children: [
          for (var i = 0; i < WardrobeOverview.newestShown; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            Expanded(
              child: AspectRatio(
                aspectRatio: 1,
                child: i < images.length
                    ? DecoratedBox(
                        decoration: BoxDecoration(
                          color: context.palette.cutout,
                          borderRadius: BorderRadius.circular(AtlasRadii.md),
                          border: Border.all(color: context.palette.hairline),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(AtlasRadii.md - 1),
                          child: Padding(
                            padding: const EdgeInsets.all(3),
                            child: SignedImage(image: images[i], fit: BoxFit.contain),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Qayerga borasiz?": the occasions with the owner's 3D icons; the one
/// last chosen is marked.
class _Occasions extends ConsumerWidget {
  const _Occasions({required this.onPick});
  final ValueChanged<String> onPick;

  static const _icons = {
    'work': 'work',
    'date': 'meeting',
    'wedding': 'wedding',
    'travel': 'travel',
    'casual': 'casual',
    'other': 'other',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final chosen = ref.watch(generateControllerProvider.select((s) => s.occasion));
    final labelStyle = text.labelSmall?.copyWith(color: context.palette.ink, fontWeight: FontWeight.w700);
    // Every chip as wide as the widest label needs: one size for all.
    final scaler = MediaQuery.textScalerOf(context);
    final widest = [
      for (final o in outfitOccasions)
        (TextPainter(
          text: TextSpan(text: OutfitLabels.occasion(o), style: labelStyle),
          textDirection: TextDirection.ltr,
          textScaler: scaler,
          maxLines: 1,
        )..layout()).width,
    ].reduce((a, b) => a > b ? a : b);
    // The narrowest a chip may be: the widest label and its padding.
    final minChip = widest + 2 * AtlasSpacing.xs + 1;
    Widget chip(String o, double width) {
      final selected = o == chosen;
      return SizedBox(
        width: width,
        child: Material(
          color: selected ? context.palette.accentSoft : context.palette.lilac.withValues(alpha: 0.7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            side: BorderSide(color: selected ? context.palette.accentVivid : context.palette.surface, width: 1.5),
          ),
          child: InkWell(
            key: Key('home.occasion.$o'),
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            onTap: () => onPick(o),
            child: Semantics(
              selected: selected,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: AtlasSpacing.xs),
                child: Column(
                  children: [
                    Image.asset(
                      'assets/occasion/${_icons[o] ?? 'other'}.webp',
                      width: 32,
                      height: 32,
                      excludeFromSemantics: true,
                    ),
                    const SizedBox(height: 4),
                    Text(OutfitLabels.occasion(o), style: labelStyle, maxLines: 1),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LooklyCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(context.l10n.homeWhereTo, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: AtlasSpacing.sm),
          // A grid of equal chips, as many to a row as fit: nothing is cut at
          // the edge of a narrow phone or with large text (no sideways scroll).
          LayoutBuilder(
            builder: (context, box) {
              const gap = 6.0;
              final n = outfitOccasions.length;
              final columns = ((box.maxWidth + gap) / (minChip + gap)).floor().clamp(1, n);
              final width = (box.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(spacing: gap, runSpacing: gap, children: [for (final o in outfitOccasions) chip(o, width)]);
            },
          ),
        ],
      ),
    );
  }
}

/// The stylist: the sparkle avatar (the stylist's face in the whole app,
/// owner decision 2026-12-01) and the way into a new conversation.
class _StylistCard extends StatelessWidget {
  const _StylistCard();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [context.palette.lilac, context.palette.surface]),
        borderRadius: AtlasCards.shape,
        boxShadow: context.shadows.tile,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('home.stylist'),
          borderRadius: AtlasCards.shape,
          onTap: () => context.push(AtlasRoutes.stylistNew),
          child: Padding(
            padding: const EdgeInsets.all(AtlasCards.padding),
            child: Row(
              children: [
                const StylistAvatar(size: 58, ring: true),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.homeAskStylist,
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.palette.ink,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.xxs),
                      Text(context.l10n.homeWhatShouldIWear, style: text.bodyMedium?.copyWith(height: 1.2)),
                    ],
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(gradient: context.palette.violetCard, shape: BoxShape.circle),
                  child: Center(child: LucideIcon(LucideGlyph.arrowRight, color: context.palette.onAccent, size: 20)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
