import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/providers.dart';
import 'data/app_support.dart';
import 'data/app_support_repository.dart';

final appSupportRepositoryProvider = Provider<AppSupportRepository>(
  (ref) => AppSupportRepository(ref.watch(atlasApiClientProvider)),
);

/// How to reach Lookly, read each time the About screen opens (the owner may
/// have changed it in the admin panel).
/// The network layer already retried; a failure shows at once, with a retry
/// the user taps (no automatic provider retries behind a spinner).
final appSupportProvider = FutureProvider.autoDispose<AppSupport>(
  (ref) => ref.watch(appSupportRepositoryProvider).get(),
  retry: (_, _) => null,
);
