import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/router.dart';
import '../../../core/design/tokens.dart';
import '../../../core/design/typography.dart';
import '../../../core/session/providers.dart';
import '../../../core/widgets/atlas_page.dart';
import '../../../core/widgets/signed_image.dart';
import '../../outfits/data/generated_outfits.dart' show NullableText;
import '../../outfits/data/outfits_repository.dart' show outfitOccasions;
import '../../outfits/presentation/generate_controller.dart' show GeneratePhase;
import '../../outfits/presentation/outfit_images.dart';
import '../../outfits/presentation/outfit_labels.dart';
import '../../outfits/providers.dart';
import '../../wardrobe/presentation/wardrobe_list_controller.dart' show ListStatus;
import '../../wardrobe/providers.dart';
import '../../weather/presentation/weather_card.dart';
import '../../weather/presentation/weather_controller.dart' show LocationSource, WeatherStatus;
import '../../weather/providers.dart';

/// Today, built to the owner's mockup (apps/mobile/design/m5-home.png): a
/// greeting, today's outfit, the weather and the wardrobe side by side,
/// quick occasions and the stylist.
///
/// Today's outfit is asked for once per run of the app, when there are
/// clothes, without a location prompt (the weather already known is used).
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

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: _refreshIfStale);
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshIfStale());
    // Today's outfit, once the wardrobe is known to have clothes.
    ref.listenManual(wardrobeListProvider, (_, s) {
      if (s.status != ListStatus.loading && s.failure == null && s.items.isNotEmpty) {
        ref.read(generateControllerProvider.notifier).suggestToday();
      }
    }, fireImmediately: true);
  }

  void _refreshIfStale() {
    if (mounted) ref.read(weatherControllerProvider.notifier).refreshIfStale();
  }

  @override
  void dispose() {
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
      header: _Header(now: DateTime.now()),
      onRefresh: () => ref.read(weatherControllerProvider.notifier).refresh(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xl),
          sliver: SliverList.list(
            children: [
              _TodayCard(onOpen: _openSuggestions),
              const SizedBox(height: AtlasSpacing.md),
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
                              SizedBox(width: AtlasSpacing.md),
                              Expanded(child: _WardrobeTile()),
                            ],
                          ),
                        )
                      : const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _WeatherTile(),
                            SizedBox(height: AtlasSpacing.md),
                            _WardrobeTile(),
                          ],
                        ),
                )
              else ...[
                const WeatherCard(),
                const SizedBox(height: AtlasSpacing.md),
                const _WardrobeTile(),
              ],
              const SizedBox(height: AtlasSpacing.md),
              _Occasions(onPick: (o) => _openSuggestions(occasion: o, generate: true)),
              const SizedBox(height: AtlasSpacing.md),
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

/// A white card of the Home grid (the mockup's 28 px corners, a soft violet shadow).
class _Tile extends StatelessWidget {
  const _Tile({required this.child, this.onTap, this.padding = const EdgeInsets.all(AtlasSpacing.md), super.key});

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsets padding;

