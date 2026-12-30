import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../logging/app_log.dart';
import '../network/api_failure.dart';
import '../network/providers.dart';
import 'data/worn_days_repository.dart';

/// The clock [lastWornProvider] reads "today" from.
final lastWornClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final wornDaysRepositoryProvider = Provider<WornDaysRepository>(
  (ref) => WornDaysRepository(ref.watch(atlasApiClientProvider)),
);

/// The last day, in the past 60, on which an outfit with the garment of the
/// given photo was marked worn; null when there is none, and when the calendar
/// could not be read (asked once, never again by itself).
final lastWornProvider = FutureProvider.autoDispose.family<DateTime?, String>(retry: (_, _) => null, (
  ref,
  imageId,
) async {
  // Today in Tashkent, as the server judges the calendar.
  final now = ref.watch(lastWornClockProvider)().toUtc().add(const Duration(hours: 5));
  final today = DateTime.utc(now.year, now.month, now.day);
  try {
    final days = await ref
        .watch(wornDaysRepositoryProvider)
        .daysWorn(imageId, from: today.subtract(const Duration(days: 60)), to: today);
    return days.lastOrNull;
  } catch (error, stack) {
    AppLog.info('last worn day not read: ${failureOf(error, stack).describe()}');
    return null;
  }
});
