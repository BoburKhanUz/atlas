import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import '../../core/widgets/signed_image.dart' show mediaFetcherProvider;
import 'data/outfit_share_picture.dart';
import 'data/outfits_repository.dart';
import 'domain/calendar.dart';
import 'presentation/calendar_controller.dart';
import 'presentation/generate_controller.dart';
import 'presentation/generated_item_image_controller.dart';
import 'presentation/outfit_detail_controller.dart';
import 'presentation/outfit_list_controller.dart';
import 'presentation/outfit_share_controller.dart';
import 'presentation/today_worn_controller.dart';

final outfitsRepositoryProvider = Provider<OutfitsRepository>(
  (ref) => OutfitsRepository(ref.watch(atlasApiClientProvider)),
);

/// The seed of a generation ("Boshqa variant" = a new seed).
final outfitSeedProvider = Provider<int Function()>(
  (ref) =>
      () => DateTime.now().millisecondsSinceEpoch,
);

/// The clock that bounds reading the stylist's choice after a generation
/// (a minute).
final outfitPickClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The candidates, the chosen occasion and per-candidate save/feedback state
/// (rebuilt per user).
final generateControllerProvider = NotifierProvider<GenerateController, GenerateState>(GenerateController.new);

/// Saved (true) or recent (false) outfits.
final outfitListProvider = NotifierProvider.autoDispose.family<OutfitListController, OutfitListState, bool>(
  OutfitListController.new,
);

/// The image of a generated outfit item, per wardrobe item id (read again
/// when its bare signed URL is rejected).
final generatedItemImageProvider = NotifierProvider.autoDispose
    .family<GeneratedItemImageController, GeneratedItemImageState, String>(GeneratedItemImageController.new);

final outfitDetailControllerProvider = NotifierProvider.autoDispose
    .family<OutfitDetailController, OutfitDetailState, String>(OutfitDetailController.new);

/// Makes an outfit's shared picture (R2) from its photos and the Lookly mark.
final outfitSharePictureProvider = Provider<OutfitSharePicture>(
  (ref) => OutfitSharePicture(
    fetch: ref.watch(mediaFetcherProvider),
    loadAsset: rootBundle.load,
    hasNetwork: ref.watch(deviceNetworkProvider).hasNetwork,
  ),
);

/// "Ulashish" on an outfit's page, per outfit id.
final outfitShareControllerProvider = NotifierProvider.autoDispose
    .family<OutfitShareController, OutfitShareState, String>(OutfitShareController.new);

/// The clock the calendar reads "today" from (the Tashkent date of it).
final calendarClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// The Kalendar tab's month and its days.
final calendarControllerProvider = NotifierProvider.autoDispose<CalendarController, CalendarState>(
  CalendarController.new,
);

/// The day the calendar is asked to open (Home's week); null: none.
final calendarDayProvider = NotifierProvider<CalendarDayWanted, CalendarDate?>(CalendarDayWanted.new);

class CalendarDayWanted extends Notifier<CalendarDate?> {
  @override
  CalendarDate? build() => null;

  void open(CalendarDate day) => state = day;
  void done() => state = null;
}

/// Counts the calendar changes made in this run of the app: a day set or
/// cleared, an outfit renamed or deleted (its days show its name, or go with
/// it). The morning reminder (the app layer) schedules again on each one.
final calendarChangesProvider = NotifierProvider<CalendarChanges, int>(CalendarChanges.new);

class CalendarChanges extends Notifier<int> {
  @override
  int build() => 0;

  void changed() => state++;
}

/// "Bugun kiydim" on a saved outfit's page, per outfit id.
final todayWornProvider = NotifierProvider.autoDispose.family<TodayWornController, TodayWornState, String>(
  TodayWornController.new,
);

enum OutfitsTab { suggest, saved, recent, calendar }

/// The visible section of the Outfits tab.
final outfitsTabProvider = NotifierProvider<OutfitsTabController, OutfitsTab>(OutfitsTabController.new);

class OutfitsTabController extends Notifier<OutfitsTab> {
  @override
  OutfitsTab build() => OutfitsTab.suggest;

  void show(OutfitsTab tab) {
    // A day still waiting for its month is not wanted on another tab.
    if (tab != OutfitsTab.calendar) ref.read(calendarDayProvider.notifier).done();
    state = tab;
  }
}
