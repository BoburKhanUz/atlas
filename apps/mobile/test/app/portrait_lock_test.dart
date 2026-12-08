import 'dart:io';

import 'package:atlas_mobile/app/portrait_lock.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// The app has no landscape layouts, so it is locked to portrait three ways:
// from Dart at start, and in the Android and iOS configuration that applies
// before Dart runs (the launch screen).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('lockPortrait asks the system for portrait up only', () async {
    final calls = <MethodCall>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(SystemChannels.platform, null));

    await lockPortrait();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'SystemChrome.setPreferredOrientations');
    expect(calls.single.arguments, ['DeviceOrientation.portraitUp']);
  });

  test('the Android activity is portrait only', () {
    final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    final activity = RegExp(r'<activity\b[^>]*android:name="\.MainActivity"[^>]*>').firstMatch(manifest);
    expect(activity, isNotNull);
    expect(activity![0], contains('android:screenOrientation="portrait"'));
  });

  test('on iPhone the only orientation is portrait', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    final iphone = RegExp(
      r'<key>UISupportedInterfaceOrientations</key>\s*<array>(.*?)</array>',
      dotAll: true,
    ).firstMatch(plist);
    expect(iphone, isNotNull);
    final values = RegExp(r'<string>(.*?)</string>').allMatches(iphone![1]!).map((m) => m[1]).toList();
    expect(values, ['UIInterfaceOrientationPortrait']);
  });
}
