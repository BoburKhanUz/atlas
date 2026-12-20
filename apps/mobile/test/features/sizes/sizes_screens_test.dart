import 'dart:convert';

import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/widgets/lookly_choice_pill.dart';
import 'package:atlas_mobile/core/widgets/state_views.dart';
import 'package:atlas_mobile/features/profile/presentation/profile_screen.dart';
import 'package:atlas_mobile/features/sizes/presentation/size_form_screen.dart';
import 'package:atlas_mobile/features/sizes/presentation/sizes_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../profile/profile_screens_test.dart' show ProfileApp;

const sizesPath = '/api/v1/sizes';
String personPath(String id) => '$sizesPath/$id';

/// A person as the server sends it: no measurement and no size unless given.
Map<String, Object?> personJson(
  String id, {
  String name = 'Dilnoza',
  String relation = 'self',
  String body = 'woman',
  Map<String, Object?> measures = const {},
  Map<String, Object?> sizes = const {},
}) => {
  'id': id,
  'name': name,
  'relation': relation,
  'body': body,
  'heightCm': null,
  'chestCm': null,
  'waistCm': null,
  'hipsCm': null,
  'insideLegCm': null,
  'footCm': null,
  ...measures,
  'sizes': {'tops': null, 'bottoms': null, 'jeans': null, 'shoes': null, 'kids': null, ...sizes},
};

/// Dilnoza as the server works her sizes out (docs/plan/BA1.md, and the
/// same values in apps/api's sizes integration test): chest 88 is RU 44, S,
/// EU 38; hips 95 are RU 44, within 1 cm of 46; waist 71 and inside leg 81
/// are W28 L32; a 24.5 cm foot is EU 39, within 2 mm of 39.5.
Map<String, Object?> dilnozaJson() => personJson(
  'p1',
  measures: {'chestCm': 88, 'waistCm': 71, 'hipsCm': 95, 'insideLegCm': 81, 'footCm': 24.5},
  sizes: {
    'tops': {'letter': 'S', 'ru': 44, 'eu': 38, 'between': false},
    'bottoms': {'ru': 44, 'between': true},
    'jeans': {'w': 28, 'l': 32},
    'shoes': {'eu': 39, 'footCm': 24.5, 'between': true},
  },
);

/// The passport's server: GET answers [people]; POST, PATCH and DELETE are
/// recorded and answered by the test's replies.
class SizesServer {
  SizesServer(this.app, this.people);
  final ProfileApp app;
  List<Map<String, Object?>> people;
  FakeReply? onAdd;
  FakeReply? onChange;
  FakeReply? onDelete;
  final added = <Object?>[];
  final changed = <String, Object?>{};
  final deleted = <String>[];

  void install() {
    app.h.backend.handlers[sizesPath] = (r) {
      if (r.method == 'GET') return JsonReply(200, {'people': people});
      added.add(jsonDecode(r.bodyText));
      return onAdd ?? JsonReply(500, errorBody('INTERNAL'));
    };
    for (final p in [...people, personJson('new')]) {
      final id = p['id']! as String;
      app.h.backend.handlers[personPath(id)] = (r) {
        if (r.method == 'DELETE') {
          deleted.add(id);
          return onDelete ?? JsonReply(200, {'ok': true});
        }
        changed[id] = jsonDecode(r.bodyText);
        return onChange ?? JsonReply(500, errorBody('INTERNAL'));
      };
    }
  }

  int get reads => app.h.backend.to(sizesPath).where((r) => r.method == 'GET').length;
}

