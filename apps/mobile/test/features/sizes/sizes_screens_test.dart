import 'dart:convert';

import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:atlas_mobile/features/sizes/presentation/size_form_screen.dart';
import 'package:atlas_mobile/features/sizes/presentation/sizes_screen.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../profile/profile_screens_test.dart' show ProfileApp;

const sizesPath = '/api/v1/sizes';

/// A passport as the server sends it: no measurement and no size unless
/// given.
Map<String, Object?> passportJson({
  String body = 'woman',
  Map<String, Object?> measures = const {},
  Map<String, Object?> sizes = const {},
}) => {
  'body': body,
  'heightCm': null,
  'chestCm': null,
  'waistCm': null,
  'hipsCm': null,
  'insideLegCm': null,
  'footCm': null,
  ...measures,
  'sizes': {'tops': null, 'bottoms': null, 'jeans': null, 'shoes': null, ...sizes},
};

/// A woman's passport as the server works the sizes out (docs/plan/BA1.md,
/// and the same values in apps/api's sizes integration test): chest 88 is
/// RU 44, S, EU 38; hips 95 are RU 44, within 1 cm of 46; waist 71 and
/// inside leg 81 are W28 L32; a 24.5 cm foot is EU 39, within 2 mm of 39.5.
Map<String, Object?> fullJson() => passportJson(
  measures: {'chestCm': 88, 'waistCm': 71, 'hipsCm': 95, 'insideLegCm': 81, 'footCm': 24.5},
  sizes: {
    'tops': {'letter': 'S', 'ru': 44, 'eu': 38, 'between': false},
    'bottoms': {'ru': 44, 'between': true},
    'jeans': {'w': 28, 'l': 32},
    'shoes': {'eu': 39, 'footCm': 24.5, 'between': true},
  },
);

/// The passport's server: GET answers [passport]; PUT and DELETE are
/// recorded and answered by the test's replies.
class SizesServer {
  SizesServer(this.app, this.passport);
  final ProfileApp app;
  Map<String, Object?>? passport;
  FakeReply? onPut;
  FakeReply? onDelete;
  final put = <Object?>[];
  var deletes = 0;

  void install() {
    app.h.backend.handlers[sizesPath] = (r) {
      switch (r.method) {
        case 'GET':
          return JsonReply(200, {'passport': passport});
        case 'DELETE':
          deletes++;
          return onDelete ?? JsonReply(200, {'ok': true});
        default:
          put.add(jsonDecode(r.bodyText));
          return onPut ?? JsonReply(500, errorBody('INTERNAL'));
      }
    };
  }

  int get reads => app.h.backend.to(sizesPath).where((r) => r.method == 'GET').length;
}

