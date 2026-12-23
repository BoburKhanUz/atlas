import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/palette.dart';
import '../../design/tokens.dart';
import '../../design/weather_visuals.dart';
import '../../l10n/l10n.dart';
import '../../widgets/lookly_card.dart';
import '../../widgets/lucide_icon.dart';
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
    final place = s.source == LocationSource.city
        ? (s.city?.name ?? context.l10n.homeCity)
        : context.l10n.weatherYourLocation;
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    return Semantics(
      hint: context.l10n.weatherStripHint,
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
              color: context.palette.hairline,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    signedTemperature(w.temperature),
                    key: const Key('weather.temp'),
                    semanticsLabel: spokenTemperature(w.temperature),
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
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
                      context.l10n.homeStale,
                      key: const Key('weather.stale'),
                      style: text.bodySmall?.copyWith(color: context.palette.warning),
                    ),
                ],
              ),
            ),
            if (busy)
              SizedBox.square(
                dimension: 16,
                child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.accent),
              )
            else
              // A cue that the card opens: the city and the location live there.
              LucideIcon(LucideGlyph.chevronRight, color: context.palette.textSecondary),
          ],
        ),
      ),
    );
  }
}
