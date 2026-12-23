import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/catalog/outfit_labels.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/core/share/share_sheet.dart';
import 'package:atlas_mobile/core/widgets/lookly_confirm_dialog.dart';
import 'package:atlas_mobile/core/widgets/lookly_pill_button.dart';
import 'package:atlas_mobile/core/widgets/lucide_icon.dart';
import 'package:atlas_mobile/core/widgets/round_icon_button.dart';
import 'package:atlas_mobile/core/widgets/signed_image.dart' show MediaFetcher;
import 'package:atlas_mobile/features/outfits/data/outfit_share_picture.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit_share.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_detail_screen.dart';
import 'package:atlas_mobile/features/outfits/presentation/outfit_share_controller.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:atlas_mobile/features/wardrobe/presentation/item_detail_screen.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/jpeg_fixtures.dart';
import '../wardrobe/wardrobe_fixtures.dart' show itemJson;
import 'outfit_fixtures.dart';

const _path = '${P.outfits}/o1';

/// The four garments of the owner's mockup (`design/m5-outfit-detail.png`):
/// (wardrobe item id, saved role, category, subcategory, colours).
const _garments = [
  ('coat1', 'outerwear', 'outerwear', 'coat', ['gray']),
  ('top1', 'top', 'knitwear', 'knit', ['beige']),
  ('bottom1', 'bottom', 'pants', 'trousers', ['navy']),
  ('shoes1', 'shoes', 'shoes', 'boots', ['black']),
];

/// A stored outfit as GET /outfits/{id} returns it.
Map<String, Object?> outfitJson({
  String? name = 'Juma kuni ofis',
  String? occasion = 'work',
  int? score = 86,
  bool isSaved = true,
  List<String> reasons = const ['Ob-havoga mos', 'Ranglar uyg‘un', 'Ish uchun mos'],
  String? explanation = 'Bugun salqin — palto va trikotaj issiq tutadi, to‘q ko‘k shim bilan uyg‘un.',
  Map<String, Object?>? weather,
  bool photos = true,
  bool byStylist = false,
  bool reported = false,
}) => {
  'outfit': {
    'id': 'o1',
    'name': name,
    'occasion': occasion,
    'score': score,
    'explanation': explanation,
    'explanationByStylist': byStylist,
    'reported': reported,
    'isSaved': isSaved,
    'createdAt': '2026-12-02T10:00:00.000Z',
    'updatedAt': '2026-12-02T10:00:00.000Z',
    'reasons': reasons,
    'weatherSnapshot': weather ?? weatherUsedJson(temperature: 8),
    'items': [
      for (final (i, (id, role, category, sub, colors)) in _garments.indexed)
        {
          'id': 'oi$i',
          'role': role,
          'wardrobeItemId': id,
          'item': {
            'id': id,
            'category': category,
            'subcategory': sub,
            'colors': colors,
            'style': 'casual',
            'material': null,
            'season': ['autumn', 'winter'],
            'images': [if (photos) imageObject(id)],
          },
        },
    ],
  },
};

/// The app opened on one outfit's page over the Outfits tab.
class DetailApp {
  DetailApp(this.tester);
  final WidgetTester tester;
  final h = SessionHarness(stored: livePair(1));
  late final ProviderContainer container;
  GoRouter get router => container.read(routerProvider);

  Map<String, Object?> Function() detail = outfitJson;

  /// More provider overrides (the share picture and sheet fakes).
  List<Override> overrides = [];

  /// The outfit cannot be read (a server error).
  bool failGet = false;

  /// Today's calendar day (10 December 2026 in Tashkent): (outfit id, worn).
  (String, bool)? today;

  List<Object?> get calendarWrites =>
      h.backend.to(P.calendarDay('2026-12-10')).map((r) => [r.method, jsonDecode(r.bodyText)]).toList();

  List<Object?> get patches =>
      h.backend.to(_path).where((r) => r.method == 'PATCH').map((r) => jsonDecode(r.bodyText)).toList();
  int get gets => h.backend.to(_path).where((r) => r.method == 'GET').length;

