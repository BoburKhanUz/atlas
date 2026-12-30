import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/network/connectivity.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/network_banner.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:flutter/rendering.dart' show RenderParagraph, SemanticsNode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/l10n.dart';

/// The states in the approved screens' style (M5.19): a Lucide icon on a soft
/// circle, the title in bold ink, the line under it in grey, the violet pill.

void _phone(WidgetTester tester, {Size size = const Size(390, 844), double text = 1}) {
  tester.view.physicalSize = size * 3;
  tester.view.devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = text;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

Future<void> _host(WidgetTester tester, Widget child) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: testLocale,
      localizationsDelegates: testLocalizationsDelegates,
      supportedLocales: testSupportedLocales,
      theme: AtlasTheme.light(),
      home: Scaffold(body: child),
    ),
  );
  await tester.pump();
}

Finder _glyph(LucideGlyph g) => find.byWidgetPredicate((w) => w is LucideIcon && w.glyph == g);

/// The soft circle around the state's icon.
BoxDecoration _circle(WidgetTester tester, LucideGlyph g) {
  final box = tester.widget<DecoratedBox>(find.ancestor(of: _glyph(g), matching: find.byKey(const Key('state.icon'))));
  return box.decoration as BoxDecoration;
}

/// No text is split inside a word or cut by a line limit, and every text
/// sits inside the screen.
void _expectWhole(WidgetTester tester, String where) {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  for (final e in find.byType(RichText).evaluate()) {
    final p = e.renderObject! as RenderParagraph;
    final label = p.text.toPlainText();
    if (label.trim().isEmpty) continue;
    expect(p.didExceedMaxLines, isFalse, reason: '$where: "$label" cut');
    expect(
      p.size.width,
      greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
      reason: '$where: "$label" split',
    );
    final r = p.localToGlobal(Offset.zero) & p.size;
    expect(r.left, greaterThanOrEqualTo(-0.5), reason: '$where: "$label" off the left');
    expect(r.right, lessThanOrEqualTo(width + 0.5), reason: '$where: "$label" off the right');
  }
}

