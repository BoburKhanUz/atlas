import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

// The iOS project is phone only, and it carries the privacy manifest Apple
// requires (docs/release/mobile-release-readiness.md). iOS builds run on a
// Mac; these tests keep the project files right from a Linux session.
void main() {
  final project = File('ios/Runner.xcodeproj/project.pbxproj').readAsStringSync();

  test('the app is built for iPhone only', () {
    final families = RegExp(r'TARGETED_DEVICE_FAMILY = ([^;]+);').allMatches(project).map((m) => m[1]).toList();
    expect(families, hasLength(3)); // Debug, Release, Profile
    expect(families, everyElement('1'));
  });

  test('Info.plist declares no iPad orientations', () {
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('~ipad')));
  });

  test('Info.plist has no App Transport Security exception', () {
    // Release builds talk to the server over HTTPS only. Local development
    // needs no exception either: iOS allows local addresses by default, and
    // Dart's own sockets do not go through App Transport Security.
    final plist = File('ios/Runner/Info.plist').readAsStringSync();
    expect(plist, isNot(contains('NSAppTransportSecurity')));
    expect(plist, isNot(contains('NSAllowsLocalNetworking')));
    expect(plist, isNot(contains('NSAllowsArbitraryLoads')));
  });

  group('privacy manifest', () {
    final manifest = File('ios/Runner/PrivacyInfo.xcprivacy');

    test('is bundled with the app', () {
      expect(manifest.existsSync(), isTrue);
      final ref = RegExp(r'(\w{24}) /\* PrivacyInfo\.xcprivacy \*/ = \{isa = PBXFileReference;').firstMatch(project);
      expect(ref, isNotNull, reason: 'file reference');
      final build = RegExp(
        r'(\w{24}) /\* PrivacyInfo\.xcprivacy in Resources \*/ = \{isa = PBXBuildFile; fileRef = ' + ref![1]! + r' ',
      ).firstMatch(project);
      expect(build, isNotNull, reason: 'build file');
      // The Runner target's Resources phase (the tests target has its own).
      final resources = RegExp(
        r'97C146EC1CF9000F007C117D /\* Resources \*/ = \{\s*isa = PBXResourcesBuildPhase;.*?files = \((.*?)\);',
        dotAll: true,
      ).firstMatch(project);
      expect(resources![1], contains('${build![1]} /* PrivacyInfo.xcprivacy in Resources */'));
      final group = RegExp(
        r'97C146F01CF9000F007C117D /\* Runner \*/ = \{.*?children = \((.*?)\);',
        dotAll: true,
      ).firstMatch(project);
      expect(group![1], contains('${ref[1]} /* PrivacyInfo.xcprivacy */'));
    });

    test('says the app does not track and names the data it collects', () {
      final text = manifest.readAsStringSync();
      expect(text, contains('<key>NSPrivacyTracking</key>\n\t<false/>'));
      expect(text, contains('<key>NSPrivacyTrackingDomains</key>\n\t<array/>'));
      expect(text, contains('<key>NSPrivacyAccessedAPITypes</key>\n\t<array/>'));
      final types = RegExp(r'<string>(NSPrivacyCollectedDataType(?!Purpose)\w+)</string>')
          .allMatches(text)
          .map((m) => m[1])
          .toSet();
      expect(types, {
        'NSPrivacyCollectedDataTypeName',
        'NSPrivacyCollectedDataTypeEmailAddress',
        'NSPrivacyCollectedDataTypePhoneNumber',
        'NSPrivacyCollectedDataTypeUserID',
        'NSPrivacyCollectedDataTypePhotosorVideos',
        'NSPrivacyCollectedDataTypeOtherUserContent',
        'NSPrivacyCollectedDataTypeCoarseLocation',
        'NSPrivacyCollectedDataTypeCrashData',
        'NSPrivacyCollectedDataTypeOtherDataTypes',
      });
      expect(text, isNot(contains('<key>NSPrivacyCollectedDataTypeTracking</key>\n\t\t\t<true/>')));
    });
  });
}