void main() {
  setUpAll(loadAppFonts);

  Finder key(String k) => find.byKey(Key(k));
  Finder textIn(String k, String text) => find.descendant(of: key(k), matching: find.text(text));

  Future<(ProfileApp, SizesServer)> open(
    WidgetTester tester,
    Map<String, Object?>? passport, {
    String at = AtlasRoutes.profileSizes,
  }) async {
    final app = ProfileApp(tester);
    final server = SizesServer(app, passport)..install();
    await app.start(at: at);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    return (app, server);
  }

  Future<void> type(ProfileApp app, String k, String text) async {
    await app.tester.ensureVisible(key(k));
    await app.tester.enterText(key(k), text);
    await app.settle();
  }

  testWidgets('Profile → O‘lcham pasporti opens the passport; back returns to the profile', (tester) async {
    final app = ProfileApp(tester);
    SizesServer(app, fullJson()).install();
    await app.start();
    expect(app.h.backend.calls(sizesPath), 0, reason: 'nothing is read before the page opens');
    await app.reveal(key('profile.sizes'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(find.text('O‘lcham pasporti'), findsOneWidget);
    await app.tap(key('sizes.back'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ProfileScreen), findsOneWidget);
  });

  testWidgets('the card: the size system, each size, "between two" and the note that shops differ', (tester) async {
    await open(tester, fullJson());
    expect(textIn('sizes.card', 'Mening o‘lchamlarim'), findsOneWidget);
    expect(textIn('sizes.card', 'Ayol'), findsOneWidget);
    for (final (label, value) in [
      ('Ust kiyim, ko‘ylak', 'S · RU 44 · EU 38'),
      ('Shim, yubka', 'RU 44'),
      ('Jinsi', 'W28 L32'),
      ('Oyoq kiyim', 'EU 39 · 24,5 sm'),
    ]) {
      expect(textIn('sizes.card', label), findsOneWidget);
      expect(textIn('sizes.card', value), findsOneWidget);
    }
    expect(textIn('sizes.card', 'Ikki o‘lcham orasida — kattarog‘ini oling'), findsNWidgets(2));
    expect(key('sizes.missing'), findsNothing);
    expect(key('sizes.edit'), findsOneWidget);
    expect(
      textIn('sizes.note', 'Brendga qarab bir o‘lcham farq qilishi mumkin — do‘kon jadvali bilan solishtiring.'),
      findsOneWidget,
    );
  });

  testWidgets('a passport without measurements: no sizes, what to measure, no copy button', (tester) async {
    await open(tester, passportJson(body: 'man', measures: {'heightCm': 180}));
    expect(textIn('sizes.card', 'Erkak'), findsOneWidget);
    expect(
      tester.widget<Text>(key('sizes.missing')).data,
      'O‘lchamlarni kiriting: ko‘krak aylanasi, bel aylanasi, oyoq ichki uzunligi, oyoq kafti uzunligi.',
    );
    expect(key('sizes.copy'), findsNothing);
  });

  testWidgets('"Nusxalash" puts the sizes on the clipboard as text', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final (app, _) = await open(tester, fullJson());
    await app.tap(key('sizes.copy'));
    expect(copied, startsWith('Mening o‘lchamlarim (ayol)\nO‘lchamlar: ko‘krak aylanasi 88 sm'));
    expect(copied, endsWith('Oyoq kiyim: EU 39 · 24,5 sm (Ikki o‘lcham orasida — kattarog‘ini oling)'));
    expect(find.text('O‘lchamlar nusxalandi'), findsOneWidget);
  });

  testWidgets('empty: "O‘lchamlarni kiritish" opens the form; saving sends one PUT and shows the sizes', (
    tester,
  ) async {
    final (app, server) = await open(tester, null);
    expect(find.text('O‘lchamlaringizni bir marta kiriting'), findsOneWidget);
    expect(find.textContaining('Oila'), findsNothing);
    server.onPut = JsonReply(200, {'passport': fullJson()});
    await app.open(find.text('O‘lchamlarni kiritish'));
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(find.text('O‘lchamlarni kiritish'), findsOneWidget, reason: 'the form\'s title');
    expect(key('sizeForm.delete'), findsNothing, reason: 'nothing to delete yet');
    for (final m in ['heightCm', 'chestCm', 'waistCm', 'hipsCm', 'insideLegCm', 'footCm']) {
      expect(key('sizeForm.measure.$m'), findsOneWidget, reason: m);
    }
    await app.tap(key('sizeForm.body.woman'));
    await type(app, 'sizeForm.measure.chestCm', '88');
    await type(app, 'sizeForm.measure.footCm', '24,5');
    server.passport = fullJson();
    await app.tap(key('sizeForm.save'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();

    expect(server.put, [
      {'body': 'woman', 'chestCm': 88, 'footCm': 24.5},
    ]);
    expect(find.byType(SizeFormScreen), findsNothing);
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(server.reads, 2, reason: 'the passport is read again after the save');
    expect(textIn('sizes.card', 'S · RU 44 · EU 38'), findsOneWidget);
  });

  testWidgets('a wrong form is not sent: it says what is wrong', (tester) async {
    final (app, server) = await open(tester, null, at: AtlasRoutes.profileSizesEdit);
    await app.tap(key('sizeForm.save'));
    expect(find.text('O‘lcham turini tanlang'), findsOneWidget);
    expect(server.put, isEmpty);

    await app.tap(key('sizeForm.body.woman'));
    await type(app, 'sizeForm.measure.footCm', '24,55');
    expect(find.text('Ko‘pi bilan bir xona kasr (masalan, 24,5)'), findsOneWidget);
    await type(app, 'sizeForm.measure.footCm', '14');
    expect(find.text('15 dan 35 sm gacha bo‘lsin'), findsOneWidget);
    await type(app, 'sizeForm.measure.footCm', '24,5');
    await type(app, 'sizeForm.measure.chestCm', '200');
    expect(find.text('60 dan 180 sm gacha bo‘lsin'), findsOneWidget);
    await type(app, 'sizeForm.measure.heightCm', '99');
    expect(find.text('100 dan 230 sm gacha bo‘lsin'), findsOneWidget);
    await app.tap(key('sizeForm.save'));
    expect(server.put, isEmpty);
  });

  testWidgets('"Qanday o‘lchanadi?" explains every measurement', (tester) async {
    final (app, _) = await open(tester, null, at: AtlasRoutes.profileSizesEdit);
    await tester.ensureVisible(key('sizeForm.howTo'));
    await app.tap(key('sizeForm.howTo'));
    expect(key('sizeForm.howToSheet'), findsOneWidget);
    expect(find.textContaining('Lenta ko‘krakning'), findsOneWidget);
    expect(find.textContaining('tovondan eng uzun barmoq uchigacha'), findsOneWidget);
  });

  testWidgets('changing: the form starts from the passport; a cleared field is left out of the whole passport', (
    tester,
  ) async {
    final (app, server) = await open(tester, fullJson());
    await app.open(key('sizes.edit'));
    expect(find.text('O‘lchamlarni o‘zgartirish'), findsOneWidget);
    expect(tester.widget<LooklyChoicePill>(key('sizeForm.body.woman')).selected, isTrue);
    expect(find.text('24,5'), findsOneWidget);
    await app.tap(key('sizeForm.body.man'));
    await type(app, 'sizeForm.measure.chestCm', '');
    await type(app, 'sizeForm.measure.footCm', '27');
    server.onPut = JsonReply(200, {'passport': fullJson()});
    await app.tap(key('sizeForm.save'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.put, [
      {'body': 'man', 'waistCm': 71, 'hipsCm': 95, 'insideLegCm': 81, 'footCm': 27},
    ]);
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(server.reads, 2);
  });

  testWidgets('tapping the card opens the same form', (tester) async {
    final (app, _) = await open(tester, fullJson());
    await app.open(key('sizes.card'));
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(find.text('O‘lchamlarni o‘zgartirish'), findsOneWidget);
  });

  testWidgets('a refused save keeps the form and says why', (tester) async {
    final (app, server) = await open(tester, null, at: AtlasRoutes.profileSizesEdit);
    server.onPut = JsonReply(500, errorBody('INTERNAL'));
    await app.tap(key('sizeForm.body.woman'));
    await type(app, 'sizeForm.measure.chestCm', '88');
    await app.tap(key('sizeForm.save'));
    expect(key('sizeForm.failure'), findsOneWidget);
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(find.text('88'), findsOneWidget, reason: 'what was typed stays');
  });

  testWidgets('a save the server refuses as invalid says the server\'s reason', (tester) async {
    final (app, server) = await open(tester, null, at: AtlasRoutes.profileSizesEdit);
    server.onPut = JsonReply(400, errorBody('VALIDATION_ERROR', error: 'Ko‘krak aylanasi 60 dan 180 gacha bo‘lsin'));
    await app.tap(key('sizeForm.body.woman'));
    await type(app, 'sizeForm.measure.chestCm', '88');
    await app.tap(key('sizeForm.save'));
    expect(server.put, hasLength(1));
    expect(tester.widget<Text>(key('sizeForm.failure')).data, 'Ko‘krak aylanasi 60 dan 180 gacha bo‘lsin');
    expect(find.byType(SizeFormScreen), findsOneWidget);
  });

  testWidgets('a save answered without the passport is a failure, not a silent success', (tester) async {
    final (app, server) = await open(tester, null, at: AtlasRoutes.profileSizesEdit);
    server.onPut = JsonReply(200, {'passport': null});
    await app.tap(key('sizeForm.body.man'));
    await app.tap(key('sizeForm.save'));
    expect(server.put, [
      {'body': 'man'},
    ]);
    expect(key('sizeForm.failure'), findsOneWidget);
    expect(find.text('O‘lchamlar saqlandi'), findsNothing);
    expect(find.byType(SizeFormScreen), findsOneWidget);
  });

  testWidgets('deleting asks first, then sends one DELETE and shows the empty passport', (tester) async {
    final (app, server) = await open(tester, fullJson());
    await app.open(key('sizes.edit'));
    await app.tap(key('sizeForm.delete'));
    expect(find.text('O‘lchamlar o‘chirilsinmi?'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(server.deletes, 0);
    await app.tap(key('sizeForm.delete'));
    server.passport = null;
    await app.tap(key('sizeForm.deleteConfirm'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.deletes, 1);
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(find.text('O‘lchamlaringizni bir marta kiriting'), findsOneWidget);
  });

  testWidgets('a refused deletion keeps the form and says why', (tester) async {
    final (app, server) = await open(tester, fullJson());
    await app.open(key('sizes.edit'));
    server.onDelete = JsonReply(500, errorBody('INTERNAL'));
    await app.tap(key('sizeForm.delete'));
    await app.tap(key('sizeForm.deleteConfirm'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.deletes, 1);
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(key('sizeForm.failure'), findsOneWidget);
  });

  testWidgets('a passport the app cannot read (an unknown body) is an error, not a guess', (tester) async {
    await open(tester, passportJson(body: 'girl'));
    expect(find.byType(ErrorStateView), findsOneWidget);
    expect(key('sizes.card'), findsNothing);
  });

  testWidgets('a failed read says so, with a retry', (tester) async {
    final app = ProfileApp(tester);
    var fail = true;
    app.h.backend.handlers[sizesPath] = (_) =>
        fail ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'passport': fullJson()});
    await app.start(at: AtlasRoutes.profileSizes);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ErrorStateView), findsOneWidget);
    fail = false;
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(key('sizes.card'), findsOneWidget);
  });

  testWidgets('the form opened directly waits for the passport and offers a retry when it fails', (tester) async {
    final app = ProfileApp(tester);
    var fail = true;
    app.h.backend.handlers[sizesPath] = (_) =>
        fail ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'passport': fullJson()});
    await app.start(at: AtlasRoutes.profileSizesEdit);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ErrorStateView), findsOneWidget);
    expect(key('sizeForm.save'), findsNothing);
    fail = false;
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.text('24,5'), findsOneWidget);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the passport and the form fit without overflow', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (app, _) = await open(tester, fullJson());
      expect(tester.takeException(), isNull);
      // The title may wrap, but only between its words: its last word
      // lies on one line.
      const title = 'Mening o‘lchamlarim';
      final paragraph = tester.renderObject<RenderParagraph>(find.text(title));
      final word = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: title.indexOf('o‘lchamlarim'), extentOffset: title.length),
      );
      expect(word.map((box) => box.top).toSet(), hasLength(1));
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.scrollUntilVisible(key('sizes.note'), 200, scrollable: list);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(key('sizes.edit')).height, greaterThanOrEqualTo(48));
      await app.open(key('sizes.edit'));
      expect(tester.takeException(), isNull);
      final form = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.scrollUntilVisible(key('sizeForm.howTo'), 200, scrollable: form);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(key('sizeForm.save')).height, greaterThanOrEqualTo(48));
    });
  }
}
