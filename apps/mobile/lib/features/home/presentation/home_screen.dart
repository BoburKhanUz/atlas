import 'dart:async';

import 'package:atlas_api/atlas_api.dart' show WardrobeItem;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/signed_image.dart';
import '../../../core/widgets/skeleton.dart';
import '../../../core/widgets/stylist_avatar.dart';
import '../../outfits/data/outfits_repository.dart' show outfitOccasions;
import '../../outfits/presentation/outfit_labels.dart';
import '../../outfits/providers.dart';
import '../../wardrobe/providers.dart';
import '../../weather/presentation/weather_card.dart';
import '../../weather/providers.dart';
import '../domain/weather_tip.dart';
import '../providers.dart';

/// Today, built to the owner's mockup (apps/mobile/design/m5-home.png): a
/// greeting, today's outfit, the weather and the wardrobe side by side,
/// quick occasions and the stylist.
///
/// Today's outfit is asked for once per run of the app, when there are
/// clothes, without a location prompt ([GenerateController.requestTodaysOutfit]).
/// Weather is refreshed when Home opens or the app resumes and it is older
/// than 30 minutes, also without a prompt (a stored city, or a permission
/// already granted).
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
        _refreshIfStale();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshIfStale());
    // Today's outfit, once the wardrobe is known to have clothes (the
    // controller decides whether to ask).
    ref.listenManual(wardrobeListProvider.select((s) => s.overview?.count), (_, count) {
      if (count != null && count > 0) {
        ref.read(generateControllerProvider.notifier).requestTodaysOutfit(wardrobeCount: count);
      }
    }, fireImmediately: true);
  }

  void _refreshIfStale() {
    if (mounted) ref.read(weatherControllerProvider.notifier).refreshIfStale();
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
    final weatherKnown = ref.watch(weatherControllerProvider.select((s) => s.weather != null));
    return AtlasPage(
      title: 'Bugun',
      backdrop: AtlasColors.homeBackdrop,
      header: _Header(now: _now),
      onRefresh: () => ref.read(weatherControllerProvider.notifier).refresh(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xl),
          sliver: SliverList.list(
            children: [
              _TodayCard(onOpen: _openSuggestions),
              const SizedBox(height: AtlasCards.gap),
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
  >= 5 && < 12 => 'Xayrli tong',
  >= 12 && < 18 => 'Xayrli kun',
  >= 18 && < 23 => 'Xayrli kech',
  _ => 'Xayrli tun',
};

const _weekdays = ['Dushanba', 'Seshanba', 'Chorshanba', 'Payshanba', 'Juma', 'Shanba', 'Yakshanba'];
const _months = [
  'yanvar',
  'fevral',
  'mart',
  'aprel',
  'may',
  'iyun',
  'iyul',
  'avgust',
  'sentabr',
  'oktabr',
  'noyabr',
  'dekabr',
];

/// "Dushanba, 19-oktabr".
String uzbekDate(DateTime d) => '${_weekdays[d.weekday - 1]}, ${d.day}-${_months[d.month - 1]}';

/// A card of the Home grid: frosted white over the violet haze, the
/// mockup's 28 px corners and a soft violet shadow.
class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.onTap, this.padding = const EdgeInsets.all(AtlasCards.padding), super.key});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  static const radius = AtlasCards.shape;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AtlasColors.surface.withValues(alpha: 0.86),
        borderRadius: radius,
        border: Border.all(color: AtlasColors.surface, width: 1.5),
        boxShadow: AtlasShadows.tile,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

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
      child: _Tile(
        padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasSpacing.sm, AtlasSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(uzbekDate(now), key: const Key('home.date'), style: text.bodySmall),
                  const SizedBox(height: 2),
                  Text(
                    first == null ? '${greetingFor(now.hour)}!' : '${greetingFor(now.hour)}, $first!',
                    key: const Key('home.greeting'),
                    style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                  ),
                ],
              ),
            ),
            const SizedBox(width: AtlasSpacing.sm),
            Semantics(
              button: true,
              label: 'Profil',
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
                    color: AtlasColors.accentSoft,
                    border: Border.all(color: AtlasColors.surface, width: 3),
                    boxShadow: AtlasShadows.lift,
                  ),
                  child: first == null
                      ? const Icon(Icons.person_outline_rounded, color: AtlasColors.accentStrong)
                      : Text(
                          first.characters.first.toUpperCase(),
                          style: text.titleLarge?.copyWith(
                            color: AtlasColors.accentStrong,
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

/// The violet card of today's outfit: the first suggestion's clothes on a
/// light platform and the way to all of them; with no clothes yet, the way
/// to add some.
class _TodayCard extends ConsumerWidget {
  const _TodayCard({required this.onOpen});
  final void Function({String? occasion, bool generate}) onOpen;

  static const _gradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [AtlasColors.accent, AtlasColors.accentBright],
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final count = ref.watch(wardrobeListProvider.select((s) => s.overview?.count));
    final empty = count == 0;
    final generate = ref.watch(generateControllerProvider);
    final first = generate.today?.outfits.firstOrNull;
    // Making today's outfit: the automatic request, or the user's own
    // without an occasion, before any outfit is here.
    final busy =
        !empty &&
        first == null &&
        generate.phase == GeneratePhase.generating &&
        (generate.automatic || generate.occasion == null);
    // Home's own request failed (it leaves the Outfits screen untouched).
    final failed = !empty && first == null && generate.automatic && generate.failure != null && !busy;
    final String line;
    if (empty) {
      line = 'Kiyimlaringizni qo‘shing — obrazlar shulardan tuziladi.';
    } else if (failed) {
      line = 'Bugungi obraz tayyorlanmadi. Obrazlar bo‘limida qayta urinib ko‘ring.';
    } else if (first == null && !busy) {
      line = 'Garderobingizdagi kiyimlardan ob-havo va vaziyatga mos obrazlar.';
    } else {
      line = '';
    }
    final Widget? stage = first != null
        ? _Platform(
            children: [
              for (final item in first.items.take(4))
                GeneratedItemImage(
                  itemId: item.id,
                  imageUrl: item.imageUrl.text,
                  fit: BoxFit.contain,
                  alignment: Alignment.bottomCenter,
                ),
            ],
          )
        : busy
        ? Semantics(
            container: true,
            liveRegion: true,
            label: 'Bugungi obraz tayyorlanmoqda',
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
        backgroundColor: AtlasColors.surface,
        foregroundColor: AtlasColors.accent,
        minimumSize: const Size(196, 48),
        shape: const StadiumBorder(),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w800),
      ),
      onPressed: empty ? () => context.push(AtlasRoutes.wardrobeAdd) : () => onOpen(),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(child: Text(empty ? 'Kiyim qo‘shish' : 'Obrazni ko‘rish')),
          const SizedBox(width: AtlasSpacing.xs),
          Icon(empty ? Icons.add_a_photo_outlined : Icons.chevron_right_rounded, size: 22),
        ],
      ),
    );
    return Container(
      key: const Key('home.today'),
      decoration: const BoxDecoration(
        gradient: _gradient,
        borderRadius: AtlasCards.shape,
        boxShadow: AtlasShadows.glow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          // A soft light in the top corner (the mockup's sheen).
          const Positioned(
            top: -80,
            right: -60,
            width: 220,
            height: 220,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(colors: [AtlasColors.sheen, AtlasColors.sheenClear]),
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
                    color: AtlasColors.surface.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(AtlasRadii.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.auto_awesome_rounded, size: 14, color: AtlasColors.onAccent),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('BUGUNGI OBRAZ', style: AtlasType.overline.copyWith(color: AtlasColors.onAccent)),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AtlasSpacing.sm),
                Text(
                  'Bugun nima kiyamiz?',
                  style: text.headlineMedium?.copyWith(
                    color: AtlasColors.onAccent,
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
                    style: text.bodyLarge?.copyWith(color: AtlasColors.onInkMuted),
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
                              decoration: const BoxDecoration(
                                borderRadius: BorderRadius.all(Radius.circular(AtlasRadii.pill)),
                                boxShadow: AtlasShadows.lift,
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
      builder: (context, box) => SizedBox(height: (box.maxWidth / 1.65).clamp(150.0, 210.0), child: _stage()),
    );
  }

  Widget _stage() {
    return Container(
      decoration: BoxDecoration(
        color: AtlasColors.cutout,
        borderRadius: BorderRadius.circular(AtlasCards.inner),
        border: Border.all(color: AtlasColors.surface.withValues(alpha: 0.6), width: 2),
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
    return const ExcludeSemantics(
      child: Opacity(opacity: 0.9, child: Icon(Icons.auto_awesome_rounded, size: 40, color: AtlasColors.onAccent)),
    );
  }
}

/// The weather beside the wardrobe: the owner's 3D icon, the temperature,
/// the place and one short tip.
class _WeatherTile extends ConsumerWidget {
  const _WeatherTile({this.inRow = false});

  /// Beside the wardrobe tile: as tall as it, the tip at the bottom.
  final bool inRow;

  static const _icons = {'clear', 'partly_cloudy', 'cloudy', 'rain', 'thunderstorm', 'snow', 'fog'};

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(weatherControllerProvider);
    final c = ref.read(weatherControllerProvider.notifier);
    final w = s.weather!;
    final icon = _icons.contains(w.condition) ? w.condition : 'cloudy';
    final place = s.source == LocationSource.city ? (s.city?.name ?? 'Shahar') : 'Joylashuvingiz';
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    return _Tile(
      key: const Key('home.weather'),
      // The full card (a city, my location, a retry) in a sheet.
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        builder: (_) => const SafeArea(
          child: Padding(
            padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.lg),
            child: WeatherCard(),
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The 3D icon a little larger than the number, centred on it: the
          // two weigh the same (the drawing fills about 3/4 of its square).
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Image.asset(
                'assets/weather/$icon.webp',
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
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AtlasColors.ink,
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
              'Eskirgan ma’lumot',
              key: const Key('weather.stale'),
              style: text.bodySmall?.copyWith(color: AtlasColors.warning),
            ),
          if (inRow) const Spacer(),
          const SizedBox(height: AtlasSpacing.xs),
          Container(
            key: const Key('home.weather.tip'),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: AtlasColors.accentSoft,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.checkroom_rounded, size: 14, color: AtlasColors.accentStrong),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    weatherTip(w.temperature, w.precipitationProbability),
                    style: text.labelSmall?.copyWith(color: AtlasColors.accentStrong, fontWeight: FontWeight.w700),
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
    final thumbs = [for (final item in overview?.newest ?? const <WardrobeItem>[]) ?thumbnailOf(item)];
    return _Tile(
      key: const Key('home.wardrobe'),
      onTap: () => context.go(AtlasRoutes.wardrobe),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        // Beside the weather: the title at the top, the count at the bottom.
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Garderobim',
            key: const Key('home.wardrobe.title'),
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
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
                      color: AtlasColors.accent,
                      fontSize: 36,
                      letterSpacing: -1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AtlasSpacing.xxs),
              Flexible(child: Text('ta kiyim', style: text.bodySmall, maxLines: 1)),
            ],
          ),
          if (thumbs.isNotEmpty) _Thumbnails(images: thumbs),
          if (failed) ...[
            const SizedBox(height: AtlasSpacing.xs),
            Text('Garderob yuklanmadi.', style: text.bodySmall?.copyWith(color: AtlasColors.error)),
            TextButton(
              key: const Key('home.wardrobe.retry'),
              onPressed: () => ref.read(wardrobeListProvider.notifier).refresh(),
              child: const Text('Qayta urinish'),
            ),
          ],
          if (count == 0) ...[
            const SizedBox(height: AtlasSpacing.xs),
            TextButton.icon(
              key: const Key('home.addItem'),
              onPressed: () => context.push(AtlasRoutes.wardrobeAdd),
              icon: const Icon(Icons.add_a_photo_outlined, size: 18),
              label: const Text('Qo‘shish'),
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
                          color: AtlasColors.cutout,
                          borderRadius: BorderRadius.circular(AtlasRadii.md),
                          border: Border.all(color: AtlasColors.hairline),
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
    final labelStyle = text.labelSmall?.copyWith(color: AtlasColors.ink, fontWeight: FontWeight.w700);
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
          color: selected ? AtlasColors.accentSoft : AtlasColors.lilac.withValues(alpha: 0.7),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AtlasCards.inner),
            side: BorderSide(color: selected ? AtlasColors.accentBright : AtlasColors.surface, width: 1.5),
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

    return _Tile(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Qayerga borasiz?', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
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
      decoration: const BoxDecoration(
        gradient: LinearGradient(colors: [AtlasColors.lilac, AtlasColors.surface]),
        borderRadius: _Tile.radius,
        boxShadow: AtlasShadows.tile,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('home.stylist'),
          borderRadius: _Tile.radius,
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
                        'Stilistdan so‘rang',
                        style: text.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AtlasColors.ink,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.xxs),
                      Text('Bugun nima kiyay?', style: text.bodyMedium?.copyWith(height: 1.2)),
                    ],
                  ),
                ),
                const SizedBox(width: AtlasSpacing.xs),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(gradient: _TodayCard._gradient, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, color: AtlasColors.onAccent, size: 20),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
