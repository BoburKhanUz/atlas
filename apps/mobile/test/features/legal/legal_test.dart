import 'dart:async';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/session/session_tokens.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/legal/presentation/legal_document_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

/// The real app on a fake backend, signed out unless [stored] is given.
class LegalApp {
  LegalApp(this.tester, {SessionTokens? stored}) : h = SessionHarness(stored: stored);
  final WidgetTester tester;
  final SessionHarness h;
  late final ProviderContainer container;
  GoRouter get router => container.read(routerProvider);
  String get location => router.routerDelegate.currentConfiguration.uri.toString();

  Future<void> start(String at) async {
    container = ProviderContainer(overrides: appOverrides(h));
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
    router.go(at);
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  /// Scrolls the screen's list until [f] is built, then taps it.
  Future<void> reveal(Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);
    await tap(f);
  }
}

void main() {
  group('legal documents screen', () {
    testWidgets('signed out: opens directly; a failed load offers a retry', (tester) async {
      final app = LegalApp(tester);
      app.h.backend.script(P.legal, [
        JsonReply(500, errorBody('INTERNAL', error: 'Server xatosi')),
        JsonReply(200, legalJson(draft: false)),
      ]);
      await app.start(AtlasRoutes.terms);
      expect(app.location, AtlasRoutes.terms);
      expect(find.byType(ErrorStateView), findsOneWidget);

      await app.tap(find.text('Qayta urinish'));
      expect(find.text('Foydalanish shartlari: asosiy qoida'), findsOneWidget);
      expect(find.byKey(const Key('legal.draft')), findsNothing, reason: 'final texts carry no draft notice');
    });

    testWidgets('from the sign-in: a draft with its notice, date and list; back keeps what was typed', (tester) async {
      final app = LegalApp(tester);
      await app.start(AtlasRoutes.emailSignIn);
      await tester.enterText(find.byKey(const Key('email.address')), 'new@test.local');
      await tester.ensureVisible(find.byKey(const Key('email.legal')));
      await tester.pump();
      await tester.tapOnText(find.textRange.ofSubstring('Maxfiylik siyosati'));
      await app.settle();
      expect(find.byType(LegalDocumentScreen), findsOneWidget);
      expect(find.text('Maxfiylik siyosati: asosiy qoida'), findsOneWidget);
      expect(find.text('Maxfiylik siyosati matni.'), findsOneWidget);
      // A list item: the bullet is drawn separately, not part of the text.
      expect(find.text('Maxfiylik siyosati bandi'), findsOneWidget);
      expect(find.byKey(const Key('legal.draft')), findsOneWidget);
      expect(find.text('Kuchga kirish sanasi: 17.10.2026 · Versiya: 2026-10-17-draft'), findsOneWidget);

      await app.tap(find.byKey(const Key('legal.back')));
      await app.settle();
      expect(find.byType(LegalDocumentScreen), findsNothing);
      expect(app.location, AtlasRoutes.emailSignIn);
      expect(find.text('new@test.local'), findsOneWidget);
    });

    testWidgets('signed in: Profile links both documents', (tester) async {
      final app = LegalApp(tester, stored: livePair(1));
      await app.start(AtlasRoutes.profile);
      await app.reveal(find.byKey(const Key('profile.privacy')));
      expect(find.text('Maxfiylik siyosati: asosiy qoida'), findsOneWidget);
      await app.tap(find.byKey(const Key('legal.back')));
      await app.settle();
      await app.reveal(find.byKey(const Key('profile.terms')));
      expect(find.text('Foydalanish shartlari: asosiy qoida'), findsOneWidget);
    });
  });
}
