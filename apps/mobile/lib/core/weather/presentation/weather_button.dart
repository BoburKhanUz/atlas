import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../catalog/outfit_labels.dart';
import '../../design/palette.dart';
import '../../design/tokens.dart';
import '../../design/weather_visuals.dart';
import '../../l10n/l10n.dart';
import '../../widgets/lucide_icon.dart';
import '../providers.dart';
import 'weather_card.dart';

/// The weather at the top of Home and Outfits (owner's canvas, 2026-12-30):
/// its icon and the temperature. A tap opens the whole weather in a sheet
/// (the city, the phone's location, a retry). While it is not known, the
/// location pin alone: the sheet asks for the city.
class WeatherButton extends ConsumerWidget {
  const WeatherButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = context.palette;
    final s = ref.watch(weatherControllerProvider);
    final w = s.weather;
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    final stale =
        w != null && (ref.read(weatherControllerProvider.notifier).isStale || s.status == WeatherStatus.failed);
    final place = s.source == LocationSource.city
        ? (s.city?.name ?? context.l10n.homeCity)
        : context.l10n.weatherYourLocation;
    final label = w == null
        ? context.l10n.weatherButtonUnknown
        : [
            context.l10n.weatherButton(place, spokenTemperature(w.temperature), w.conditionLabel.toLowerCase()),
            if (stale) context.l10n.homeStale,
          ].join('. ');
    void open() => showWeatherSheet(context);
    return Semantics(
      button: true,
      label: label,
      value: busy ? context.l10n.commonBusy : null,
      onTap: open,
      excludeSemantics: true,
      child: InkResponse(
        key: const Key('weather.button'),
        radius: 24,
        onTap: open,
        child: SizedBox(
          height: 48,
          child: Center(
            widthFactor: 1,
            child: Container(
              constraints: const BoxConstraints(minWidth: 44),
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 13),
              decoration: BoxDecoration(
                color: p.surface,
                borderRadius: AtlasRadii.box,
                border: Border.all(color: p.hairline),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (busy)
                    SizedBox.square(
                      dimension: 20,
                      child: Padding(
                        padding: const EdgeInsets.all(2),
                        child: CircularProgressIndicator(strokeWidth: 2, color: p.accent),
                      ),
                    )
                  else
                    LucideIcon(
                      w == null ? LucideGlyph.mapPin : OutfitLabels.weatherGlyph(w.condition),
                      key: w == null ? null : Key('weather.button.icon.${w.condition}'),
                      size: 20,
                      color: stale ? p.warning : p.accent,
                    ),
                  if (w != null) ...[
                    const SizedBox(width: 6),
                    Text(
                      '${w.temperature.round()}°',
                      key: const Key('weather.temp'),
                      // Beside an icon and in a button of a fixed height: up
                      // to a third larger, the whole weather is in the sheet.
                      textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                      style: Theme.of(context).textTheme.titleMedium
                          ?.copyWith(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