void main() {
  setUpAll(loadAppFonts);

  Finder key(String k) => find.byKey(Key(k));
  Finder textIn(String k, String text) => find.descendant(of: key(k), matching: find.text(text));

  Future<(ProfileApp, SizesServer)> open(
    WidgetTester tester,
    List<Map<String, Object?>> people, {
    String at = AtlasRoutes.profileSizes,
  }) async {
    final app = ProfileApp(tester);
    final server = SizesServer(app, people)..install();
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
    SizesServer(app, [dilnozaJson()]).install();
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

  testWidgets('a person\'s card: who, each size, "between two" and the note that shops differ', (tester) async {
    await open(tester, [dilnozaJson()]);
    expect(textIn('sizes.person.p1', 'Dilnoza'), findsOneWidget);
    expect(textIn('sizes.person.p1', 'Men, ayol'), findsOneWidget);
    for (final (label, value) in [
      ('Ust kiyim, ko‘ylak', 'S · RU 44 · EU 38'),
      ('Shim, yubka', 'RU 44'),
      ('Jinsi', 'W28 L32'),
      ('Oyoq kiyim', 'EU 39 · 24,5 sm'),
    ]) {
      expect(textIn('sizes.person.p1', label), findsOneWidget);
      expect(textIn('sizes.person.p1', value), findsOneWidget);
    }
    expect(textIn('sizes.person.p1', 'Ikki o‘lcham orasida — kattarog‘ini oling'), findsNWidgets(2));
    expect(key('sizes.missing.p1'), findsNothing);
    expect(
      textIn('sizes.note', 'Brendga qarab bir o‘lcham farq qilishi mumkin — do‘kon jadvali bilan solishtiring.'),
      findsOneWidget,
    );
  });

  testWidgets('a person without measurements: no sizes, what to measure, no copy button', (tester) async {
    await open(tester, [personJson('p2', name: 'Aziz', relation: 'spouse', body: 'man')]);
    expect(
      tester.widget<Text>(key('sizes.missing.p2')).data,
      'O‘lchamlarni kiriting: ko‘krak aylanasi, bel aylanasi, oyoq ichki uzunligi, oyoq kafti uzunligi.',
    );
    expect(key('sizes.copy.p2'), findsNothing);
  });

  testWidgets('"Nusxalash" puts the sizes on the clipboard as text', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
    final (app, _) = await open(tester, [dilnozaJson()]);
    await app.tap(key('sizes.copy.p1'));
    expect(copied, startsWith('Dilnoza (ayol)\nO‘lchamlar: ko‘krak aylanasi 88 sm'));
    expect(copied, endsWith('Oyoq kiyim: EU 39 · 24,5 sm (Ikki o‘lcham orasida — kattarog‘ini oling)'));
    expect(find.text('O‘lchamlar nusxalandi'), findsOneWidget);
  });

  testWidgets('empty: "O‘zimni qo‘shish" opens the form with "Men" chosen; saving sends one POST', (tester) async {
    final (app, server) = await open(tester, []);
    expect(find.text('O‘lchamlaringizni bir marta kiriting'), findsOneWidget);
    server.onAdd = JsonReply(201, {'person': dilnozaJson()});
    await app.open(find.text('O‘zimni qo‘shish'));
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(find.text('Kishi qo‘shish'), findsOneWidget);
    expect(tester.widget<LooklyChoicePill>(key('sizeForm.relation.self')).selected, isTrue);
    expect(key('sizeForm.measure.chestCm'), findsNothing, reason: 'measurements come with the size system');

    await type(app, 'sizeForm.name', ' Dilnoza ');
    await app.tap(key('sizeForm.body.woman'));
    for (final m in ['heightCm', 'chestCm', 'waistCm', 'hipsCm', 'insideLegCm', 'footCm']) {
      expect(key('sizeForm.measure.$m'), findsOneWidget, reason: m);
    }
    await type(app, 'sizeForm.measure.chestCm', '88');
    await type(app, 'sizeForm.measure.footCm', '24,5');
    server.people = [dilnozaJson()];
    await app.tap(key('sizeForm.save'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();

    expect(server.added, [
      {'name': 'Dilnoza', 'relation': 'self', 'body': 'woman', 'chestCm': 88, 'footCm': 24.5},
    ]);
    expect(find.byType(SizeFormScreen), findsNothing);
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(server.reads, 2, reason: 'the passport is read again after the save');
    expect(textIn('sizes.person.p1', 'S · RU 44 · EU 38'), findsOneWidget);
  });

  testWidgets('a wrong form is not sent: it says what is wrong', (tester) async {
    final (app, server) = await open(tester, [], at: AtlasRoutes.profileSizesNew);
    await app.tap(key('sizeForm.save'));
    expect(find.text('Ismni yozing'), findsOneWidget);
    expect(find.text('O‘lcham turini tanlang'), findsOneWidget);
    expect(server.added, isEmpty);

    await type(app, 'sizeForm.name', 'Dilnoza');
    await app.tap(key('sizeForm.body.woman'));
    await type(app, 'sizeForm.measure.footCm', '24,55');
    expect(find.text('Ko‘pi bilan bir xona kasr (masalan, 24,5)'), findsOneWidget);
    await type(app, 'sizeForm.measure.footCm', '24,5');
    await type(app, 'sizeForm.measure.chestCm', '200');
    expect(find.text('40 dan 180 sm gacha bo‘lsin'), findsOneWidget);
    await app.tap(key('sizeForm.save'));
    expect(server.added, isEmpty);
  });

  testWidgets('a child: only the height and the foot are asked', (tester) async {
    final (app, _) = await open(tester, [], at: AtlasRoutes.profileSizesNew);
    await app.tap(key('sizeForm.relation.child'));
    await app.tap(key('sizeForm.body.boy'));
    expect(key('sizeForm.measure.heightCm'), findsOneWidget);
    expect(key('sizeForm.measure.footCm'), findsOneWidget);
    expect(key('sizeForm.measure.chestCm'), findsNothing);
    await app.tap(key('sizeForm.howTo'));
    expect(key('sizeForm.howToSheet'), findsOneWidget);
    expect(find.textContaining('tovondan eng uzun barmoq uchigacha'), findsOneWidget);
    expect(find.textContaining('Lenta ko‘krakning'), findsNothing);
  });

  testWidgets('"Men" cannot be chosen twice', (tester) async {
    final (app, _) = await open(tester, [dilnozaJson()], at: AtlasRoutes.profileSizesNew);
    expect(tester.widget<LooklyChoicePill>(key('sizeForm.relation.self')).onTap, isNull);
    expect(tester.widget<LooklyChoicePill>(key('sizeForm.relation.self')).selected, isFalse);
    await app.tap(key('sizeForm.save'));
    expect(find.text('Kimligini tanlang'), findsOneWidget);
  });

  testWidgets('changing a person: the form starts from them; a cleared field is sent as null', (tester) async {
    final (app, server) = await open(tester, [dilnozaJson()]);
    await app.open(key('sizes.person.p1'));
    expect(find.text('O‘lchamlarni o‘zgartirish'), findsOneWidget);
    expect(find.text('24,5'), findsOneWidget);
    await type(app, 'sizeForm.measure.chestCm', '');
    await type(app, 'sizeForm.measure.footCm', '27');
    server.onChange = JsonReply(200, {'person': dilnozaJson()});
    await app.tap(key('sizeForm.save'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.changed['p1'], {
      'name': 'Dilnoza',
      'relation': 'self',
      'body': 'woman',
      'heightCm': null,
      'chestCm': null,
      'waistCm': 71,
      'hipsCm': 95,
      'insideLegCm': 81,
      'footCm': 27,
    });
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(server.reads, 2);
  });

  testWidgets('a refused save keeps the form and says why', (tester) async {
    final (app, server) = await open(tester, [], at: AtlasRoutes.profileSizesNew);
    server.onAdd = JsonReply(409, errorBody('CONFLICT', error: 'O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi'));
    await type(app, 'sizeForm.name', 'Dilnoza');
    await app.tap(key('sizeForm.body.woman'));
    await app.tap(key('sizeForm.save'));
    expect(tester.widget<Text>(key('sizeForm.failure')).data, 'O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi');
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(find.text('Dilnoza'), findsOneWidget, reason: 'what was typed stays');
  });

  testWidgets('deleting asks first, then sends one DELETE and reads the passport again', (tester) async {
    final (app, server) = await open(tester, [dilnozaJson()]);
    await app.open(key('sizes.person.p1'));
    await app.tap(key('sizeForm.delete'));
    expect(find.text('O‘chirilsinmi?'), findsOneWidget);
    await app.tap(find.text('Bekor qilish'));
    expect(server.deleted, isEmpty);
    await app.tap(key('sizeForm.delete'));
    server.people = [];
    await app.tap(key('sizeForm.deleteConfirm'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.deleted, ['p1']);
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(find.text('O‘lchamlaringizni bir marta kiriting'), findsOneWidget);
  });

  testWidgets('a refused deletion keeps the form and says why', (tester) async {
    final (app, server) = await open(tester, [dilnozaJson()]);
    await app.open(key('sizes.person.p1'));
    server.onDelete = JsonReply(500, errorBody('INTERNAL'));
    await app.tap(key('sizeForm.delete'));
    await app.tap(key('sizeForm.deleteConfirm'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(server.deleted, ['p1']);
    expect(find.byType(SizeFormScreen), findsOneWidget);
    expect(key('sizeForm.failure'), findsOneWidget);
  });

  testWidgets('a person who is not in the passport: "Topilmadi", and a way back', (tester) async {
    final (app, _) = await open(tester, [dilnozaJson()], at: AtlasRoutes.profileSizesEdit('gone'));
    expect(find.text('Topilmadi'), findsOneWidget);
    expect(find.text('Qayta urinish'), findsNothing);
    await app.tap(find.text('Pasportga qaytish'));
    expect(find.byType(SizesScreen), findsOneWidget);
    expect(key('sizes.person.p1'), findsOneWidget);
  });

  testWidgets('a person the app cannot read (an unknown relation) is an error, not a guess', (tester) async {
    await open(tester, [personJson('p1', relation: 'cousin')]);
    expect(find.byType(ErrorStateView), findsOneWidget);
    expect(key('sizes.person.p1'), findsNothing);
  });

  testWidgets('eight people: no more can be added', (tester) async {
    final (app, _) = await open(tester, [
      for (var i = 0; i < 8; i++) personJson('p$i', name: 'Kishi $i', relation: i == 0 ? 'self' : 'other'),
    ]);
    final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
    await tester.scrollUntilVisible(key('sizes.full'), 200, scrollable: list);
    expect(find.text('O‘lcham pasportiga ko‘pi bilan 8 kishi qo‘shiladi.'), findsOneWidget);
    await app.tap(key('sizes.add'));
    expect(find.byType(SizeFormScreen), findsNothing);
  });

  testWidgets('a failed read says so, with a retry', (tester) async {
    final app = ProfileApp(tester);
    var fail = true;
    app.h.backend.handlers[sizesPath] = (_) => fail
        ? JsonReply(500, errorBody('INTERNAL'))
        : JsonReply(200, {
            'people': [dilnozaJson()],
          });
    await app.start(at: AtlasRoutes.profileSizes);
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(ErrorStateView), findsOneWidget);
    fail = false;
    await app.tap(find.text('Qayta urinish'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(key('sizes.person.p1'), findsOneWidget);
  });

  for (final scale in [1.0, 1.6]) {
    testWidgets('320×568 at text $scale: the passport and the form fit without overflow', (tester) async {
      tester.view.physicalSize = const Size(320 * 3, 568 * 3);
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final (app, _) = await open(tester, [
        dilnozaJson(),
        personJson(
          'p2',
          name: 'Ali',
          relation: 'child',
          body: 'boy',
          sizes: {
            'kids': {'height': 116, 'between': true},
          },
        ),
      ]);
      expect(tester.takeException(), isNull);
      final list = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.scrollUntilVisible(key('sizes.note'), 200, scrollable: list);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(key('sizes.add')).height, greaterThanOrEqualTo(48));
      await tester.scrollUntilVisible(key('sizes.person.p1'), -200, scrollable: list);
      await app.open(key('sizes.person.p1'));
      expect(tester.takeException(), isNull);
      final form = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).last;
      await tester.scrollUntilVisible(key('sizeForm.howTo'), 200, scrollable: form);
      expect(tester.takeException(), isNull);
      expect(tester.getSize(key('sizeForm.save')).height, greaterThanOrEqualTo(48));
    });
  }
}
