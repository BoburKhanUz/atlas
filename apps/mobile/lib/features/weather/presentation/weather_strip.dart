import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'weather_card.dart';

/// The weather in one compact card (the Outfits mockup): the owner's 3D icon,
/// "+8°" and "Toshkent · Bulutli"; a tap opens the full [WeatherCard] (a city,
/// my location, a retry) in a sheet. While the weather is not known, the full
/// card itself, so the user can allow the location or pick a city.
class WeatherStrip extends ConsumerWidget {
  const WeatherStrip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(weatherControllerProvider);
    final c = ref.read(weatherControllerProvider.notifier);
    final w = s.weather;
    if (w == null) return const WeatherCard();
    final text = Theme.of(context).textTheme;
    final place = s.source == LocationSource.city ? (s.city?.name ?? 'Shahar') : 'Joylashuvingiz';
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    return Semantics(
      hint: 'Shahar yoki joylashuvni o‘zgartirish',
      child: LooklyCard(
        key: const Key('weather.strip'),
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.xxs, AtlasSpacing.sm, AtlasSpacing.xxs),
        onTap: () => showWeatherSheet(context),
        child: Row(
          children: [
            Image.asset(
              weatherIconAsset(w.condition),
              key: Key('weather.strip.icon.${weatherIconCondition(w.condition)}'),
              width: 56,
              height: 56,
              excludeFromSemantics: true,
            ),
            Container(
              width: 1,
              height: 40,
              margin: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md),
              color: AtlasColors.hairline,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    signedTemperature(w.temperature),
                    key: const Key('weather.temp'),
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: AtlasColors.ink,
                      fontSize: 32,
                      letterSpacing: -1,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    '$place · ${w.conditionLabel}',
                    style: text.bodyMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (c.isStale || s.status == WeatherStatus.failed)
                    Text(
                      'Eskirgan ma’lumot',
                      key: const Key('weather.stale'),
                      style: text.bodySmall?.copyWith(color: AtlasColors.warning),
                    ),
                ],
              ),
            ),
            if (busy)
              const SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: AtlasColors.accent),
              )
            else
              // A cue that the card opens: the city and the location live there.
              const LucideIcon(LucideGlyph.chevronRight, color: AtlasColors.textSecondary),
          ],
        ),
      ),
    );
  }
}

/// The full [WeatherCard] (a city, my location, a retry) in a bottom sheet
/// as tall as its content (Home's weather tile and the Outfits weather
/// card); it scrolls when the content is taller than the screen.
Future<void> showWeatherSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  backgroundColor: AtlasColors.surface,
  isScrollControlled: true,
  builder: (_) => const SafeArea(
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.lg),
      child: WeatherCard(),
    ),
  ),
);
