import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'profile_repository.dart';

final profileRepositoryProvider = Provider<ProfileRepository>(
  (ref) => ProfileRepository(ref.watch(atlasApiClientProvider)),
);

/// The clock for the birth date rules (tests use a fixed one).
final birthDateClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);
