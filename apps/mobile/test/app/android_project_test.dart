import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The Android project's release settings (docs/release/android-release.md). The
// finished App Bundle is checked by tool/release/verify_aab.py in CI's job
// android-release; these keep the project files right without a build.
void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final buildTypes = gradle.substring(gradle.indexOf('    buildTypes {'), gradle.indexOf('// Release signing guard'));
  final debug = buildTypes.substring(buildTypes.indexOf('debug {'), buildTypes.indexOf('release {'));
  final release = buildTypes.substring(buildTypes.indexOf('release {'));

  test('the app id and the SDK levels are written out, not taken from Flutter', () {
    expect(gradle, contains('applicationId = "uz.lookly.app"'));
    expect(gradle, contains('compileSdk = 37'));
    expect(gradle, contains('minSdk = 24'));
    expect(gradle, contains('targetSdk = 36'));
  });

  test('the release build is shrunk, and never signed with the debug key by default', () {
    expect(release, contains('isMinifyEnabled = true'));
    expect(release, contains('isShrinkResources = true'));
    expect(release, contains('hasReleaseKey -> signingConfigs.getByName("release")'));
    expect(release, contains('allowDebugSigning -> signingConfigs.getByName("debug")'));
    expect(release, contains('else -> null'));
    expect(release, isNot(contains('isDebuggable')));
  });

  test('the debug app is an app of its own, by its id and its name', () {
    expect(debug, contains('applicationIdSuffix = ".debug"'));
    expect(release, isNot(contains('applicationIdSuffix')));
    final manifest = File('android/app/src/debug/AndroidManifest.xml').readAsStringSync();
    expect(manifest, contains('android:label="Lookly (debug)"'));
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      allOf(contains('android:label="Lookly"'), contains('android:allowBackup="false"')),
    );
  });

  test('plain http is allowed only in the debug build, and only to this machine', () {
    final main = File('android/app/src/main/res/xml/network_security_config.xml').readAsStringSync();
    expect(main, contains('<base-config cleartextTrafficPermitted="false">'));
    expect(main, isNot(contains('cleartextTrafficPermitted="true"')));
    expect(main, isNot(contains('src="user"')));
    final local = File('android/app/src/debug/res/xml/network_security_config.xml').readAsStringSync();
    final domains = RegExp(r'<domain [^>]*>([^<]+)</domain>').allMatches(local).map((m) => m[1]).toList();
    expect(domains, ['10.0.2.2', 'localhost', '127.0.0.1']);
  });

  test('Gradle itself is pinned by version and by sha256', () {
    final wrapper = File('android/gradle/wrapper/gradle-wrapper.properties').readAsStringSync();
    expect(
      wrapper,
      matches(RegExp(r'distributionUrl=https\\://services\.gradle\.org/distributions/gradle-[\d.]+-all\.zip')),
    );
    expect(wrapper, matches(RegExp(r'distributionSha256Sum=[0-9a-f]{64}\n')));
  });

  test('signing files are ignored by git', () {
    final ignored = File('android/.gitignore').readAsLinesSync();
    expect(ignored, containsAll(['key.properties', '**/*.keystore', '**/*.jks', '**/*.p12']));
  });
}
