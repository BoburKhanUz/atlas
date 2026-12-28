import 'package:flutter/gestures.dart' show kTouchSlop;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Turns a wheel of the birth date sheet (`birthDate.day`, `.month`,
/// `.year`) by [rows] (up: later values) and lets go without a fling, as a
/// finger that stops before lifting.
Future<void> turn(WidgetTester tester, String wheel, int rows) async {
  final f = find.byKey(Key('birthDate.$wheel'));
  final extent = tester.widget<ListWheelScrollView>(f).itemExtent;
  final g = await tester.startGesture(tester.getCenter(f));
  // The first kTouchSlop of a drag only decides that it is a drag.
  final dir = rows.sign.toDouble();
  await g.moveBy(Offset(0, -dir * (kTouchSlop + 1)));
  await tester.pump(const Duration(milliseconds: 16));
  const steps = 20;
  for (var i = 0; i < steps; i++) {
    await g.moveBy(Offset(0, -extent * rows / steps));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pump(const Duration(milliseconds: 300));
  await g.up();
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 30));
  }
}

/// Picks 15 March 1998 in the open birth date sheet: from the wheels'
/// starting place, 1 January twenty years before 2026.
Future<void> turnTo15March1998(WidgetTester tester) async {
  await turn(tester, 'year', -8);
  await turn(tester, 'month', 2);
  await turn(tester, 'day', 14);
}
