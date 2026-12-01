import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the app's font (Manrope, from `assets/fonts`) into the test
/// engine, for tests that measure text. Other tests keep the test font.
Future<void> loadAppFonts() async {
  final manrope = FontLoader('Manrope');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold', 'ExtraBold']) {
    manrope.addFont(Future.value(ByteData.sublistView(File('assets/fonts/Manrope-$weight.ttf').readAsBytesSync())));
  }
  await manrope.load();
}