  Future<void> open() async {
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    h.backend.script(P.generate, [JsonReply(200, generateJson())]);
    h.backend.handlers[P.outfits] = (r) => JsonReply(200, listJson([summaryJson('o1')]));
    h.backend.handlers[_path] = (r) => switch (r.method) {
      'GET' => failGet ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, detail()),
      'PATCH' => JsonReply(
        200,
        rowJson(
          'o1',
          name: (jsonDecode(r.bodyText) as Map)['name'] as String? ?? 'Juma kuni ofis',
          isSaved: (jsonDecode(r.bodyText) as Map)['isSaved'] as bool? ?? true,
        ),
      ),
      _ => JsonReply(200, {'ok': true}),
    };
    h.backend.handlers[P.calendar] = (r) => JsonReply(
      200,
      calendarJson([if (today case (final id, final worn)) calendarDayJson('2026-12-10', summaryJson(id), worn: worn)]),
    );
    h.backend.handlers[P.calendarDay('2026-12-10')] = (r) {
      final body = jsonDecode(r.bodyText) as Map<String, Object?>;
      today = (body['outfitId']! as String, body['worn']! as bool);
      return JsonReply(200, {'day': calendarDayJson('2026-12-10', summaryJson(today!.$1), worn: today!.$2)});
    };
    for (final (id, _, _, _, _) in _garments) {
      h.backend.handlers['${P.wardrobe}/$id'] = (r) => JsonReply(200, {'item': itemJson(id)});
      for (final suffix in ['', '_thumb', '_display']) {
        h.backend.handlers['/api/v1/media/users/u1/$id$suffix.webp'] = (r) =>
            BytesReply(200, fixtureBytes('plain_landscape.jpg'));
      }
    }
    container = ProviderContainer(
      overrides: [
        ...appOverrides(h),
        calendarClockProvider.overrideWithValue(() => DateTime.utc(2026, 12, 10, 5)),
        ...overrides,
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
    router.go(AtlasRoutes.outfits);
    await settle();
    unawaited(router.push(AtlasRoutes.outfitDetail('o1')));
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
}

Finder _key(String k) => find.byKey(Key(k));

/// The picture maker: records what it was asked to draw; [failures] are
/// thrown one per call, first to last; [hold] keeps a call waiting.
class _Picture implements OutfitSharePicture {
  final drawn = <OutfitShare>[];
  final failures = <Object>[];
  Completer<void>? hold;
  static final png = Uint8List.fromList([137, 80, 78, 71]);

  @override
  Future<Uint8List> draw(OutfitShare share) async {
    drawn.add(share);
    if (hold case final h?) await h.future;
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return png;
  }

  @override
  MediaFetcher get fetch => throw UnimplementedError();
  @override
  Future<ByteData> Function(String key) get loadAsset => throw UnimplementedError();
  @override
  Future<bool> Function() get hasNetwork => throw UnimplementedError();
}

/// The phone's share sheet: records each share; [error] is thrown after it.
class _Sheet implements ShareSheet {
  final shared = <(Uint8List, String, String)>[];
  Object? error;

  @override
  Future<void> sharePng(Uint8List png, {required String fileName, required String text}) async {
    shared.add((png, fileName, text));
    if (error case final e?) throw e;
  }
}

extension on DetailApp {
  (_Picture, _Sheet) fakeShare() {
    final picture = _Picture();
    final sheet = _Sheet();
    overrides = [outfitSharePictureProvider.overrideWithValue(picture), shareSheetProvider.overrideWithValue(sheet)];
    return (picture, sheet);
  }
}

void main() {
  setUpAll(loadAppFonts);

  testWidgets('the mockup\'s parts: header, title, chips, the clothes, why it fits, the save pill', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    expect(find.text('Obraz'), findsOneWidget, reason: 'the centred title');
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).glyph, LucideGlyph.chevronLeft);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.rename')).glyph, LucideGlyph.pencil);
    final delete = tester.widget<RoundIconButton>(_key('outfitDetail.delete'));
    expect(delete.glyph, LucideGlyph.trash);
    expect(delete.color, AtlasColors.error);

    expect(find.text('Juma kuni ofis'), findsOneWidget);
    expect(find.text('Ish'), findsOneWidget);
    expect(find.text('+8° · Bulutli'), findsOneWidget, reason: 'signed, as everywhere (M5.21.1)');
    expect(find.text('Moslik 86%'), findsOneWidget);
    expect(find.text('Kiyimlar'), findsOneWidget);
    for (final (name, line) in [
      ('Palto', 'Ustki kiyim · Kulrang'),
      ('Trikotaj', 'Ustki qism · Bej'),
      ('Klassik shim', 'Pastki qism · To‘q ko‘k'),
      ('Botinka', 'Poyabzal · Qora'),
    ]) {
      expect(find.text(name), findsOneWidget, reason: name);
      expect(find.text(line), findsOneWidget, reason: line);
    }
    await tester.scrollUntilVisible(find.text('Nega mos?'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('Nega mos?'), findsOneWidget);
    for (final r in ['Ob-havoga mos', 'Ranglar uyg‘un', 'Ish uchun mos']) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    expect(find.textContaining('Bugun salqin'), findsOneWidget);
    final save = tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave'));
    expect(save.label, 'Saqlanganlardan olish');
    expect(save.filled, isFalse, reason: 'the white secondary pill');
    expect(save.glyph, LucideGlyph.bookmarkMinus);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the chips follow the occasion and leave out what is unknown', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(occasion: null, score: null, weather: const {});
    await app.open();
    expect(find.byKey(const Key('outfitDetail.chip.occasion')), findsNothing);
    expect(find.byKey(const Key('outfitDetail.chip.weather')), findsNothing);
    expect(find.byKey(const Key('outfitDetail.chip.score')), findsNothing);
    expect(find.textContaining('Moslik'), findsNothing);
  });

