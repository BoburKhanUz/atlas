import 'package:flutter/foundation.dart';

/// The app's id in Google Play (android/app/build.gradle.kts applicationId).
const androidApplicationId = 'uz.lookly.app';

/// Where the update screen sends the user to update Lookly: its Google Play
/// page on Android. iOS has no App Store record yet, so there is no link
/// until there is one (an iOS release gate, docs/release/mobile-release-readiness.md).
Uri? storeLinkFor(TargetPlatform platform) => switch (platform) {
  TargetPlatform.android => Uri.https('play.google.com', '/store/apps/details', {'id': androidApplicationId}),
  _ => null,
};
