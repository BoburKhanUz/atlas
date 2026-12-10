import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Both phones answer the channel the Dart side calls
/// (lib/features/wardrobe/data/background_remover.dart): a rename on one side
/// only would silently give every user of that platform the original photo.
/// The native code itself runs only on a phone (Android) or in the macOS CI
/// job (iOS); this keeps the names in step.
void main() {
  final dart = File('lib/features/wardrobe/data/background_remover.dart').readAsStringSync();
  final sides = {
    'Android': File('android/app/src/main/kotlin/uz/lookly/app/SubjectCutout.kt').readAsStringSync(),
    'iOS': File('ios/Runner/SubjectCutout.swift').readAsStringSync(),
  };

  test("the Dart side calls 'foreground' on uz.lookly.app/subject_cutout", () {
    expect(dart, contains("MethodChannel('uz.lookly.app/subject_cutout')"));
    expect(dart, contains("invokeMethod<Uint8List>('foreground'"));
  });

  for (final MapEntry(key: platform, value: source) in sides.entries) {
    test('$platform answers the same channel and method', () {
      expect(source, contains('"uz.lookly.app/subject_cutout"'));
      expect(source, contains('"foreground"'));
    });
  }

  test('iOS registers the channel when the engine starts', () {
    final delegate = File('ios/Runner/AppDelegate.swift').readAsStringSync();
    expect(delegate, contains('SubjectCutout.attach('));
    final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();
    expect(project, contains('SubjectCutout.swift in Sources'), reason: 'compiled into the app');
  });

  test('Android registers the channel when the engine starts', () {
    final activity = File('android/app/src/main/kotlin/uz/lookly/app/MainActivity.kt').readAsStringSync();
    expect(activity, contains('SubjectCutout.attach('));
  });
}
