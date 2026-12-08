import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/weather/providers.dart';
import '../../../features/outfits/providers.dart';
import '../../../features/wardrobe/providers.dart';

/// Home's decisions while it is open; its screen tells it when Home is shown
/// and when the app resumes.
///
/// Today's outfit is asked for once the wardrobe is known to have clothes
/// ([GenerateController.requestTodaysOutfit] decides whether to ask: once
/// per run of the app, without a location prompt). Weather is refreshed when
/// Home is shown or the app resumes and it is stale, also without a prompt
/// (a stored city, or a permission already granted).
class HomeController extends Notifier<void> {
  @override
  void build() {
    ref.listen(wardrobeListProvider.select((s) => s.overview?.count), (_, count) {
      if (count != null && count > 0) {
        unawaited(ref.read(generateControllerProvider.notifier).requestTodaysOutfit(wardrobeCount: count));
      }
    }, fireImmediately: true);
  }

  /// Home's first frame is on screen.
  void opened() => _refreshWeatherIfStale();

  /// The app came back from the background.
  void resumed() => _refreshWeatherIfStale();

  void _refreshWeatherIfStale() {
    if (ref.mounted) unawaited(ref.read(weatherControllerProvider.notifier).refreshIfStale());
  }
}
