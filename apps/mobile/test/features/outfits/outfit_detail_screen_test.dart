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
import 'package:atlas_mobile/core/widgets/outfit_composition.dart';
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

/// Four garments, one of each place:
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

  /// An action of the "…" menu.
  Future<void> choose(String action) async {
    await tap(_key('outfitDetail.more'));
    await tap(_key('outfitDetail.$action'));
  }

  /// Scrolls the page down until [f] is built (its list is lazy) and seen.
  Future<void> reveal(Finder f) async {
    if (f.evaluate().isEmpty) {
      await tester.scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).last);
    }
    await tester.ensureVisible(f);
    await tester.pump();
  }

  Future<void> tap(Finder f) async {
    await reveal(f);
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

  testWidgets('the canvas\'s parts: the outfit as one picture, its name, what it is for, why it fits, the clothes', (
    tester,
  ) async {
    final app = DetailApp(tester);
    await app.open();
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).glyph, LucideGlyph.chevronLeft);
    final save = tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave'));
    expect((save.glyph, save.label), (LucideGlyph.bookmarkFilled, 'Saqlanganlardan olish'));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).glyph, LucideGlyph.share);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.more')).glyph, LucideGlyph.ellipsis);

    final picture = tester.widget<OutfitComposition>(find.byType(OutfitComposition));
    expect(picture.pieces.map((p) => p.place), [
      OutfitPlace.outerwear,
      OutfitPlace.top,
      OutfitPlace.bottom,
      OutfitPlace.shoes,
    ]);
    expect(find.text('Juma kuni ofis'), findsOneWidget);
    expect(tester.widget<Text>(_key('outfitDetail.about')).data, 'Ish uchun, 8°, bulutli');
    for (final r in ['Ob-havoga mos', 'Ranglar uyg‘un', 'Ish uchun mos']) {
      expect(find.text(r), findsOneWidget, reason: r);
    }
    await app.reveal(_key('outfitDetail.item.shoes1'));
    expect(find.textContaining('Bugun salqin'), findsOneWidget);
    for (final name in ['Palto', 'Trikotaj', 'Klassik shim', 'Botinka']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    expect(find.descendant(of: _key('outfit.wearToday'), matching: find.text('Bugun kiydim')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('what is unknown is left out of the line under the name', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(occasion: null, score: null, weather: const {});
    await app.open();
    expect(_key('outfitDetail.about'), findsNothing);
  });

  testWidgets(
    'the "…" menu: like, dislike, rename and delete; a like is sent once, said, and shown when opened again',
    (tester) async {
      final app = DetailApp(tester);
      await app.open();
      app.h.backend.handlers['$_path/feedback'] = (r) => JsonReply(201, feedbackJson('o1', 'liked'));
      await app.tap(_key('outfitDetail.more'));
      for (final k in ['like', 'dislike', 'rename', 'delete']) {
        expect(_key('outfitDetail.$k'), findsOneWidget, reason: k);
        expect(tester.getSize(_key('outfitDetail.$k')).height, greaterThanOrEqualTo(48), reason: k);
      }
      expect(_key('outfitDetail.why.report'), findsNothing, reason: 'the engine wrote the explanation');
      final semantics = tester.ensureSemantics();
      expect(tester.getSemantics(_key('outfitDetail.like')), isSemantics(isSelected: false));
      await app.tap(_key('outfitDetail.like'));
      expect(jsonDecode(app.h.backend.to('$_path/feedback').single.bodyText), {'feedback': 'liked'});
      expect(find.byType(SnackBar), findsOneWidget);
      await app.tap(_key('outfitDetail.more'));
      expect(tester.getSemantics(_key('outfitDetail.like')), isSemantics(isSelected: true));
      expect(tester.getSemantics(_key('outfitDetail.dislike')), isSemantics(isSelected: false));
      semantics.dispose();
    },
  );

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

  testWidgets('no reasons and no explanation: no lines with a tick', (tester) async {
    final app = DetailApp(tester)..detail = () => outfitJson(reasons: const [], explanation: null);
    await app.open();
    expect(find.text('Botinka'), findsOneWidget);
    expect(_key('outfitDetail.why'), findsNothing);
    expect(_key('outfitDetail.reason.0'), findsNothing);
  });

  testWidgets('a garment opens its page; back reloads the outfit (it may have changed)', (tester) async {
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
    await app.choose('rename');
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

    await app.choose('rename');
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
    await app.choose('delete');
    final dialog = tester.widget<LooklyConfirmDialog>(find.byType(LooklyConfirmDialog));
    expect(dialog.title, 'Obrazni o‘chirasizmi?');
    expect(dialog.message, 'Kiyimlaringiz garderobda qoladi; faqat shu obraz o‘chadi.');
    expect(dialog.destructive, isTrue);
    await app.tap(find.text('Bekor qilish'));
    expect(find.byType(LooklyConfirmDialog), findsNothing);
    expect(app.h.backend.to(_path).where((r) => r.method == 'DELETE'), isEmpty);
    expect(find.byType(OutfitDetailScreen), findsOneWidget);

    await app.choose('delete');
    await app.tap(_key('outfitDetail.confirmDelete'));
    await tester.pump(const Duration(seconds: 1));
    await app.settle();
    expect(find.byType(OutfitDetailScreen), findsNothing);
    expect(app.h.backend.to(_path).where((r) => r.method == 'DELETE'), hasLength(1));
  });

  testWidgets('while a change is sent: the buttons are off, the bookmark spins, back waits', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    final gate = Gate();
    app.h.backend.gates[_path] = gate;
    await app.reveal(_key('outfitDetail.item.top1'));
    await tester.tap(_key('outfitDetail.toggleSave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave')).loading, isTrue);
    for (final k in ['outfitDetail.back', 'outfitDetail.more', 'outfitDetail.share']) {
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
    final save = tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave'));
    expect(save.loading, isFalse);
    expect(save.label, 'Saqlash');
    expect(save.glyph, LucideGlyph.bookmark);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).onPressed, isNotNull);
  });

  testWidgets('the menu spins while a rename or a delete is sent; nothing else can start', (tester) async {
    final app = DetailApp(tester);
    await app.open();
    final gate = Gate();
    app.h.backend.gates[_path] = gate;
    await app.choose('rename');
    await tester.enterText(_key('outfitDetail.nameField'), 'Dushanba');
    await tester.tap(_key('outfitDetail.nameSave'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.more')).loading, isTrue);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave')).onPressed, isNull);
    expect(tester.widget<LooklyPillButton>(_key('outfit.wearToday')).onPressed, isNull);
    // System back waits too.
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(OutfitDetailScreen), findsOneWidget);
    gate.open();
    await app.settle();
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.more')).loading, isFalse);

    final hold = Gate();
    app.h.backend.gates[_path] = hold;
    await app.choose('delete');
    await tester.tap(_key('outfitDetail.confirmDelete'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.more')).loading, isTrue);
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
    final button = _key('outfit.wearToday');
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
    final button = _key('outfit.wearToday');
    await app.tap(button);
    expect(find.text('Bu imkoniyat Premium obunada mavjud.'), findsOneWidget);
    expect(tester.widget<LooklyPillButton>(button).onPressed, isNull, reason: 'another tap would be refused too');
    expect(find.descendant(of: button, matching: find.text('Bugun kiydim')), findsOneWidget);
    expect(app.h.backend.to(P.calendarDay('2026-12-10')), hasLength(1));
  });

  testWidgets('already worn today: the page opens on "Bugun kiyildi"', (tester) async {
    final app = DetailApp(tester)..today = ('o1', true);
    await app.open();
    expect(find.descendant(of: _key('outfit.wearToday'), matching: find.text('Bugun kiyildi')), findsOneWidget);
    expect(app.calendarWrites, isEmpty);
  });

  testWidgets('"Bugun kiydim" on an outfit that is not saved saves it first; not saved, nothing goes on the calendar', (
    tester,
  ) async {
    var saved = false;
    final app = DetailApp(tester);
    app.detail = () => outfitJson(isSaved: saved);
    await app.open();
    final reply = app.h.backend.handlers[_path]!;
    app.h.backend.handlers[_path] = (r) => r.method == 'PATCH' ? JsonReply(500, errorBody('INTERNAL')) : reply(r);
    await app.tap(_key('outfit.wearToday'));
    expect(app.calendarWrites, isEmpty);
    saved = true;
    app.h.backend.handlers[_path] = reply;
    await app.tap(_key('outfit.wearToday'));
    expect(app.patches.last, {'isSaved': true});
    expect(app.calendarWrites, [
      [
        'PUT',
        {'outfitId': 'o1', 'worn': true},
      ],
    ]);
    expect(tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave')).glyph, LucideGlyph.bookmarkFilled);
  });

  testWidgets('a page that did not load: back works, the actions are not shown', (tester) async {
    final app = DetailApp(tester)..failGet = true;
    await app.open();
    expect(find.text('Qayta urinish'), findsOneWidget);
    expect(_key('outfitDetail.more'), findsNothing);
    expect(_key('outfit.wearToday'), findsNothing);
    expect(_key('outfitDetail.toggleSave'), findsNothing);
    await app.tap(_key('outfitDetail.back'));
    expect(find.byType(OutfitDetailScreen), findsNothing);
  });

  testWidgets('an outfit whose items were all deleted says so', (tester) async {
    final app = DetailApp(tester)
      ..detail = () {
        final j = outfitJson();
        ((j['outfit']! as Map)['items'] as List).clear();
        return j;
      };
    await app.open();
    await app.reveal(_key('outfitDetail.noItems'));
    expect(find.text('Bu obrazdagi kiyimlar garderobdan o‘chirilgan.'), findsOneWidget);
  });

  testWidgets('screen readers: a weather below zero is read with "minus"', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = DetailApp(tester)..detail = () => outfitJson(weather: weatherUsedJson(temperature: -4));
    await app.open();
    expect(find.text('Ish uchun, -4°, bulutli'), findsOne);
    expect(tester.getSemantics(_key('outfitDetail.about')).label, 'Ish uchun, minus 4 daraja, bulutli');
    semantics.dispose();
  });

  group('Ulashish', () {
    testWidgets('beside the bookmark; a tap shares the picture and the caption', (tester) async {
      final app = DetailApp(tester);
      final (picture, sheet) = app.fakeShare();
      await app.open();
      final share = tester.widget<RoundIconButton>(_key('outfitDetail.share'));
      expect(share.glyph, LucideGlyph.share);
      expect(share.label, 'Ulashish');
      final bookmark = tester.getRect(_key('outfitDetail.toggleSave'));
      final button = tester.getRect(_key('outfitDetail.share'));
      expect(button.center.dy, moreOrLessEquals(bookmark.center.dy, epsilon: 0.5), reason: 'one row');
      expect(button.left, greaterThanOrEqualTo(bookmark.right));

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
      for (final k in ['outfitDetail.more', 'outfitDetail.toggleSave']) {
        expect(tester.widget<RoundIconButton>(_key(k)).onPressed, isNull, reason: k);
      }
      expect(tester.widget<LooklyPillButton>(_key('outfit.wearToday')).onPressed, isNull);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.back')).onPressed, isNotNull);
      picture.hold!.complete();
      await app.settle();
      expect(sheet.shared, hasLength(1));
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.share')).loading, isFalse);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.more')).onPressed, isNotNull);
      expect(tester.widget<RoundIconButton>(_key('outfitDetail.toggleSave')).onPressed, isNotNull);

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

    testWidgets('an unsaved outfit shares too', (tester) async {
      final app = DetailApp(tester);
      final (_, sheet) = app.fakeShare();
      app.detail = () => outfitJson(isSaved: false);
      await app.open();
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

  testWidgets('screen readers: the buttons, the line under the name and each garment as one button', (tester) async {
    final semantics = tester.ensureSemantics();
    final app = DetailApp(tester);
    await app.open();
    for (final (key, label) in [
      ('outfitDetail.back', 'Orqaga'),
      ('outfitDetail.toggleSave', 'Saqlanganlardan olish'),
      ('outfitDetail.share', 'Ulashish'),
      ('outfitDetail.more', 'Yana'),
      ('outfitDetail.item.coat1', 'Palto'),
    ]) {
      if (key.contains('item')) await app.reveal(_key(key));
      expect(
        tester.getSemantics(_key(key)),
        matchesSemantics(label: label, isButton: true, hasEnabledState: true, isEnabled: true, hasTapAction: true),
        reason: key,
      );
    }
    expect(tester.getSemantics(_key('outfitDetail.about')).label, 'Ish uchun, 8 daraja, bulutli');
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
    testWidgets('$w×$h at text $scale: nothing cut, every target 48 pt and inside, the button pinned', (tester) async {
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

      // The header: four 48 pt buttons in the top row.
      for (final k in ['back', 'toggleSave', 'share', 'more']) {
        final r = tester.getRect(_key('outfitDetail.$k'));
        expect(r.size, const Size(48, 48), reason: k);
        expect(r.top, greaterThanOrEqualTo(top), reason: k);
        expect(r.left, greaterThanOrEqualTo(0), reason: k);
        expect(r.right, lessThanOrEqualTo(w), reason: k);
      }

      // "Bugun kiydim": on screen without scrolling, above the home indicator.
      final wear = tester.getRect(_key('outfit.wearToday'));
      expect(wear.height, greaterThanOrEqualTo(48 - 0.01));
      expect(wear.bottom, lessThanOrEqualTo(h - bottom + 0.5));
      expect(wear.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5));
      expect(wear.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5));

      expectWhole(tester, 'top');
      // The lines why it fits and every garment: inside the margins and,
      // scrolled to, above the button.
      for (final k in ['why', for (final (id, _, _, _, _) in _garments) 'item.$id']) {
        final f = _key('outfitDetail.$k');
        await tester.scrollUntilVisible(f, 100, scrollable: find.byType(Scrollable).last);
        await tester.ensureVisible(f);
        await tester.pump();
        final r = tester.getRect(f);
        expect(r.left, greaterThanOrEqualTo(AtlasSpacing.screen - 0.5), reason: k);
        expect(r.right, lessThanOrEqualTo(w - AtlasSpacing.screen + 0.5), reason: k);
        expect(r.bottom, lessThanOrEqualTo(wear.top + 0.5), reason: '$k: not under the button');
        if (k != 'why') expect(r.height, greaterThanOrEqualTo(48), reason: k);
        expectWhole(tester, k);
      }

      // The rename sheet: whole, its buttons 48 pt and inside the screen.
      await app.choose('rename');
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
