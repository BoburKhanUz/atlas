import 'package:flutter/foundation.dart';

/// The app's id in Google Play (android/app/build.gradle.kts applicationId).
const androidApplicationId = 'uz.lookly.app';

/// The only store each platform's link may lead to.
const _storeHosts = {TargetPlatform.android: 'play.google.com', TargetPlatform.iOS: 'apps.apple.com'};

/// Printable ASCII only, as the contract's storeUrl pattern allows.
final _printableAscii = RegExp(r'^[!-~]+$');

/// Where Lookly is updated on [platform]: the store link the owner set in
/// the admin panel ([server], docs/plan/P0-app-policy.md) when it is an
/// https page of that platform's store, else the built-in Google Play page
/// on Android. iOS has no built-in link: without the server's there is
/// none (an iOS release gate, docs/release/mobile-release-readiness.md).
Uri? storeLinkFor(TargetPlatform platform, {Uri? server}) =>
    _fromServer(platform, server) ??
    switch (platform) {
      TargetPlatform.android => Uri.https('play.google.com', '/store/apps/details', {'id': androidApplicationId}),
      _ => null,
    };

Uri? _fromServer(TargetPlatform platform, Uri? link) {
  final host = _storeHosts[platform];
  if (link == null || host == null) return null;
  final text = link.toString();
  final valid =
      text.length <= 2048 &&
      text.startsWith('https://$host/') &&
      _printableAscii.hasMatch(text) &&
      link.scheme == 'https' &&
      link.host == host &&
      !link.hasPort &&
      link.userInfo.isEmpty;
  return valid ? link : null;
}