void main() {
  setUpAll(loadAppFonts);

  group('the error view', () {
    testWidgets('a red alert on a soft red circle, bold title, grey line, the violet "Qayta urinish" pill', (
      tester,
    ) async {
      _phone(tester);
      var retries = 0;
      await _host(tester, ErrorStateView(message: 'Serverda xatolik yuz berdi.', onRetry: () => retries++));
      final circle = _circle(tester, LucideGlyph.circleAlert);
      expect((circle.color, circle.shape), (AtlasColors.errorSoft, BoxShape.circle));
      expect(tester.widget<LucideIcon>(_glyph(LucideGlyph.circleAlert)).color, AtlasColors.error);
      final title = tester.widget<Text>(find.text('Nimadir xato ketdi'));
      expect((title.style?.fontWeight, title.style?.color), (FontWeight.w800, AtlasColors.textPrimary));
      expect(tester.widget<Text>(find.text('Serverda xatolik yuz berdi.')).style?.color, AtlasColors.textSecondary);
      final pill = tester.widget<LooklyPillButton>(find.byType(LooklyPillButton));
      expect((pill.label, pill.glyph, pill.filled, pill.loading), ('Qayta urinish', LucideGlyph.refresh, true, false));
      await tester.tap(find.byType(LooklyPillButton));
      expect(retries, 1);
    });

    testWidgets('while it retries the pill spins; without a retry there is no pill', (tester) async {
      _phone(tester);
      await _host(tester, ErrorStateView(onRetry: () {}, retrying: true));
      expect(tester.widget<LooklyPillButton>(find.byType(LooklyPillButton)).loading, isTrue);
      await _host(tester, const ErrorStateView());
      expect(find.byType(LooklyPillButton), findsNothing);
      expect(find.text('Nimadir xato ketdi'), findsOneWidget);
    });
  });

  testWidgets('the offline view: a wifi-off icon on amber, its title and line, the pill', (tester) async {
    _phone(tester);
    var retries = 0;
    await _host(tester, OfflineStateView(onRetry: () => retries++));
    final circle = _circle(tester, LucideGlyph.wifiOff);
    expect(circle.color, AtlasColors.warningSoft);
    expect(tester.widget<LucideIcon>(_glyph(LucideGlyph.wifiOff)).color, AtlasColors.warning);
    expect(find.text('Internet aloqasi yo‘q'), findsOneWidget);
    expect(find.text('Ulanish tiklanganda ma’lumotlar yangilanadi.'), findsOneWidget);
    final pill = tester.widget<LooklyPillButton>(find.byType(LooklyPillButton));
    expect((pill.label, pill.glyph, pill.filled), ('Qayta urinish', LucideGlyph.refresh, true));
    await tester.tap(find.byType(LooklyPillButton));
    expect(retries, 1);
  });

  group('the empty view', () {
    testWidgets('its own icon in violet on lavender; the action is a violet pill with its icon', (tester) async {
      _phone(tester);
      var taps = 0;
      await _host(
        tester,
        EmptyStateView(
          glyph: LucideGlyph.searchX,
          title: 'Sahifa topilmadi',
          message: 'Havola eskirgan yoki noto‘g‘ri bo‘lishi mumkin.',
          actionLabel: 'Bosh sahifaga',
          actionGlyph: LucideGlyph.house,
          onAction: () => taps++,
        ),
      );
      final circle = _circle(tester, LucideGlyph.searchX);
      expect(circle.color, AtlasColors.accentSoft);
      expect(tester.widget<LucideIcon>(_glyph(LucideGlyph.searchX)).color, AtlasColors.accentBright);
      final pill = tester.widget<LooklyPillButton>(find.byType(LooklyPillButton));
      expect((pill.label, pill.glyph, pill.filled), ('Bosh sahifaga', LucideGlyph.house, true));
      await tester.tap(find.byType(LooklyPillButton));
      expect(taps, 1);
    });

    testWidgets('without an action there is no pill', (tester) async {
      _phone(tester);
      await _host(tester, const EmptyStateView(glyph: LucideGlyph.searchX, title: 'Kiyim topilmadi'));
      expect(find.text('Kiyim topilmadi'), findsOneWidget);
      expect(find.byType(LooklyPillButton), findsNothing);
    });
  });

  testWidgets('screen readers: the title is a header, the icon is not read', (tester) async {
    _phone(tester);
    final semantics = tester.ensureSemantics();
    await _host(tester, ErrorStateView(onRetry: () {}));
    expect(tester.getSemantics(find.text('Nimadir xato ketdi')), isSemantics(isHeader: true));
    // Read: the title, the line and the pill; nothing for the icon.
    final labels = <String>[];
    void walk(SemanticsNode node) {
      if (node.label.isNotEmpty) labels.add(node.label);
      node.visitChildren((child) {
        walk(child);
        return true;
      });
    }

    walk(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
    expect(labels, [
      'Nimadir xato ketdi',
      'Qayta urinib ko‘ring. Muammo takrorlansa, birozdan so‘ng yana kiring.',
      'Qayta urinish',
    ]);
    expect(
      tester.getSemantics(find.byType(LooklyPillButton)),
      isSemantics(label: 'Qayta urinish', isButton: true, hasEnabledState: true, isEnabled: true),
    );
    semantics.dispose();
  });

  for (final (size, text) in [(const Size(390, 844), 1.0), (const Size(320, 568), 1.6)]) {
    testWidgets('${size.width.toInt()}×${size.height.toInt()} at text $text: every state whole, the pill 48 pt', (
      tester,
    ) async {
      _phone(tester, size: size, text: text);
      final views = <String, Widget>{
        'error': ErrorStateView(
          message: 'Qayta urinib ko‘ring. Muammo takrorlansa, birozdan so‘ng yana kiring.',
          onRetry: () {},
        ),
        'offline': OfflineStateView(onRetry: () {}),
        'empty': EmptyStateView(
          glyph: LucideGlyph.searchX,
          title: 'Sahifa topilmadi',
          message: 'Havola eskirgan yoki noto‘g‘ri bo‘lishi mumkin.',
          actionLabel: 'Bosh sahifaga',
          actionGlyph: LucideGlyph.house,
          onAction: () {},
        ),
      };
      for (final MapEntry(key: name, value: view) in views.entries) {
        await _host(tester, view);
        expect(tester.takeException(), isNull, reason: name);
        // The view scrolls on a short phone: walk it to the end.
        final scroll = find.byType(Scrollable).first;
        for (var i = 0; i < 6; i++) {
          _expectWhole(tester, name);
          await tester.drag(scroll, const Offset(0, -200));
          await tester.pump();
        }
        final pill = tester.getRect(find.byType(LooklyPillButton));
        expect(pill.height, greaterThanOrEqualTo(48), reason: name);
        expect(pill.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: name);
        expect(pill.right, lessThanOrEqualTo(size.width - AtlasSpacing.screen + 0.5), reason: name);
      }
    });
  }

  group('inside a page that scrolls as a whole', () {
    testWidgets('no scroller of its own: it takes its own height, centred in the minimum given', (tester) async {
      _phone(tester);
      await _host(
        tester,
        ListView(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 420),
              child: ErrorStateView(message: 'Server javob bermadi.', onRetry: () {}),
            ),
            const SizedBox(key: Key('after'), height: 10),
          ],
        ),
      );
      expect(find.descendant(of: find.byType(ErrorStateView), matching: find.byType(Scrollable)), findsNothing);
      final view = tester.getRect(find.byType(ErrorStateView));
      expect(view.height, 420);
      expect(tester.getRect(find.byKey(const Key('after'))).top, view.bottom);
      // Centred: as much room above the icon as below the pill.
      final icon = tester.getRect(find.byKey(const Key('state.icon')));
      final pill = tester.getRect(find.byType(LooklyPillButton));
      expect(icon.top - view.top, moreOrLessEquals(view.bottom - pill.bottom, epsilon: 0.5));
    });

    testWidgets('taller than the minimum with large text on a small phone: it grows, nothing cut', (tester) async {
      _phone(tester, size: const Size(320, 568), text: 1.6);
      await _host(
        tester,
        ListView(
          children: [
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 200),
              child: ErrorStateView(message: 'Server javob bermadi.', onRetry: () {}),
            ),
          ],
        ),
      );
      final view = tester.getRect(find.byType(ErrorStateView));
      expect(view.height, greaterThan(200));
      expect(tester.getRect(find.byType(LooklyPillButton)).bottom, lessThanOrEqualTo(view.bottom - AtlasSpacing.xl));
      expect(tester.takeException(), isNull);
      _expectWhole(tester, '320/1.6 in a list');
    });
  });

  group('the refresh-failed banner', () {
    testWidgets('a red alert, the reason, a white "Qayta urinish" pill that retries; announced', (tester) async {
      _phone(tester);
      final semantics = tester.ensureSemantics();
      var retries = 0;
      await _host(
        tester,
        ListView(
          children: [RefreshFailedBanner(message: 'Internet aloqasi yo‘q.', onRetry: () => retries++)],
        ),
      );
      expect(tester.widget<LucideIcon>(_glyph(LucideGlyph.circleAlert)).color, AtlasColors.error);
      expect(find.text('Yangilab bo‘lmadi. Internet aloqasi yo‘q.'), findsOneWidget);
      final pill = tester.widget<LooklyPillButton>(find.byKey(const Key('refreshFailed.retry')));
      expect((pill.label, pill.glyph, pill.filled), ('Qayta urinish', LucideGlyph.refresh, false));
      expect(tester.getRect(find.byKey(const Key('refreshFailed.retry'))).height, greaterThanOrEqualTo(48));
      expect(tester.getSemantics(find.byKey(const Key('refreshFailed'))), isSemantics(isLiveRegion: true));
      await tester.tap(find.byKey(const Key('refreshFailed.retry')));
      expect(retries, 1);
      semantics.dispose();
    });

    testWidgets('320×568 at text 1.6: whole, the pill inside the banner', (tester) async {
      _phone(tester, size: const Size(320, 568), text: 1.6);
      await _host(
        tester,
        Padding(
          padding: const EdgeInsets.all(AtlasSpacing.screen),
          child: ListView(
            children: [RefreshFailedBanner(message: 'Serverga ulanib bo‘lmayapti.', onRetry: () {})],
          ),
        ),
      );
      expect(tester.takeException(), isNull);
      _expectWhole(tester, 'banner');
      final banner = tester.getRect(find.byKey(const Key('refreshFailed')));
      final pill = tester.getRect(find.byKey(const Key('refreshFailed.retry')));
      expect(pill.right, lessThanOrEqualTo(banner.right + 0.5));
      expect(pill.bottom, lessThanOrEqualTo(banner.bottom + 0.5));
    });
  });

  group('the network banner', () {
    Future<void> pumpBanner(WidgetTester tester, NetworkStatus status) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [networkStatusProvider.overrideWith((ref) => Stream.value(status))],
          child: MaterialApp(
            locale: testLocale,
            localizationsDelegates: testLocalizationsDelegates,
            supportedLocales: testSupportedLocales,
            theme: AtlasTheme.light(),
            home: const Scaffold(bottomNavigationBar: NetworkBanner()),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    for (final (status, glyph, label) in [
      (NetworkStatus.noNetwork, LucideGlyph.wifiOff, 'Internet aloqasi yo‘q'),
      (NetworkStatus.apiUnreachable, LucideGlyph.cloudOff, 'Serverga ulanib bo‘lmayapti'),
    ]) {
      testWidgets('${status.name}: a floating amber pill inside the margins with ${glyph.name} and "$label"', (
        tester,
      ) async {
        _phone(tester);
        final semantics = tester.ensureSemantics();
        await pumpBanner(tester, status);
        expect(find.text(label), findsOneWidget);
        // Announced when it appears.
        expect(tester.getSemantics(find.text(label)), isSemantics(label: label, isLiveRegion: true));
        semantics.dispose();
        expect(tester.widget<LucideIcon>(_glyph(glyph)).color, AtlasColors.warning);
        final pill = find.byKey(const Key('networkBanner'));
        final box = tester.widget<DecoratedBox>(pill).decoration as BoxDecoration;
        expect(box.color, AtlasColors.warningSoft);
        expect(box.borderRadius, BorderRadius.circular(AtlasRadii.pill));
        final r = tester.getRect(pill);
        expect(r.left, moreOrLessEquals(AtlasSpacing.screen));
        expect(r.right, moreOrLessEquals(390 - AtlasSpacing.screen));
      });
    }

    testWidgets('online: nothing', (tester) async {
      _phone(tester);
      await pumpBanner(tester, NetworkStatus.online);
      expect(find.byKey(const Key('networkBanner')), findsNothing);
    });

    testWidgets('320×568 at text 1.6: the message stays whole', (tester) async {
      _phone(tester, size: const Size(320, 568), text: 1.6);
      await pumpBanner(tester, NetworkStatus.apiUnreachable);
      expect(tester.takeException(), isNull);
      _expectWhole(tester, 'network banner');
    });
  });
}
