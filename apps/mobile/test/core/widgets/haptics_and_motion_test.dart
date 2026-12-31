import 'dart:async';

import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lookly_confirm_dialog.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_row.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/l10n.dart';

/// Haptics on selection and on confirmed actions, not on every tap
/// (`references/ui-checklist.md`, M4), and no moving page transitions under
/// reduced motion.
void main() {
  late List<String> haptics;

  setUp(() {
    haptics = [];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call.arguments as String);
        return null;
      },
    );
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );

  Widget app(Widget child) => MaterialApp(
    locale: testLocale,
    localizationsDelegates: testLocalizationsDelegates,
    supportedLocales: testSupportedLocales,
    theme: AtlasTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );

  // Two pills in one row, chosen as the caller decides ([single]: one at a
  // time, tapping the chosen one again keeps it; else each toggles).
  Widget pills({required bool single}) {
    final chosen = <String>{};
    return StatefulBuilder(
      builder: (context, setState) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final o in ['Kundalik', 'Rasmiy'])
            LooklyChoicePill(
              label: o,
              selected: chosen.contains(o),
              onTap: () => setState(() {
                if (single) {
                  chosen
                    ..clear()
                    ..add(o);
                } else if (!chosen.remove(o)) {
                  chosen.add(o);
                }
              }),
            ),
        ],
      ),
    );
  }

  testWidgets('a single-choice pill ticks when it is chosen, not when the chosen one is tapped again', (tester) async {
    await tester.pumpWidget(app(pills(single: true)));
    await tester.tap(find.text('Kundalik'));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.selectionClick']);
    await tester.tap(find.text('Kundalik'));
    await tester.pump();
    expect(haptics, hasLength(1), reason: 'nothing changed');
    await tester.tap(find.text('Rasmiy'));
    await tester.pump();
    expect(haptics, hasLength(2), reason: 'one tick for the new choice, none for the one let go');
  });

  testWidgets('a multiple-choice pill ticks when chosen and when unchosen', (tester) async {
    await tester.pumpWidget(app(pills(single: false)));
    await tester.tap(find.text('Kundalik'));
    await tester.pump();
    await tester.tap(find.text('Kundalik'));
    await tester.pump();
    expect(haptics, ['HapticFeedbackType.selectionClick', 'HapticFeedbackType.selectionClick']);
  });

  testWidgets('a pill row ticks on another choice, not on the one already chosen', (tester) async {
    final chosen = <int>[];
    await tester.pumpWidget(
      app(
        LooklyPillRow(
          pills: const [
            LooklyPill(key: Key('a'), label: 'Ish', selected: true),
            LooklyPill(key: Key('b'), label: 'To‘y', selected: false),
          ],
          onSelected: chosen.add,
        ),
      ),
    );
    await tester.tap(find.byKey(const Key('a')));
    expect(haptics, isEmpty);
    await tester.tap(find.byKey(const Key('b')));
    expect(chosen, [0, 1]);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  testWidgets('the tab bar ticks on another tab, not on the open one', (tester) async {
    final chosen = <int>[];
    await tester.pumpWidget(
      app(
        LooklyTabBar(
          addLabel: 'Kiyim qo‘shish',
          onAdd: () {},
          items: const [
            LooklyTab(label: 'Bosh sahifa', icon: LucideGlyph.house),
            LooklyTab(label: 'Profil', icon: LucideGlyph.userRound),
          ],
          selectedIndex: 0,
          onSelected: chosen.add,
        ),
      ),
    );
    await tester.tap(find.text('Bosh sahifa'));
    expect(haptics, isEmpty);
    await tester.tap(find.text('Profil'));
    expect(chosen, [0, 1]);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
  });

  for (final (destructive, expected) in [
    (false, 'HapticFeedbackType.lightImpact'),
    (true, 'HapticFeedbackType.mediumImpact'),
  ]) {
    testWidgets('a confirmed ${destructive ? 'destructive ' : ''}action gives $expected; cancelling none', (
      tester,
    ) async {
      Future<bool?> ask(BuildContext context) => showDialog<bool>(
        context: context,
        builder: (_) => LooklyConfirmDialog(
          title: 'O‘chirilsinmi?',
          message: 'Qaytarib bo‘lmaydi.',
          confirmLabel: 'O‘chirish',
          confirmKey: const Key('confirm'),
          destructive: destructive,
        ),
      );
      final answers = <bool?>[];
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) =>
                TextButton(onPressed: () async => answers.add(await ask(context)), child: const Text('Ask')),
          ),
        ),
      );
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bekor qilish'));
      await tester.pumpAndSettle();
      expect(haptics, isEmpty);
      await tester.tap(find.text('Ask'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm')));
      await tester.pumpAndSettle();
      expect(answers, [false, true]);
      expect(haptics, [expected]);
    });
  }

  group('page transitions', () {
    Future<Widget> transitionOf(WidgetTester tester, TargetPlatform platform, {required bool reduced}) async {
      late Widget built;
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: reduced),
          child: MaterialApp(
            locale: testLocale,
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: testSupportedLocales,
            theme: AtlasTheme.light().copyWith(platform: platform),
            home: Builder(
              builder: (context) {
                final route = MaterialPageRoute<void>(builder: (_) => const SizedBox());
                built = Theme.of(context).pageTransitionsTheme.builders[platform]!.buildTransitions(
                  route,
                  context,
                  const AlwaysStoppedAnimation(0.5),
                  const AlwaysStoppedAnimation(0),
                  const SizedBox(),
                );
                return const SizedBox();
              },
            ),
          ),
        ),
      );
      return built;
    }

    testWidgets('Android: the platform transition, or only a fade under reduced motion', (tester) async {
      final moving = await transitionOf(tester, TargetPlatform.android, reduced: false);
      expect(moving, isNot(isA<FadeTransition>()));
      final reduced = await transitionOf(tester, TargetPlatform.android, reduced: true);
      expect(reduced, isA<FadeTransition>());
    });

    // A real push on the iPhone: where the new page is midway, and whether
    // the edge swipe still takes it back.
    Future<void> pushOnIPhone(WidgetTester tester, {required bool reduced}) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(size: const Size(390, 844), disableAnimations: reduced),
          child: MaterialApp(
            locale: testLocale,
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: testSupportedLocales,
            navigatorKey: nav,
            theme: AtlasTheme.light().copyWith(platform: TargetPlatform.iOS),
            home: const Scaffold(body: Center(child: Text('first'))),
          ),
        ),
      );
      unawaited(
        nav.currentState!.push(
          MaterialPageRoute<void>(
            builder: (_) => const Scaffold(body: Center(child: Text('second'))),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
    }

    double opacityOf(WidgetTester tester, Finder f) {
      var opacity = 1.0;
      for (final o in tester.widgetList<FadeTransition>(find.ancestor(of: f, matching: find.byType(FadeTransition)))) {
        opacity *= o.opacity.value;
      }
      return opacity;
    }

    testWidgets('iPhone: the page slides in from the right', (tester) async {
      await pushOnIPhone(tester, reduced: false);
      final second = find.byType(Scaffold).last;
      expect(tester.getTopLeft(second).dx, greaterThan(20), reason: 'midway through the slide');
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(second).dx, 0);
    });

    testWidgets('iPhone, reduced motion: no slide, a fade; the edge swipe still goes back', (tester) async {
      await pushOnIPhone(tester, reduced: true);
      final second = find.byType(Scaffold).last;
      expect(tester.getTopLeft(second).dx, 0, reason: 'in place at once');
      expect(tester.getTopLeft(find.byType(Scaffold).first).dx, 0, reason: 'the page below is not pushed aside');
      final midway = opacityOf(tester, find.text('second'));
      expect(midway, inExclusiveRange(0, 1), reason: 'fading in');
      await tester.pumpAndSettle();
      expect(opacityOf(tester, find.text('second')), 1);

      await tester.dragFrom(const Offset(5, 400), const Offset(300, 0));
      await tester.pumpAndSettle();
      expect(find.text('second'), findsNothing, reason: 'the back swipe popped the page');
      expect(find.text('first'), findsOneWidget);
    });
  });
}
