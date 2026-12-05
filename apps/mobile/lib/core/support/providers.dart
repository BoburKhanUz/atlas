import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../network/providers.dart';
import 'app_support.dart';
import 'app_support_repository.dart';

final appSupportRepositoryProvider = Provider<AppSupportRepository>(
  (ref) => AppSupportRepository(ref.watch(atlasApiClientProvider)),
);

/// How to reach Lookly, read each time a screen that shows it opens (About;
/// the sign-in screen of a blocked account), as the owner may have changed
/// it in the admin panel.
/// The network layer already retried; a failure shows at once, with a retry
/// the user taps (no automatic provider retries behind a spinner).
final appSupportProvider = FutureProvider.autoDispose<AppSupport>(
  (ref) => ref.watch(appSupportRepositoryProvider).get(),
  retry: (_, _) => null,
);
