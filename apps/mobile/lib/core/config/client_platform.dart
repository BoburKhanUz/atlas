import 'package:flutter/foundation.dart';

/// The header that names the phone's platform to the server, which applies
/// that platform's update policy (docs/plan/P0-app-policy.md, Platform
/// detection).
const platformHeader = 'X-Lookly-Platform';

/// The value of [platformHeader]: `android` or `ios`. Null on any other
/// platform (a desktop build in development): the header is then left out,
/// and the server applies its own setting, as for an app without the header.
String? platformHeaderValue([TargetPlatform? platform]) => switch (platform ?? defaultTargetPlatform) {
  TargetPlatform.android => 'android',
  TargetPlatform.iOS => 'ios',
  _ => null,
};
