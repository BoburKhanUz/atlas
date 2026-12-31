import 'package:atlas_mobile/core/widgets/fitted_title.dart';
import 'package:atlas_mobile/core/widgets/form_scaffold.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 390×844 phone at text 1.0: room enough for the auth screens' full look.
void useRoomyPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// The auth screens' one look (owner's canvas, 2026-12-30): the page's
/// title and, unless [pillKey] is null, its main button: solid violet,
/// 52 pt tall.
void expectAuthLook(WidgetTester tester, {required String? pillKey, double title = 23}) {
  final words = find.descendant(
    of: find.descendant(of: find.byType(AuthFormScaffold), matching: find.byType(FittedTitle)),
    matching: find.byType(Text),
  );
  expect(tester.widget<Text>(words).style?.fontSize, title, reason: 'the title');
  if (pillKey == null) return;
  final pill = find.byKey(Key(pillKey));
  expect(tester.getSize(pill).height, greaterThanOrEqualTo(52), reason: '$pillKey: 52 pt');
  final button = tester.widget<LooklyPillButton>(pill);
  expect((button.filled, button.expand), (true, true), reason: '$pillKey: the main button');
}
