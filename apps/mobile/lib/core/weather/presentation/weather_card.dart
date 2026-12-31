import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/palette.dart';
import '../../design/tokens.dart';
import '../../design/weather_visuals.dart';
import '../../format/app_date.dart' show clockTime;
import '../../l10n/l10n.dart';
import '../../widgets/lookly_card.dart';
import '../../widgets/lookly_pill_button.dart';
import '../../widgets/lucide_icon.dart';
import '../data/cities.dart';
import '../data/device_locator.dart';
import '../domain/weather_tip.dart';
import '../providers.dart';
import 'weather_controller.dart';

/// The full weather card (M5.21.1, in the approved style): on Home and
/// Outfits while the weather is unknown, and in the sheet Home's weather tile
/// and the Outfits strip open. Location is never asked for until the user
/// taps; a manual city is always offered. [framed]: a frosted card (false in
/// the sheet, which is the card's own surface).
class WeatherCard extends ConsumerWidget {
  const WeatherCard({super.key, this.framed = true});
  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(weatherControllerProvider);
    final c = ref.read(weatherControllerProvider.notifier);
    final text = Theme.of(context).textTheme;
    final weather = s.weather;
    final busy = s.status == WeatherStatus.locating || s.status == WeatherStatus.loading;
    final where = s.source == LocationSource.city
        ? s.city?.name
        : (s.source == LocationSource.device ? context.l10n.weatherYourLocation : null);
    final spinner = SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(strokeWidth: 2, color: context.palette.accent),
    );

    Widget body;
    if (weather != null) {
      final icon = weatherIconCondition(weather.condition);
      body = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // The condition beside the number when it fits whole, else under it
          // (a small phone, large text, "+24°" and "Momaqaldiroq").
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: AtlasSpacing.sm,
            runSpacing: AtlasSpacing.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Image.asset(
                    weatherIconAsset(weather.condition),
                    key: Key('weather.card.icon.$icon'),
                    width: 64,
                    height: 64,
                    excludeFromSemantics: true,
                  ),
                  const SizedBox(width: AtlasSpacing.xs),
                  Text(
                    signedTemperature(weather.temperature),
                    key: const Key('weather.temp'),
                    semanticsLabel: spokenTemperature(weather.temperature),
                    style: text.displaySmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
                      fontSize: 36,
                      letterSpacing: -1,
                      height: 1,
                    ),
                  ),
                  if (busy) ...[const SizedBox(width: AtlasSpacing.sm), spinner],
                ],
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    weather.conditionLabel,
                    key: const Key('weather.condition'),
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
                  ),
                  Text(
                    context.l10n.weatherDetails(
                      signedTemperature(weather.feelsLike),
                      weather.precipitationProbability.round(),
                    ),
                    key: const Key('weather.details'),
                    semanticsLabel: context.l10n.weatherDetailsSpoken(
                      spokenTemperature(weather.feelsLike),
                      weather.precipitationProbability.round(),
                    ),
                    style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(top: AtlasSpacing.xs),
            child: Text(
              weatherTip(weather.temperature, weather.precipitationProbability),
              key: const Key('weather.tip'),
              style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600, color: context.palette.ink),
            ),
          ),
          if (c.isStale || s.status == WeatherStatus.failed)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs),
              child: Text(
                context.l10n.weatherStale(clockTime(weather.fetchedAt)),
                key: const Key('weather.stale'),
                style: text.bodySmall?.copyWith(color: context.palette.warning),
              ),
            ),
        ],
      );
    } else if (busy) {
      body = Row(
        children: [
          spinner,
          const SizedBox(width: AtlasSpacing.sm),
          Expanded(
            child: Text(
              s.status == WeatherStatus.locating ? context.l10n.weatherLocating : context.l10n.weatherLoading,
              style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
          ),
        ],
      );
    } else {
      body = Text(
        _prompt(s),
        key: const Key('weather.message'),
        style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
      );
    }

    // The actions in the order they matter; the first is the violet one.
    // When the message asks for a city (location refused, or not found), the
    // city comes first. The phone's location: the crosshair; a city: the pin.
    final city = (
      const Key('weather.city'),
      s.source == LocationSource.city ? context.l10n.weatherChangeCity : context.l10n.weatherChooseCity,
      LucideGlyph.mapPin,
      busy ? null : () => showCityPicker(context, ref),
    );
    final cityFirst = s.issue == LocationIssue.denied || s.issue == LocationIssue.unavailable;
    final actions = <(Key, String, LucideGlyph, VoidCallback?)>[
      if (cityFirst) city,
      if (weather == null && !busy && s.status != WeatherStatus.noLocation)
        (const Key('weather.locate'), context.l10n.weatherSee, LucideGlyph.locateFixed, c.locate),
      if (s.status == WeatherStatus.failed)
        (const Key('weather.retry'), context.l10n.commonRetry, LucideGlyph.refresh, busy ? null : c.refresh),
      if (s.issue == LocationIssue.deniedForever || s.issue == LocationIssue.serviceDisabled)
        (
          const Key('weather.settings'),
          context.l10n.weatherOpenSettings,
          LucideGlyph.slidersHorizontal,
          c.openSettings,
        ),
      if (s.issue == LocationIssue.denied || s.issue == LocationIssue.timeout || s.issue == LocationIssue.unavailable)
        (
          const Key('weather.useDevice'),
          context.l10n.weatherRelocate,
          LucideGlyph.locateFixed,
          busy ? null : c.useDeviceLocation,
        ),
      if (!cityFirst) city,
      if (s.source == LocationSource.city)
        (
          const Key('weather.myLocation'),
          context.l10n.weatherMyLocation,
          LucideGlyph.locateFixed,
          busy ? null : c.useDeviceLocation,
        ),
    ];

    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            context.l10n.weatherTitle,
            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
          ),
        ),
        if (where != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                LucideIcon(LucideGlyph.mapPin, size: 16, color: context.palette.textSecondary),
                const SizedBox(width: AtlasSpacing.xxs),
                Expanded(
                  child: Text(where, style: text.bodyMedium?.copyWith(color: context.palette.textSecondary)),
                ),
              ],
            ),
          ),
        const SizedBox(height: AtlasSpacing.sm),
        body,
        const SizedBox(height: AtlasSpacing.md),
        for (final (i, (key, label, glyph, onPressed)) in actions.indexed) ...[
          if (i > 0) const SizedBox(height: AtlasSpacing.xs),
          LooklyPillButton(key: key, label: label, glyph: glyph, filled: i == 0, expand: true, onPressed: onPressed),
        ],
      ],
    );
    return framed
        ? LooklyCard(key: const Key('weather.card'), child: content)
        : KeyedSubtree(key: const Key('weather.card'), child: content);
  }

  static String _prompt(WeatherState s) => switch (s.issue) {
    LocationIssue.denied => AppStrings.current.weatherDenied,
    LocationIssue.deniedForever => AppStrings.current.weatherDeniedForever,
    LocationIssue.serviceDisabled => AppStrings.current.weatherServiceOff,
    LocationIssue.timeout => AppStrings.current.weatherTimeout,
    LocationIssue.unavailable => AppStrings.current.weatherUnavailable,
    null when s.status == WeatherStatus.failed => s.failure?.userMessage ?? AppStrings.current.weatherFailed,
    null => AppStrings.current.weatherWhy,
  };
}

