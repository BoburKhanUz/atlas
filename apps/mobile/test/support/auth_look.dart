import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/widgets/fitted_title.dart';
import 'package:atlas_mobile/core/widgets/form_scaffold.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A 390×844 phone at text 1.0: room enough for the auth screens' full look.
void useRoomyPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Every auth screen in the e-mail sign-in's look (`design/m5-sign-in.png`,
/// owner 2026-12-21): a 40 pt title, and its main pill 56 pt tall on the
/// bright-to-deep violet gradient.
void expectAuthLook(WidgetTester tester, {required String pillKey}) {
  final title = find.descendant(
    of: find.descendant(of: find.byType(AuthFormScaffold), matching: find.byType(FittedTitle)),
    matching: find.byType(Text),
  );
  expect(tester.widget<Text>(title).style?.fontSize, 40, reason: 'the 40 pt title');
  final pill = find.byKey(Key(pillKey));
  expect(tester.getSize(pill).height, greaterThanOrEqualTo(56), reason: '$pillKey: the 56 pt pill');
  final look =
      tester.widget<DecoratedBox>(find.descendant(of: pill, matching: find.byType(DecoratedBox)).first).decoration
          as BoxDecoration;
  expect(look.gradient, AtlasColors.violetPill, reason: pillKey);
}
