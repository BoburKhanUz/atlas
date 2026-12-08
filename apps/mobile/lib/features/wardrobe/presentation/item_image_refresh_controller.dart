import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/time/refresh_throttle.dart';
import '../providers.dart';

/// Reloads one item when its photo's signed URL expired on its page, at most
/// once per [signedUrlRefreshInterval] (a report inside it is done when it
/// is over). Kept while the item's page watches it.
class ItemImageRefreshController extends Notifier<void> {
  ItemImageRefreshController(this.id);
  final String id;

  late RefreshThrottle _throttle;

  @override
  void build() {
    _throttle = RefreshThrottle.forSignedUrls(ref);
  }

  /// The shown photo's URL was rejected.
  void expired() {
    if (!ref.mounted) return;
    unawaited(_throttle.run(() async => ref.invalidate(wardrobeItemProvider(id)), later: expired));
  }
}