/// Chooses the city of the app's weather.
Future<void> showCityPicker(BuildContext context, WidgetRef ref) async {
  final s = ref.read(weatherControllerProvider);
  final chosen = s.source == LocationSource.city ? s.city?.id : null;
  // Read before the sheet opens: the card that opened it may be gone when a
  // city is picked (the weather arrived meanwhile and Home shows its tile).
  final controller = ref.read(weatherControllerProvider.notifier);
  final city = await pickCity(context, chosen: chosen);
  if (city != null) await controller.chooseCity(city);
}

/// The manual city list (no geocoding service), above the tab bar: a white
/// sheet, the title, one row per city with the [chosen] id's marked. Null when
/// it was closed without a choice.
Future<City?> pickCity(BuildContext context, {String? chosen}) => showModalBottomSheet<City>(
  context: context,
  useRootNavigator: true,
  isScrollControlled: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  barrierColor: context.palette.scrim,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  builder: (context) => _CityList(chosen: chosen),
);

class _CityList extends StatelessWidget {
  const _CityList({required this.chosen});
  final String? chosen;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.sm),
              child: Semantics(
                header: true,
                child: Text(
                  context.l10n.weatherPickCity,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink,
                    fontSize: 22,
                  ),
                ),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
                itemCount: Cities.all.length,
                separatorBuilder: (_, _) => Divider(height: 1, thickness: 1, color: context.palette.hairline),
                itemBuilder: (context, i) {
                  final c = Cities.all[i];
                  final selected = c.id == chosen;
                  return Semantics(
                    key: Key('city.${c.id}'),
                    button: true,
                    selected: selected,
                    label: c.name,
                    excludeSemantics: true,
                    onTap: () => Navigator.pop(context, c),
                    child: InkWell(
                      onTap: () => Navigator.pop(context, c),
                      borderRadius: BorderRadius.circular(AtlasCards.inner),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 56),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xs, vertical: AtlasSpacing.xs),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  c.name,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                    color: selected ? context.palette.accentStrong : context.palette.ink,
                                  ),
                                ),
                              ),
                              if (selected) LucideIcon(LucideGlyph.check, size: 22, color: context.palette.accent),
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
      ),
    );
  }
}

/// The full [WeatherCard] (a city, my location, a retry) in a white sheet
/// above the tab bar, as tall as its content (Home's weather tile and the
/// Outfits strip); it scrolls when the content is taller than the screen.
Future<void> showWeatherSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  useRootNavigator: true,
  showDragHandle: true,
  backgroundColor: context.palette.surface,
  barrierColor: context.palette.scrim,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  isScrollControlled: true,
  builder: (_) => const SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.lg),
      child: WeatherCard(framed: false),
    ),
  ),
);