  test('each occasion has its own Lucide icon', () {
    expect(
      {
        for (final o in ['work', 'wedding', 'date', 'travel', 'casual', 'other', 'unknown'])
          o: OutfitLabels.occasionGlyph(o),
      },
      {
        'work': LucideGlyph.briefcase,
        'wedding': LucideGlyph.gem,
        'date': LucideGlyph.heart,
        'travel': LucideGlyph.plane,
        'casual': LucideGlyph.shirt,
        'other': LucideGlyph.calendar,
        'unknown': LucideGlyph.calendar,
      },
    );
  });

  test('each weather condition has its own Lucide icon', () {
    expect(
      {
        for (final c in ['clear', 'partly_cloudy', 'cloudy', 'rain', 'thunderstorm', 'snow', 'fog', 'unknown', null])
          c: OutfitLabels.weatherGlyph(c),
      },
      {
        'clear': LucideGlyph.sun,
        'partly_cloudy': LucideGlyph.cloudSun,
        'cloudy': LucideGlyph.cloud,
        'rain': LucideGlyph.cloudRain,
        'thunderstorm': LucideGlyph.cloudLightning,
        'snow': LucideGlyph.snowflake,
        'fog': LucideGlyph.cloudFog,
        'unknown': LucideGlyph.thermometer,
        null: LucideGlyph.thermometer,
      },
    );
  });

