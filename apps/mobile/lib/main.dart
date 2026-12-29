import 'dart:async';
import 'dart:io' show Platform;

import 'package:atlas_api/atlas_api.dart' show ClientErrorReportKindEnum;
import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'app/app.dart';
import 'app/portrait_lock.dart';
import 'core/config/build_info.dart';
import 'core/config/environment_config.dart';
import 'core/design/theme_preference.dart';
import 'core/logging/android_crashes.dart';
import 'core/logging/app_log.dart';
import 'core/logging/crash_reporter.dart';
import 'core/media/photo_picker.dart';
import 'core/network/api_failure.dart';
import 'core/network/providers.dart';
import 'core/session/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await lockPortrait();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(const ['Manrope'], await rootBundle.loadString('assets/fonts/Manrope-OFL.txt'));
    yield LicenseEntryWithLineBreaks(const ['Lucide'], await rootBundle.loadString('assets/licenses/lucide.txt'));
  });
  // Fails fast on a missing or invalid configuration (see config/README.md).
  final config = AtlasEnvironmentConfig.fromEnvironment();
  AppLog.policy = config.logPolicy;
  // Crash monitoring: errors go to our own server log (docs/ai/monitoring.md).
  final crashes = CrashReporter(
    send: httpErrorReportSender(config),
    appVersion: atlasAppVersion,
    platform: devicePlatform(),
    osVersion: deviceOsVersion(),
  )..install();
  // Errors that controllers caught and showed, but that nobody expected.
  UnexpectedErrors.report = (error, stack) => crashes.record(error, stack, kind: ClientErrorReportKindEnum.dart);
  // Crashes outside Dart that ended an earlier run.
  if (Platform.isAndroid) unawaited(crashes.reportAndroidCrashes(const MethodChannelAndroidCrashRecords()));
  // A selfie Android kept when it stopped the app over the camera.
  unawaited(PlatformPhotoPicker().discardLostSelfieAtStart());
  AppLog.info('Lookly starting (${config.environment.name})');
  // The look chosen in the profile, read before the first frame (bounded):
  // the app opens in it instead of flashing the phone's look first.
  final store = platformSecureKeyValueStore();
  final look = await readStartupThemePreference(store);
  runApp(
    ProviderScope(
      overrides: [
        environmentConfigProvider.overrideWithValue(config),
        crashReporterProvider.overrideWithValue(crashes),
        secureKeyValueStoreProvider.overrideWithValue(store),
        startupThemePreferenceProvider.overrideWithValue(look),
      ],
      child: const AtlasApp(),
    ),
  );
}
