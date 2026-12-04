import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Every line icon in the app is a Lucide icon (M5: the approved screens'
/// icons; M5.20 replaced the last Material ones). Our code never names a
/// Material or Cupertino icon, nor uses a framework widget that draws one
/// itself (a back or close button, a dropdown's arrow, an expansion tile's
/// chevron, a menu's dots, the date and time pickers' arrows).
void main() {
  test('no Material or Cupertino icon in lib/', () {
    final rule = RegExp(
      r'\b(Icons|CupertinoIcons)\.|\bIconData\b|\bIcon\(|\bAnimatedIcon\b'
      r'|\b(BackButton|BackButtonIcon|CloseButton|DrawerButton|EndDrawerButton)\b'
      r'|\b(DropdownButton|DropdownButtonFormField|DropdownMenu|ExpansionTile|ExpandIcon|PopupMenuButton)\b'
      r'|\b(showDatePicker|showDateRangePicker|showTimePicker|CalendarDatePicker)\b',
    );
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      final lines = f.readAsLinesSync();
      for (final (i, line) in lines.indexed) {
        if (rule.hasMatch(line)) offenders.add('${f.path}:${i + 1}: ${line.trim()}');
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}
