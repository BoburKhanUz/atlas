import 'package:atlas_mobile/core/design/page_transitions.dart';
import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/lookly_confirm_dialog.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_row.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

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
    theme: AtlasTheme.light(),
    home: Scaffold(body: Center(child: child)),
  );

  testWidgets('a choice pill ticks when chosen', (tester) async {
    var taps = 0;
    await tester.pumpWidget(app(LooklyChoicePill(label: 'Kundalik', selected: false, onTap: () => taps++)));
    await tester.tap(find.text('Kundalik'));
    expect(taps, 1);
    expect(haptics, ['HapticFeedbackType.selectionClick']);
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

    testWidgets('iPhone: its own transition (the edge swipe back lives in it) either way', (tester) async {
      final builder = atlasPageTransitions.builders[TargetPlatform.iOS];
      expect(builder, same(const PageTransitionsTheme().builders[TargetPlatform.iOS]));
      expect(atlasPageTransitions.builders[TargetPlatform.android], isA<ReducedMotionPageTransitionsBuilder>());
    });
  });
}