  testWidgets('no reasons and no explanation: no "Nega mos?" card', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(reasons: const [], explanation: null);
    await app.open();
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
    await app.settle();
    expect(find.text('Botinka'), findsOneWidget, reason: 'scrolled to the end');
    expect(find.text('Nega mos?'), findsNothing);
    expect(_key('outfitDetail.why'), findsNothing);
  });

  testWidgets('a garment row opens its page; back reloads the outfit (it may have changed)', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    final before = app.gets;
    await app.tap(_key('outfitDetail.item.bottom1'));
    expect(find.byType(ItemDetailScreen), findsOneWidget);
    expect(app.h.backend.calls('${P.wardrobe}/bottom1'), greaterThan(0), reason: 'the garment tapped');
    await app.tap(_key('item.back'));
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    expect(app.gets, before + 1);
    expect(_key('outfitDetail.item.bottom1'), findsOneWidget, reason: 'shown throughout, no loading flash');
  });

  testWidgets('rename: a sheet with the name, its counter, Saqlash off when empty; cancel sends nothing', (
    tester,
  ) async {
    final app = DetailApp(tester);
    await app.open();
    await app.tap(_key('outfitDetail.rename'));
    expect(find.text('Obraz nomi'), findsOneWidget);
    final field = _key('outfitDetail.nameField');
    expect(tester.widget<TextField>(field).controller!.text, 'Juma kuni ofis');
    expect(find.text('14 / 80'), findsOneWidget);
    final semantics = tester.ensureSemantics();
    expect(
      find.bySemanticsLabel(RegExp(r'^\d+ / 80$')),
      findsNothing,
      reason: 'the count is not read on every keystroke; the field tells its limit',
    );
    expect(
      tester.getSemantics(find.descendant(of: field, matching: find.byType(EditableText))),
      isSemantics(isTextField: true, maxValueLength: 80),
    );
    semantics.dispose();
    await tester.enterText(field, '   ');
    await tester.pump();
    expect(tester.widget<LooklyPillButton>(find.byWidgetPredicate(_saveButton)).onPressed, isNull);
    await app.tap(_key('outfitDetail.nameCancel'));
    expect(find.text('Obraz nomi'), findsNothing);
    expect(app.patches, isEmpty);

    await app.tap(_key('outfitDetail.rename'));
    await tester.enterText(field, '  Dushanba  ');
    await app.tap(_key('outfitDetail.nameSave'));
    expect(app.patches, [
      {'name': 'Dushanba'},
    ]);
    expect(find.text('Dushanba'), findsOneWidget);
  });

  testWidgets('delete asks first in the app\'s question card; "Bekor qilish" keeps the outfit', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    await app.tap(_key('outfitDetail.delete'));
    final dialog = tester.widget<LooklyConfirmDialog>(find.byType(LooklyConfirmDialog));
    expect(dialog.title, 'Obrazni o‘chirasizmi?');
    expect(dialog.message, 'Kiyimlaringiz garderobda qoladi; faqat shu obraz o‘chadi.');
    expect(dialog.destructive, isTrue);
    await app.tap(find.text('Bekor qilish'));
    expect(find.byType(LooklyConfirmDialog), findsNothing);
    expect(app.h.backend.to(_path).where((r) => r.method == 'DELETE'), isEmpty);
    expect(find.byType(OutfitDetailScreen), findsOneWidget);

    await app.tap(_key('outfitDetail.delete'));
    await app.tap(_key('outfitDetail.confirmDelete'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(OutfitDetailScreen), findsNothing);
    expect(app.h.backend.to(_path).where((r) => r.method == 'DELETE'), hasLength(1));
  });

  testWidgets('while a change is sent: the buttons are off, the save pill spins, back waits', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    final gate = Gate();
    app.h.backend.gates[_path] = gate;
    await tester.tap(_key('outfitDetail.toggleSave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).loading, isTrue);
    for (final k in ['outfitDetail.back', 'outfitDetail.rename', 'outfitDetail.delete', 'outfitDetail.share']) {
      expect(tester.widget<RoundIconButton>(_key(k)).onPressed, isNull, reason: k);
    }
    expect(
      tester
          .widget<InkWell>(find.descendant(of: _key('outfitDetail.item.top1'), matching: find.byType(InkWell)).first)
          .onTap,
      isNull,
    );
    gate.open();
    await app.settle();
    expect(app.patches, [
      {'isSaved': false},
    ]);
    final save = tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave'));
    expect(save.loading, isFalse);
    expect(save.label, 'Saqlash');
    expect(save.glyph, LucideGlyph.bookmarkPlus);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).onPressed, isNotNull);
  });

  testWidgets('rename and delete spin while they are sent; nothing else can start', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    final gate = Gate();
    app.h.backend.gates[_path] = gate;
    await app.tap(_key('outfitDetail.rename'));
    await tester.enterText(_key('outfitDetail.nameField'), 'Dushanba');
    await tester.tap(_key('outfitDetail.nameSave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.rename')).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.delete')).loading, isFalse);
    expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).onPressed, isNull);
    // System back waits too.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    gate.open();
    await app.settle();
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.rename')).loading, isFalse);

    final hold = Gate();
    app.h.backend.gates[_path] = hold;
    await app.tap(_key('outfitDetail.delete'));
    await tester.tap(_key('outfitDetail.confirmDelete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.delete')).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.rename')).onPressed, isNull);
    hold.open();
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(OutfitDetailScreen), findsNothing);
  });

  testWidgets('"Bugun kiydim" puts the saved outfit on today as worn; "Bugun kiyildi" takes the mark back', (
    tester,
  ) async {
    final app = DetailApp(tester)..today = ('o9', false); // another outfit planned for today
    await app.open();
    final button = _key('outfitDetail.wornToday');
    expect(find.descendant(of: button, matching: find.text('Bugun kiydim')), findsOneWidget);
    await app.tap(button);
    expect(find.descendant(of: button, matching: find.text('Bugun kiyildi')), findsOneWidget);
    expect(find.text('Bugun kiyildi deb belgilandi'), findsOneWidget);
    await app.tap(button);
    expect(find.descendant(of: button, matching: find.text('Bugun kiydim')), findsOneWidget);
    expect(app.calendarWrites, [
      [
        'PUT',
        {'outfitId': 'o1', 'worn': true},
      ],
      [
        'PUT',
        {'outfitId': 'o1', 'worn': false},
      ],
    ]);
    // Taken back, the outfit stays planned for today.
    expect(app.today, ('o1', false));
    // Each change is told to the morning reminder.
    expect(app.container.read(calendarChangesProvider), 2);
  });

  testWidgets('"Bugun kiydim" refused as Premium-only (B11): says so once; the button stays off on this visit', (
    tester,
  ) async {
    final app = DetailApp(tester);
    await app.open();
    app.h.backend.handlers[P.calendarDay('2026-12-10')] = (r) => JsonReply(403, errorBody('PREMIUM_REQUIRED'));
    final button = _key('outfitDetail.wornToday');
    await app.tap(button);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(button).onPressed, isNull, reason: 'another tap would be refused too');
    expect(find.descendant(of: button, matching: find.text('Bugun kiydim')), findsOneWidget);
    expect(app.h.backend.to(P.calendarDay('2026-12-10')), hasLength(1));
  });

  testWidgets('already worn today: the page opens on "Bugun kiyildi"; an unsaved outfit has no button', (tester) async {
    final app = DetailApp(tester)..today = ('o1', true);
    await app.open();
    expect(find.descendant(of: _key('outfitDetail.wornToday'), matching: find.text('Bugun kiyildi')), findsOneWidget);
    await app.tap(_key('outfitDetail.toggleSave'));
    expect(_key('outfitDetail.wornToday'), findsNothing);
    expect(app.calendarWrites, isEmpty);
  });

  testWidgets('a page that did not load: back works, rename, delete and save are not shown', (tester) async {
    final app = DetailApp(tester)..failGet = true;
    await app.open();
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(_key('outfitDetail.rename'), findsNothing);
    expect(_key('outfitDetail.delete'), findsNothing);
    expect(_key('outfitDetail.toggleSave'), findsNothing);
    await app.tap(_key('outfitDetail.back'));
    expect(find.byType(OutfitDetailScreen), findsNothing);
  });

  testWidgets('an outfit whose items were all deleted says so in its card', (tester) async {
    final app = DetailApp(tester)
      ..detail = () {
        final j = outfitJson();
        ((j['outfit']! as Map)['items'] as List).clear();
        return j;
      };
    await app.open();
    expect(find.text('Bu obrazdagi kiyimlar garderobdan o‘chirilgan.'), findsOneWidget);
  });

  testWidgets('screen readers: a weather below zero is read with "minus"', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = DetailApp(tester)..detail = () => outfitJson(weather: weatherUsedJson(temperature: -4));
    await app.open();
    expect(find.text('-4° · Bulutli'), findsOne);
    expect(
      tester.getSemantics(_key('outfitDetail.chip.weather')),
      matchesSemantics(label: 'Ob-havo: minus 4 daraja, Bulutli'),
    );
    semantics.dispose();
  });

  group('Ulashish', () {
    testWidgets('beside the save pill; a tap shares the picture and the caption', (tester) async {
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      await app.open();
      final share = tester.widget<RoundIconButton>(_key('outfitDetail.share'));
      expect(share.glyph, LucideGlyph.share);
      expect(share.label, 'Ulashish');
      final pill = tester.getRect(_key('outfitDetail.toggleSave'));
      final button = tester.getRect(_key('outfitDetail.share'));
      expect(button.center.dy, moreOrLessEquals(pill.center.dy, epsilon: 0.5), reason: 'one row');
      expect(button.left, greaterThan(pill.right));

      await app.tap(_key('outfitDetail.share'));
      expect(picture.drawn, hasLength(1));
      expect(picture.drawn.single.title, 'Juma kuni ofis');
      expect(picture.drawn.single.tiles.map((t) => t.name), [
        'Kulrang palto',
        'Bej trikotaj',
        'To‘q ko‘k klassik shim',
        'Qora botinka',
      ]);
      expect(sheet.shared, hasLength(1));
      final (png, fileName, text) = sheet.shared.single;
      expect(png, _Picture.png);
      expect(fileName, 'lookly-outfit.png');
      expect(
        text,
        'Bugungi obrazim: kulrang palto, bej trikotaj, to‘q ko‘k klassik shim, qora botinka.\n'
        'Lookly — kiyimlaringizdan obraz yig‘ib beradigan ilova: lookly.uz',
      );
      expect(find.byType(SnackBar), findsNothing, reason: 'a closed or finished sheet says nothing');
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).loading, isFalse);
      expect(app.patches, isEmpty, reason: 'nothing is sent to the server');
    });

    testWidgets('no item has a photo: no share button', (tester) async {
      final app = DetailApp(tester);
      app.fakeShare();
      app.detail = () => outfitJson(photos: false);
      await app.open();
      expect(_key('outfitDetail.toggleSave'), findsOneWidget);
      expect(_key('outfitDetail.share'), findsNothing);
    });

    testWidgets('while the picture is made: it spins, the other changes wait, back still works', (tester) async {
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      app.today = ('o1', false);
      await app.open();
      picture.hold = Completer<void>();
      await tester.tap(_key('outfitDetail.share'));
      await tester.pump();
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).loading, isTrue);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).onPressed, isNull, reason: 'one at a time');
      for (final k in ['outfitDetail.rename', 'outfitDetail.delete']) {
        expect(tester.widget<RoundIconButton>(_key(k)).onPressed, isNull, reason: k);
      }
      expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).onPressed, isNull);
      expect(tester.widget<LooklyPillButton>(_key('outfitDetail.wornToday')).onPressed, isNull);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).onPressed, isNotNull);
      picture.hold!.complete();
      await app.settle();
      expect(sheet.shared, hasLength(1));
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).loading, isFalse);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.rename')).onPressed, isNotNull);
      expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).onPressed, isNotNull);

      // Leaving while it is made shares nothing and breaks nothing.
      picture.hold = Completer<void>();
      await tester.tap(_key('outfitDetail.share'));
      await tester.pump();
      await app.tap(_key('outfitDetail.back'));
      expect(find.byType(OutfitDetailScreen), findsNothing);
      picture.hold!.complete();
      await app.settle();
      expect(sheet.shared, hasLength(1));
      expect(tester.takeException(), isNull);
    });

    testWidgets('a photo link expired: the outfit is read again and the picture made once more', (tester) async {
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      await app.open();
      final before = app.gets;
      // The outfit read again carries fresh links.
      app.detail = () => jsonDecode(jsonEncode(outfitJson()).replaceAll('sig=', 'sig=fresh')) as Map<String, Object?>;
      picture.failures.add(const SharePictureException(SharePictureProblem.linkRefused));
      await app.tap(_key('outfitDetail.share'));
      expect(picture.drawn, hasLength(2));
      expect(app.gets, before + 1, reason: 'fresh links, read once');
      expect(picture.drawn[0].tiles.first.image.url, isNot(contains('sig=fresh')));
      expect(picture.drawn[1].tiles.map((t) => t.image.url), everyElement(contains('sig=fresh')));
      expect(sheet.shared, hasLength(1));
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('leaving while fresh links are fetched: nothing is shared, no error is reported', (tester) async {
      final reported = <Object>[];
      final previous = UnexpectedErrors.report;
      UnexpectedErrors.report = (e, _) => reported.add(e);
      addTearDown(() => UnexpectedErrors.report = previous);
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      await app.open();
      picture
        ..hold = Completer<void>()
        ..failures.add(const SharePictureException(SharePictureProblem.linkRefused));
      await tester.tap(_key('outfitDetail.share'));
      await tester.pump();
      await app.tap(_key('outfitDetail.back'));
      expect(find.byType(OutfitDetailScreen), findsNothing);
      final gets = app.gets;
      picture.hold!.complete();
      await app.settle();
      expect(sheet.shared, isEmpty);
      expect(app.gets, gets, reason: 'the outfit is not read for a page that is gone');
      expect(reported, isEmpty);
      expect(tester.takeException(), isNull);
    });

    for (final (name, failures, message) in [
      (
        'expired twice',
        const <Object>[
          SharePictureException(SharePictureProblem.linkRefused),
          SharePictureException(SharePictureProblem.linkRefused),
        ],
        OutfitShareController.failedMessage,
      ),
      (
        'a photo that is not a picture',
        const <Object>[SharePictureException(SharePictureProblem.other)],
        OutfitShareController.failedMessage,
      ),
      (
        'no network',
        const <Object>[NoNetworkFailure()],
        'Internet aloqasi yo‘q. Ulanishni tekshirib, qayta urinib ko‘ring.',
      ),
      (
        'the server cannot be reached',
        const <Object>[ApiUnreachableFailure()],
        'Lookly serveriga ulanib bo‘lmadi. Birozdan so‘ng qayta urinib ko‘ring.',
      ),
      (
        'the server too slow',
        const <Object>[TimeoutFailure('receive')],
        'Server javobi kechikdi. Qayta urinib ko‘ring.',
      ),
    ]) {
      testWidgets('$name: nothing is shared, the page says so, and a second tap tries again', (tester) async {
        final app = DetailApp(tester);
        final (picture, sheet) = app.fakeShare();
        await app.open();
        picture.failures.addAll(failures);
        await app.tap(_key('outfitDetail.share'));
        expect(sheet.shared, isEmpty);
        expect(find.text(message), findsOneWidget);
        expect(picture.drawn, hasLength(failures.length));
        // The message goes (it covers the bottom of the page meanwhile).
        tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)).removeCurrentSnackBar();
        await app.settle();
        await app.tap(_key('outfitDetail.share'));
        expect(sheet.shared, hasLength(1), reason: 'the next tap works');
      });
    }

    testWidgets('the outfit is gone when read again for fresh links: the page says why', (tester) async {
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      await app.open();
      app.h.backend.handlers[_path] = (r) => JsonReply(404, errorBody('NOT_FOUND'));
      picture.failures.add(const SharePictureException(SharePictureProblem.linkRefused));
      await app.tap(_key('outfitDetail.share'));
      expect(sheet.shared, isEmpty);
      expect(picture.drawn, hasLength(1));
      expect(find.text('Ma’lumot topilmadi. U o‘chirilgan bo‘lishi mumkin.'), findsOneWidget);
    });

    testWidgets('an unsaved outfit shares too (no "Bugun kiydim" above the row)', (tester) async {
      final app = DetailApp(tester);
      final (_, sheet) = app.fakeShare();
      app.detail = () => outfitJson(isSaved: false);
      await app.open();
      expect(_key('outfitDetail.wornToday'), findsNothing);
      final pill = tester.getRect(_key('outfitDetail.toggleSave'));
      final button = tester.getRect(_key('outfitDetail.share'));
      expect(button.center.dy, moreOrLessEquals(pill.center.dy, epsilon: 0.5));
      await app.tap(_key('outfitDetail.share'));
      expect(sheet.shared, hasLength(1));
    });

    testWidgets('the share sheet fails to open: the page says so', (tester) async {
      final app = DetailApp(tester);
      final (_, sheet) = app.fakeShare();
      await app.open();
      sheet.error = PlatformException(code: 'share-failed');
      await app.tap(_key('outfitDetail.share'));
      expect(find.text(OutfitShareController.failedMessage), findsOneWidget);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).loading, isFalse);
    });
  });

  testWidgets('screen readers: the buttons, the chips and each garment as one button', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = DetailApp(tester);
    await app.open();
    expect(
      tester.getSemantics(_key('outfitDetail.back')),
      matchesSemantics(label: 'Orqaga', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(_key('outfitDetail.rename')),
      matchesSemantics(label: 'Nomlash', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(_key('outfitDetail.delete')),
      matchesSemantics(label: 'O‘chirish', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    expect(
      tester.getSemantics(_key('outfitDetail.share')),
      matchesSemantics(label: 'Ulashish', isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
    );
    expect(tester.getSemantics(_key('outfitDetail.chip.occasion')), matchesSemantics(label: 'Ish'));
    expect(
      tester.getSemantics(_key('outfitDetail.chip.weather')),
      matchesSemantics(label: 'Ob-havo: 8 daraja, Bulutli'),
    );
    expect(tester.getSemantics(_key('outfitDetail.chip.score')), matchesSemantics(label: 'Moslik 86 foiz'));
    expect(
      tester.getSemantics(_key('outfitDetail.item.coat1')),
      matchesSemantics(
        label: 'Palto, Ustki kiyim, Kulrang',
        isButton: true,
        hasEnabledState: true,
        isEnabled: true,
        hasTapAction: true,
      ),
    );
    semantics.dispose();
  });

  /// No text on the page is split inside a word or cut by a line limit.
  void expectWhole(WidgetTester tester, String where) {
    for (final e in find.descendant(of: find.byType(OutfitDetailScreen), matching: find.byType(RichText)).evaluate()) {
      final p = e.renderObject! as RenderParagraph;
      final text = p.text.toPlainText();
      expect(p.didExceedMaxLines, isFalse, reason: '"$text" ($where): cut');
      expect(
        p.size.width,
        greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
        reason: '"$text" ($where): no word split',
      );
    }
  }

  for (final (w, h, top, bottom, scale) in [
    (390.0, 844.0, 47.0, 34.0, 1.0),
    (390.0, 844.0, 47.0, 34.0, 1.6),
    (320.0, 568.0, 20.0, 0.0, 1.0),
    (320.0, 568.0, 20.0, 0.0, 1.6),
  ]) {
    testWidgets('$w×$h at text $scale: nothing cut, every target 48 pt and inside, the save pill pinned', (
      tester,
    ) async {
      tester.view.physicalSize = Size(w * 3, h * 3);
      tester.view.devicePixelRatio = 3;
      tester.view.padding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.view.viewPadding = FakeViewPadding(top: top * 3, bottom: bottom * 3);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final app = DetailApp(tester);
      await app.open();
      expect(tester.takeException(), isNull);

      // The header: three 48 pt buttons in the top row, the title centred.
      for (final k in ['outfitDetail.back', 'outfitDetail.rename', 'outfitDetail.delete']) {
        final r = tester.getRect(_key(k));
        expect(r.size, const Size(48, 48), reason: k);
        expect(r.top, greaterThanOrEqualTo(top), reason: k);
        expect(r.left, greaterThanOrEqualTo(0), reason: k);
        expect(r.right, lessThanOrEqualTo(w), reason: k);
      }
      expect(tester.getRect(find.text('Obraz')).center.dx, moreOrLessEquals(w / 2, epsilon: 1));

      // The save pill: on screen without scrolling, above the home indicator.
      final save = tester.getRect(_key('outfitDetail.toggleSave'));
      expect(save.height, greaterThanOrEqualTo(48 - 0.01));
      expect(save.bottom, lessThanOrEqualTo(h - bottom + 0.5));
      expect(save.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5));
      expect(save.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));
      final share = tester.getRect(_key('outfitDetail.share'));
      expect(share.size, const Size(48, 48));
      expect(share.left, greaterThanOrEqualTo(save.right));
      expect(share.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));
      expect(share.bottom, lessThanOrEqualTo(h - bottom + 0.5));

      // Every chip and garment row inside the margins; each row a 48 pt
      // target, scrolled into view above the save pill.
      for (final k in ['outfitDetail.chip.occasion', 'outfitDetail.chip.weather', 'outfitDetail.chip.score']) {
        final r = tester.getRect(_key(k));
        expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: k);
        expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: k);
      }
      expectWhole(tester, 'top');
      for (final (id, _, _, _, _) in _garments) {
        final row = _key('outfitDetail.item.$id');
        await tester.ensureVisible(row);
        await tester.pump();
        final r = tester.getRect(row);
        expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: id);
        expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: id);
        expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: id);
        expectWhole(tester, id);
      }
      await tester.ensureVisible(find.textContaining('Bugun salqin'));
      await tester.pump();
      final why = tester.getRect(find.textContaining('Bugun salqin'));
      expect(
        why.bottom,
        lessThanOrEqualTo(tester.getRect(_key('outfitDetail.toggleSave')).top),
        reason: 'not under the pill',
      );
      expectWhole(tester, 'end');
      expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).glyph, LucideGlyph.bookmarkMinus);

      // While saving, the spinner takes the icon's place; the label stays whole.
      final gate = Gate();
      app.h.backend.gates[_path] = gate;
      await tester.tap(_key('outfitDetail.toggleSave'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.widget<LooklyPillButton>(_key('outfitDetail.toggleSave')).loading, isTrue);
      expectWhole(tester, 'saving');
      gate.open();
      await app.settle();

      // The rename sheet: whole, its buttons 48 pt and inside the screen.
      await app.tap(_key('outfitDetail.rename'));
      for (final t in find.descendant(of: find.byType(BottomSheet), matching: find.byType(RichText)).evaluate()) {
        final p = t.renderObject! as RenderParagraph;
        expect(p.didExceedMaxLines, isFalse, reason: '"${p.text.toPlainText()}" in the sheet: cut');
        expect(
          p.size.width,
          greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
          reason: '"${p.text.toPlainText()}" in the sheet: no word split',
        );
      }
      for (final k in ['outfitDetail.nameSave', 'outfitDetail.nameCancel']) {
        final r = tester.getRect(_key(k));
        expect(r.height, greaterThanOrEqualTo(48 - 0.01), reason: k);
        expect(r.bottom, lessThanOrEqualTo(h), reason: k);
      }
      expect(tester.takeException(), isNull);
    });
  }
}

bool _saveButton(Widget w) => w is LooklyPillButton && w.tapKey == const Key('outfitDetail.nameSave');
