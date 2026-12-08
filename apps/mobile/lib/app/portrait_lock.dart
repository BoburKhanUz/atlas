import 'package:flutter/services.dart';

/// The app has no landscape layouts: it runs in portrait only.
///
/// The Android manifest and the iOS Info.plist say the same, so the launch
/// screen does not rotate before this runs.
Future<void> lockPortrait() => SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