  static const radius = BorderRadius.all(Radius.circular(28));

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AtlasColors.surface,
        borderRadius: radius,
        boxShadow: [BoxShadow(color: Color(0x145B21B6), blurRadius: 24, offset: Offset(0, 8))],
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
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.sm, AtlasSpacing.screen, AtlasSpacing.md),
      child: _Tile(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.lg, AtlasSpacing.md, AtlasSpacing.md, AtlasSpacing.md),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(uzbekDate(now), key: const Key('home.date'), style: text.bodyMedium),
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
                  width: 56,
                  height: 56,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AtlasColors.accentSoft,
                    border: Border.all(color: AtlasColors.surface, width: 3),
                    boxShadow: const [BoxShadow(color: Color(0x1F5B21B6), blurRadius: 12, offset: Offset(0, 4))],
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
    final wardrobe = ref.watch(wardrobeListProvider);
    final empty = wardrobe.status != ListStatus.loading && wardrobe.failure == null && wardrobe.items.isEmpty;
    final generate = ref.watch(generateControllerProvider);
    final first = generate.result?.outfits.firstOrNull;
    final busy = !empty && generate.phase == GeneratePhase.generating;
    final String line;
    if (empty) {
      line = 'Kiyimlaringizni qo‘shing — obrazlar shulardan tuziladi.';
    } else if (first == null && !busy) {
      line = 'Garderobingizdagi kiyimlardan ob-havo va vaziyatga mos obrazlar.';
    } else {
      line = '';
    }
    return Container(
      key: const Key('home.today'),
      decoration: const BoxDecoration(
        gradient: _gradient,
        borderRadius: BorderRadius.all(Radius.circular(32)),
        boxShadow: [BoxShadow(color: Color(0x335B21B6), blurRadius: 30, offset: Offset(0, 12))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        children: [
          const Positioned(top: 18, right: 22, child: _Sparkles()),
          Padding(
            padding: const EdgeInsets.all(AtlasSpacing.lg),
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
                  style: text.headlineMedium?.copyWith(color: AtlasColors.onAccent, fontWeight: FontWeight.w800),
                ),
                if (line.isNotEmpty) ...[
                  const SizedBox(height: AtlasSpacing.xs),
                  Text(line, style: text.bodyLarge?.copyWith(color: AtlasColors.onInkMuted)),
                ],
                if (first != null || busy) ...[
                  const SizedBox(height: AtlasSpacing.md),
                  _Platform(
                    children: [
                      if (first != null)
                        for (final item in first.items.take(4))
                          GeneratedItemImage(itemId: item.id, imageUrl: item.imageUrl.text)
                      else
                        for (var i = 0; i < 3; i++) const SizedBox.shrink(),
                    ],
                  ),
                ],
                const SizedBox(height: AtlasSpacing.md),
                Center(
                  child: FilledButton(
                    key: const Key('home.outfits'),
                    style: FilledButton.styleFrom(
                      backgroundColor: AtlasColors.surface,
                      foregroundColor: AtlasColors.accent,
                      minimumSize: const Size(200, 52),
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

/// The clothes of today's outfit standing on a light, frosted platform.
class _Platform extends StatelessWidget {
  const _Platform({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 132,
      padding: const EdgeInsets.all(AtlasSpacing.sm),
      decoration: BoxDecoration(
        color: AtlasColors.surface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          for (final (i, child) in children.indexed) ...[
            if (i > 0) const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: ColoredBox(color: AtlasColors.background, child: child),
              ),
            ),
          ],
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
          Row(
            children: [
              Image.asset(
                'assets/weather/$icon.webp',
                key: Key('home.weather.icon.$icon'),
                width: 52,
                height: 52,
                excludeFromSemantics: true,
              ),
              const SizedBox(width: AtlasSpacing.xs),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    OutfitLabels.temperature(w.temperature),
                    key: const Key('weather.temp'),
                    style: text.headlineLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                  ),
                ),
              ),
              if (busy) const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            ],
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text('$place · ${w.conditionLabel}', style: text.bodyMedium, maxLines: 2, overflow: TextOverflow.ellipsis),
          if (c.isStale || s.status == WeatherStatus.failed)
            Text(
              'Eskirgan ma’lumot',
              key: const Key('weather.stale'),
              style: text.bodySmall?.copyWith(color: AtlasColors.warning),
            ),
          if (inRow) const Spacer(),
          const SizedBox(height: AtlasSpacing.sm),
          Container(
            key: const Key('home.weather.tip'),
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: 6),
            decoration: BoxDecoration(
              color: AtlasColors.accentSoft,
              borderRadius: BorderRadius.circular(AtlasRadii.pill),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.checkroom_rounded, size: 16, color: AtlasColors.accentStrong),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    weatherTip(w.temperature, w.precipitationProbability),
                    style: text.labelMedium?.copyWith(color: AtlasColors.accentStrong),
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

/// One short clothing tip for the weather (no AI; the outfits use the full
/// weather).
String weatherTip(num temperature, num rainChance) {
  if (rainChance >= 50) return 'Soyabon oling';
  if (temperature < 0) return 'Issiq kiyining';
  if (temperature < 10) return 'Palto mos keladi';
  if (temperature < 18) return 'Kurtka mos keladi';
  if (temperature < 25) return 'Yengil qatlamlar';
  return 'Yengil kiyim';
}

/// The wardrobe's count and its newest clothes.
class _WardrobeTile extends ConsumerWidget {
  const _WardrobeTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final text = Theme.of(context).textTheme;
    final s = ref.watch(wardrobeListProvider);
    final loaded = s.status != ListStatus.loading && s.failure == null && s.category == 'all';
    final count = s.items.length;
    final thumbs = [for (final item in s.items.take(3)) ?thumbnailOf(item)];
    return _Tile(
      key: const Key('home.wardrobe'),
      onTap: () => context.go(AtlasRoutes.wardrobe),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Garderobim', key: const Key('home.wardrobe.title'), style: text.titleMedium),
          const SizedBox(height: AtlasSpacing.xs),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        loaded ? (s.hasMore ? '$count+' : '$count') : '…',
                        style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.accent),
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text('ta kiyim', style: text.bodyMedium),
                    ),
                  ],
                ),
              ),
              if (thumbs.isNotEmpty) _Stack(images: thumbs),
            ],
          ),
          if (loaded && count == 0) ...[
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

/// Up to three thumbnails fanned out like cards.
class _Stack extends StatelessWidget {
  const _Stack({required this.images});
  final List<SignedImageRef> images;

  @override
  Widget build(BuildContext context) {
    const size = 48.0;
    const step = 12.0;
    return ExcludeSemantics(
      child: SizedBox(
        width: size + step * (images.length - 1),
        height: size * 1.25,
        child: Stack(
          children: [
            for (final (i, image) in images.reversed.indexed)
              Positioned(
                right: step * i,
                top: 4.0 * i,
                child: Container(
                  width: size,
                  height: size * 1.15,
                  decoration: BoxDecoration(
                    color: AtlasColors.background,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AtlasColors.surface, width: 2),
                    boxShadow: const [BoxShadow(color: Color(0x1A1F1147), blurRadius: 8, offset: Offset(0, 3))],
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: SignedImage(image: image),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// "Qayerga borasiz?": the occasions with the owner's 3D icons.
class _Occasions extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return _Tile(
      padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md),
            child: Text('Qayerga borasiz?', style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          ),
          const SizedBox(height: AtlasSpacing.sm),
          SizedBox(
            height: 92 + MediaQuery.textScalerOf(context).scale(16),
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md),
              scrollDirection: Axis.horizontal,
              itemCount: outfitOccasions.length,
              separatorBuilder: (_, _) => const SizedBox(width: AtlasSpacing.xs),
              itemBuilder: (context, i) {
                final o = outfitOccasions[i];
                // As wide as its label ("Uchrashuv" is never cut), at least 76.
                return ConstrainedBox(
                  constraints: const BoxConstraints(minWidth: 76),
                  child: Material(
                    color: AtlasColors.background,
                    borderRadius: BorderRadius.circular(20),
                    child: InkWell(
                      key: Key('home.occasion.$o'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => onPick(o),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: AtlasSpacing.sm, horizontal: 10),
                        child: Column(
                          children: [
                            Image.asset(
                              'assets/occasion/${_icons[o] ?? 'other'}.webp',
                              width: 48,
                              height: 48,
                              excludeFromSemantics: true,
                            ),
                            const SizedBox(height: 6),
                            Text(
                              OutfitLabels.occasion(o),
                              style: text.labelLarge?.copyWith(color: AtlasColors.ink),
                              maxLines: 1,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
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
        gradient: LinearGradient(colors: [Color(0xFFF4EEFF), AtlasColors.surface]),
        borderRadius: _Tile.radius,
        boxShadow: [BoxShadow(color: Color(0x145B21B6), blurRadius: 24, offset: Offset(0, 8))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('home.stylist'),
          borderRadius: _Tile.radius,
          onTap: () => context.push(AtlasRoutes.stylistNew),
          child: Padding(
            padding: const EdgeInsets.all(AtlasSpacing.md),
            child: Row(
              children: [
                const StylistAvatar(size: 56),
                const SizedBox(width: AtlasSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Stilistdan so‘rang',
                        style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
                      ),
                      const SizedBox(height: 2),
                      Text('Bugun nima kiyay?', style: text.bodyMedium),
                    ],
                  ),
                ),
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(gradient: _TodayCard._gradient, shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, color: AtlasColors.onAccent),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The stylist's face: a white sparkle on a violet circle, as on the intro
/// slide.
class StylistAvatar extends StatelessWidget {
  const StylistAvatar({super.key, this.size = 48});
  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFC084FC), AtlasColors.accentBright, AtlasColors.accent],
          ),
          boxShadow: [BoxShadow(color: Color(0x335B21B6), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Icon(Icons.auto_awesome, color: AtlasColors.onAccent, size: size * 0.5),
      ),
    );
  }
}
