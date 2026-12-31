import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/app/home/providers.dart';
import 'package:atlas_mobile/app/reminder/reminder_controller.dart';
import 'package:atlas_mobile/app/router.dart';
import 'package:atlas_mobile/core/app_policy/app_policy.dart';
import 'package:atlas_mobile/core/app_policy/providers.dart';
import 'package:atlas_mobile/core/contact_code/contact_channel.dart';
import 'package:atlas_mobile/core/design/theme_preference.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/links/link_launcher.dart';
import 'package:atlas_mobile/core/navigation/routes.dart';
import 'package:atlas_mobile/core/subscription/providers.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/features/buying/providers.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:atlas_mobile/features/premium/providers.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../features/buying/buying_fixtures.dart' hide summaryJson;
import '../features/outfits/outfit_fixtures.dart';
import '../features/profile/profile_fixtures.dart';
import '../features/stylist/stylist_fixtures.dart';
import '../features/wardrobe/wardrobe_fixtures.dart';
import 'app_fonts.dart';
import 'fake_http.dart';
import 'fake_session.dart';
import 'premium_fixtures.dart';
import 'sign_in_app.dart' show phoneCodeJson, supportPath, telegramStartJson, versionJson, versionPath;

/// The fixed moment of every screen picture: 2026-10-05 10:00 UTC (15:00 in
/// Tashkent), the day the fixtures were made. The screens show times in the
/// test machine's own zone (`toLocal`), so the pictures are made in UTC
/// ([requireUtc]).
final screensNow = DateTime.utc(2026, 10, 5, 10);

/// The golden pictures show local times (a message's hour, "oktabridan
/// beri"), and Dart reads the zone from the machine once, at start: they hold
/// only where the machine runs in UTC, as the CI runners and these cloud
/// machines do. Elsewhere run them with `TZ=UTC flutter test test/goldens`.
void requireUtc() {
  if (screensNow.toLocal().timeZoneOffset != Duration.zero) {
    fail('the golden pictures are made in UTC; run with TZ=UTC (this machine is ${screensNow.toLocal().timeZoneName})');
  }
}

/// The wardrobe of the pictures: (id, category, subcategory, colours).
const screensWardrobe = [
  ('top1', 'shirt', 'tshirt', ['white']),
  ('bottom1', 'pants', 'jeans', ['navy']),
  ('shoes1', 'shoes', 'sneakers', ['white']),
  ('coat1', 'outerwear', 'jacket', ['beige']),
  ('dress1', 'dress', null, ['burgundy']),
  ('bag1', 'accessory', 'bag', ['brown']),
];

enum _Shape { top, pants, shoes, coat, dress, bag }

_Shape _shapeOf(String id) => switch (id) {
  'bottom1' || 'w-jeans' => _Shape.pants,
  'shoes1' || 'w-shoes' => _Shape.shoes,
  'coat1' || 'w-coat' => _Shape.coat,
  'dress1' => _Shape.dress,
  'bag1' => _Shape.bag,
  _ => _Shape.top,
};

/// A flat drawing of a garment on the studio backdrop, as a PNG (no photo
/// files, no network): the same bytes on every run.
Future<Uint8List> _garmentPng(_Shape shape) async {
  const w = 240.0, h = 320.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..drawRect(const Rect.fromLTWH(0, 0, w, h), Paint()..color = AtlasColors.cutout);
  final (color, path) = switch (shape) {
    _Shape.top => (
      const Color(0xFFE9E4DA),
      Path()
        ..moveTo(70, 70)
        ..lineTo(100, 55)
        ..lineTo(140, 55)
        ..lineTo(170, 70)
        ..lineTo(205, 120)
        ..lineTo(180, 140)
        ..lineTo(165, 120)
        ..lineTo(165, 260)
        ..lineTo(75, 260)
        ..lineTo(75, 120)
        ..lineTo(60, 140)
        ..lineTo(35, 120)
        ..close(),
    ),
    _Shape.pants => (
      const Color(0xFF2B3A5C),
      Path()
        ..moveTo(80, 40)
        ..lineTo(160, 40)
        ..lineTo(175, 290)
        ..lineTo(130, 290)
        ..lineTo(120, 120)
        ..lineTo(110, 290)
        ..lineTo(65, 290)
        ..close(),
    ),
    _Shape.shoes => (
      const Color(0xFFDADCE0),
      Path()
        ..moveTo(40, 200)
        ..lineTo(110, 170)
        ..lineTo(140, 200)
        ..lineTo(200, 215)
        ..quadraticBezierTo(210, 245, 190, 250)
        ..lineTo(45, 250)
        ..close(),
    ),
    _Shape.coat => (
      const Color(0xFFC9B48F),
      Path()
        ..moveTo(65, 50)
        ..lineTo(175, 50)
        ..lineTo(215, 130)
        ..lineTo(190, 145)
        ..lineTo(180, 280)
        ..lineTo(60, 280)
        ..lineTo(50, 145)
        ..lineTo(25, 130)
        ..close(),
    ),
    _Shape.dress => (
      const Color(0xFF7F1D2D),
      Path()
        ..moveTo(95, 40)
        ..lineTo(145, 40)
        ..lineTo(150, 120)
        ..lineTo(195, 290)
        ..lineTo(45, 290)
        ..lineTo(90, 120)
        ..close(),
    ),
    _Shape.bag => (
      const Color(0xFF6B4226),
      Path()..addRRect(RRect.fromLTRBR(55, 130, 185, 250, const Radius.circular(16))),
    ),
  };
  canvas.drawPath(path, Paint()..color = color);
  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

/// The clothes of the pictures' outfit: (id, category, role, subcategory).
const _dressed = [
  ('top1', 'shirt', 'top', 'tshirt'),
  ('coat1', 'outerwear', 'outerwear', 'jacket'),
  ('bottom1', 'pants', 'bottom', 'jeans'),
  ('shoes1', 'shoes', 'shoes', 'sneakers'),
];

/// Today's outfits: the first with a coat over it.
Map<String, Object?> _todayJson() {
  Map<String, Object?> dressed(Map<String, Object?> candidate) => {
    ...candidate,
    'items': [
      for (final (i, (id, category, role, sub)) in _dressed.indexed)
        {
          ...((candidate['items']! as List)[i] as Map<String, Object?>),
          'role': role,
          'layeringRole': role == 'shoes' ? 'footwear' : role,
          'category': category,
          'subcategory': sub,
          'id': id,
        },
    ],
  };
  const ids = ['top1', 'coat1', 'bottom1', 'shoes1'];
  return generateJson(
    occasion: 'casual',
    weatherUsed: weatherUsedJson(),
    outfits: [
      dressed(candidateJson('t1', itemIds: ids, explanation: 'Ertalab salqin, shuning uchun futbolka ustidan kurtka.')),
      candidateJson('t2'),
    ],
  );
}

/// The saved outfit "Ofis kuni", of the same clothes.
Map<String, Object?> _outfitJson() {
  final body = detailJson('o1', name: 'Ofis kuni', byStylist: true);
  final outfit = body['outfit']! as Map<String, Object?>;
  final first = (outfit['items']! as List).first as Map<String, Object?>;
  return {
    'outfit': {
      ...outfit,
      'reasons': ['Salqin havoga kurtka bilan mos'],
      'explanation': 'Oq va bej to‘q ko‘k bilan uyg‘un',
      'items': [
        for (final (id, category, role, sub) in _dressed)
          {
            ...first,
            'id': 'oi-$id',
            'role': role,
            'wardrobeItemId': id,
            'item': {
              ...(first['item']! as Map<String, Object?>),
              'id': id,
              'category': category,
              'subcategory': sub,
              'images': [imageObject(id)],
            },
          },
      ],
    },
  };
}

/// The whole app on a fake backend (the golden pictures, the large-text
/// layouts) with a full wardrobe, saved outfits, a
/// conversation, a calendar and a known colour profile, at a fixed time, in
/// a fixed look and text size: the main screens as a user sees them.
class ScreensApp {
  ScreensApp(this.tester, {required this.size, required this.textScale, required this.brightness, this.pixelRatio = 1});

  final WidgetTester tester;
  final Size size;
  final double textScale;
  final Brightness brightness;

  /// Physical pixels per logical pixel (1 for the golden pictures).
  final double pixelRatio;

  late final SessionHarness h;
  late final ProviderContainer container;

  /// [showIntro]: a first launch (the intro slides); [emptyOutfits]: no
  /// outfits yet.
  /// [language] is the app's language, chosen already; null leaves it
  /// unchosen, so the first-launch language screen comes first, proposing
  /// the phone's ([deviceLocale]).
  Future<void> start({
    bool signedIn = true,
    bool showIntro = false,
    bool emptyOutfits = false,
    AppLanguage? language = AppLanguage.uz,
    Locale deviceLocale = const Locale('uz'),
  }) async {
    await loadAppFonts();
    tester.view.physicalSize = size * pixelRatio;
    tester.view.devicePixelRatio = pixelRatio;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    tester.platformDispatcher.platformBrightnessTestValue = brightness;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    h = SessionHarness(stored: signedIn ? pair(1, name: 'Aziza') : null);
    // The location was allowed before: the weather is known.
    h.locator.current = LocationAccess.granted;
    final b = h.backend;
    b.handlers[P.wardrobe] = (r) => JsonReply(200, {
      'items': [
        for (final (id, category, sub, colors) in screensWardrobe)
          if ((r.uri.queryParameters['category'] ?? category) == category) _item(id, category, sub, colors),
      ],
      'nextCursor': null,
    });
    for (final (id, category, sub, colors) in screensWardrobe) {
      b.handlers['${P.wardrobe}/$id'] = (_) => JsonReply(200, {'item': _item(id, category, sub, colors)});
    }
    b.script(P.weather, [JsonReply(200, weatherJson())]);
    b.script(P.generate, [JsonReply(200, _todayJson())]);
    b.handlers[P.outfits] = (_) => JsonReply(
      200,
      listJson([
        if (!emptyOutfits) ...[
          summaryJson('o1', name: 'Ofis kuni', occasion: 'work', weatherSnapshot: weatherUsedJson()),
          summaryJson(
            'o2',
            name: 'Dam olish',
            occasion: 'casual',
            items: const [('top1', 'top'), ('bottom1', 'bottom')],
          ),
        ],
      ]),
    );
    b.handlers['${P.outfits}/o1'] = (_) => JsonReply(200, _outfitJson());
    b.handlers[P.calendar] = (_) => JsonReply(
      200,
      calendarJson([
        calendarDayJson('2026-10-05', summaryJson('o1', name: 'Ofis kuni')),
        calendarDayJson('2026-10-07', summaryJson('o2', name: 'Dam olish')),
      ]),
    );
    b.handlers[P.conversations] = (_) => JsonReply(200, conversationsJson(['c1']));
    b.handlers['${P.conversations}/c1'] = (_) => JsonReply(
      200,
      conversationJson(
        'c1',
        [
          ('user', 'Bugun ishga nima kiyay? Havo salqin.'),
          ('assistant', 'Oq futbolka, to‘q ko‘k jinsi va oq krossovka mos keladi. Ustidan bej kurtka kiying.'),
        ],
        shown: {
          1: (
            [
              stylistItemJson('w-tee'),
              stylistItemJson('w-coat', category: 'outerwear', subcategory: 'jacket', colors: const ['beige']),
              stylistItemJson('w-jeans', category: 'pants', subcategory: 'jeans', colors: const ['navy']),
              stylistItemJson('w-shoes', category: 'shoes', subcategory: 'sneakers'),
            ],
            answerOutfitJson(canSave: true),
          ),
        },
      ),
    );
    b.handlers[P.profile] = (_) => JsonReply(200, profileJson(phone: '+998901234567'));
    b.handlers[P.colorProfile] = (_) => JsonReply(200, analysedJson());

    // Every picture the screens ask for: the garment drawings.
    final pngs = <_Shape, Uint8List>{};
    await tester.runAsync(() async {
      for (final s in _Shape.values) {
        pngs[s] = await _garmentPng(s);
      }
    });
    final ids = [for (final g in screensWardrobe) g.$1, 'w-tee', 'w-coat', 'w-jeans', 'w-shoes'];
    for (final id in ids) {
      final png = pngs[_shapeOf(id)]!;
      for (final path in [
        '/api/v1/media/users/u1/${id}_thumb.webp',
        '/api/v1/media/users/u1/${id}_display.webp',
        '/api/v1/media/users/u1/$id.webp',
        '/$id.webp',
        '/$id-t.webp',
      ]) {
        b.handlers[path] = (_) => BytesReply(200, png, contentType: 'image/png');
      }
    }

    container = ProviderContainer(
      overrides: [
        ...appOverrides(h, colorProfile: true, showIntro: showIntro, language: language, deviceLocale: deviceLocale),
        homeClockProvider.overrideWithValue(() => screensNow),
        calendarClockProvider.overrideWithValue(() => screensNow),
        outfitPickClockProvider.overrideWithValue(() => screensNow),
        reminderClockProvider.overrideWithValue(() => screensNow),
        weatherClockProvider.overrideWithValue(() => screensNow),
        premiumClockProvider.overrideWithValue(() => screensNow),
        buyingClockProvider.overrideWithValue(() => screensNow),
        linkLauncherProvider.overrideWithValue((_) async => true),
      ],
    );
    addTearDown(container.dispose);
    unawaited(h.session.restore());
    await tester.pumpWidget(UncontrolledProviderScope(container: container, child: const AtlasApp()));
    await settle();
  }

  /// The owner's payments switch on (B11): Premium as [subscription] (by
  /// default the free user with the trial still unused), read again now.
  Future<void> enablePayments([Map<String, Object?>? subscription]) async {
    h.backend.script(P.subscription, [JsonReply(200, subscription ?? subscriptionJson(payments: true))]);
    unawaited(container.read(subscriptionProvider.notifier).refresh());
    await settle();
  }

  /// "Olishga arziydimi?" switched on (BA2), with the approved start
  /// screen's two checks and [check] as the one opened.
  Future<void> openBuying(String location, {Map<String, Object?>? check}) async {
    h.backend.checks(list: checksReply(recentJson()));
    if (check != null) h.backend.check([checkReply(check)]);
    container
        .read(featureSwitchesProvider.notifier)
        .apply(const AppFeatures(emailSignIn: true, colorProfile: true, buyingAdvisor: true));
    await go(location);
  }

  /// The "+" button's sheet while the buying check is on.
  Future<void> openAddSheet() async {
    await openBuying(AtlasRoutes.home);
    await tap(find.byKey(const Key('shell.addItem')));
  }

  /// Ends the app: a screen that reads again later (a check being analysed)
  /// leaves no timer behind.
  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    container.dispose();
    // What closing a screen sends (a check that is not kept) is answered.
    await settle();
  }

  /// Opens [location] and waits until it is drawn.
  Future<void> go(String location) async {
    container.read(routerProvider).go(location);
    await settle();
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  /// The first sign-in step of [channel], with both ways to sign in on.
  Future<void> openSignIn(ContactChannel channel) {
    container.read(featureSwitchesProvider.notifier).apply(const AppFeatures(smsSignIn: true, emailSignIn: true));
    return go(switch (channel) {
      ContactChannel.phone => AtlasRoutes.phoneSignIn,
      ContactChannel.email => AtlasRoutes.emailSignIn,
    });
  }

  /// The first sign-in screen during a store review, down at its last line.
  Future<void> openDemoEntry() async {
    container
        .read(featureSwitchesProvider.notifier)
        .apply(const AppFeatures(smsSignIn: true, emailSignIn: true, demoSignIn: true));
    await go(AtlasRoutes.phoneSignIn);
    await tester.ensureVisible(find.byKey(const Key('demo.open')));
    await settle();
  }

  /// The store reviewers' sign-in.
  Future<void> openDemoSignIn() async {
    await openDemoEntry();
    await _press('demo.open');
  }

  /// The code step of the e-mail sign-in, a code on its way.
  Future<void> openEmailCode() async {
    await openSignIn(ContactChannel.email);
    h.backend.script(P.emailCode, [JsonReply(200, emailCodeJson('aziza@example.com'))]);
    await tester.enterText(find.byKey(const Key('email.address')), 'aziza@example.com');
    await tap(find.byKey(const Key('email.submit')));
  }

  /// The first sign-in screen with "Telegram orqali kirish" (TG2): the
  /// number, the address while SMS is off, or Telegram alone.
  Future<void> openTelegramEntry({bool smsOn = true, bool emailOn = true}) async {
    // Off the screen of a way that goes off, which would say so.
    container
        .read(featureSwitchesProvider.notifier)
        .apply(const AppFeatures(smsSignIn: true, emailSignIn: true, telegramSignIn: true));
    await go(AtlasRoutes.telegramSignIn);
    container
        .read(featureSwitchesProvider.notifier)
        .apply(AppFeatures(smsSignIn: smsOn, emailSignIn: emailOn, telegramSignIn: true));
    return go(
      smsOn
          ? AtlasRoutes.phoneSignIn
          : emailOn
          ? AtlasRoutes.emailSignIn
          : AtlasRoutes.telegramSignIn,
    );
  }

  /// The code step of a sign-in through Telegram.
  Future<void> openTelegramCode({bool smsOn = true, bool emailOn = true}) async {
    await openTelegramEntry(smsOn: smsOn, emailOn: emailOn);
    h.backend.script(P.telegramStart, [JsonReply(200, telegramStartJson())]);
    await _press('telegram.start');
  }

  /// The code step answered with the refusal [code].
  Future<void> openTelegramRefused(String code, {String error = 'Xato', bool smsOn = true, bool emailOn = true}) async {
    await openTelegramCode(smsOn: smsOn, emailOn: emailOn);
    h.backend.script(P.telegramVerify, [
      JsonReply(code == 'PHONE_CODE_INVALID' ? 400 : 409, errorBody(code, error: error)),
    ]);
    await tester.enterText(find.byKey(const Key('code.field')), '482913');
    await settle();
  }

  /// The SMS code of its one-time proof.
  Future<void> openTelegramSmsCode() async {
    await openTelegramRefused('TELEGRAM_PROOF_REQUIRED');
    h.backend.script(P.telegramSmsCode, [JsonReply(200, phoneCodeJson())]);
    await _press('telegram.smsCode');
  }

  Future<void> _press(String key) async {
    await tester.ensureVisible(find.byKey(Key(key)));
    await tester.pump();
    await tap(find.byKey(Key(key)));
  }

  /// "Kirish usullari" of an account with both a number and an address,
  /// which can be changed; not [confirmed]: without a number, the address
  /// waiting for its first code.
  Future<void> openSignInMethods({bool confirmed = true}) async {
    accountContacts(phone: confirmed ? '+998901234567' : null, confirmed: confirmed);
    await go(AtlasRoutes.profileSignInMethods);
  }

  /// The first step of confirming the address of an account with a number,
  /// which says that the number goes.
  Future<void> openEmailConfirm() async {
    accountContacts(phone: '+998901234567', confirmed: false);
    await go(AtlasRoutes.profile); // reads the profile
    await go(AtlasRoutes.profileEmailConfirm);
  }

  /// "Bu siz ekaningizni tasdiqlang" (AP) with what the server has in [proof].
  Future<void> openMethodProof(Map<String, Object?> proof) async {
    accountContacts(phone: '+998901234567', confirmed: true);
    h.backend.handlers[supportPath] = (_) =>
        JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
    h.backend.handlers[P.methodProof] = (_) => JsonReply(200, proof);
    h.backend.handlers[P.methodProofCode] = (_) => JsonReply(200, methodProofCodeJson('phone', '+998901234567'));
    await go(AtlasRoutes.profileMethodProof);
  }

  /// Its code step, by SMS.
  Future<void> openMethodProofCode() async {
    await openMethodProof(methodProofJson(phone: '+998901234567', email: 'aziza@example.com'));
    await _press('methodProof.phone');
  }

  /// "Boshqa qurilmalardan chiqilsinmi?"; [answered], how it went.
  Future<void> openSignOutOthers({bool answered = false, bool failed = false}) async {
    await openSignInMethods();
    h.backend.handlers[P.signOutOthers] = (_) =>
        failed ? JsonReply(500, errorBody('INTERNAL')) : JsonReply(200, {'ok': true});
    await tester.scrollUntilVisible(
      find.byKey(const Key('signOutOthers')),
      200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).last,
    );
    await _press('signOutOthers');
    if (answered) await _press('signOutOthers.confirm');
  }

  void accountContacts({required String? phone, required bool confirmed}) {
    h.backend.handlers[P.profile] = (_) =>
        JsonReply(200, profileJson(email: 'aziza@example.com', emailVerified: confirmed, phone: phone));
    container.read(featureSwitchesProvider.notifier).apply(const AppFeatures(smsSignIn: true, emailSignIn: true));
  }

  /// Profile's "Telegram" (TG3) as the server has it in [account].
  Future<void> openTelegram(Map<String, Object?> account, {bool on = true, String at = AtlasRoutes.profileTelegram}) {
    h.backend.handlers[P.profileTelegram] = (_) => JsonReply(200, account);
    container
        .read(featureSwitchesProvider.notifier)
        .apply(AppFeatures(colorProfile: true, telegramSignIn: true, telegramNotifications: on));
    return go(at);
  }

  /// Linking one: the code step, answered with the refusal [code].
  Future<void> openTelegramLinking([String? code]) async {
    await openTelegram(profileTelegramJson());
    h.backend.script(P.telegramLink, [JsonReply(200, telegramLinkStartJson())]);
    // At large text the button is below what the list has built.
    await tester.scrollUntilVisible(
      find.byKey(const Key('telegram.link')),
      200,
      scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).last,
    );
    await _press('telegram.link');
    if (code == null) return;
    h.backend.script(P.telegramLinkVerify, [JsonReply(400, errorBody(code))]);
    await tester.enterText(find.byKey(const Key('code.field')), '482913');
    await settle();
  }

  /// "Telegram uzilsinmi?".
  Future<void> openTelegramUnlink() async {
    await openTelegram(profileTelegramJson(settings: telegramNoticesJson()));
    await _press('telegram.unlink');
  }

  /// The closed sign-in: the owner switched both ways off.
  Future<void> closeSignIn() async {
    h.backend.handlers[supportPath] = (_) =>
        JsonReply(200, {'email': 'support@lookly.uz', 'telegram': 'lookly_uz', 'faqUrl': null});
    h.backend.handlers[versionPath] = (_) => JsonReply(200, versionJson(smsOn: false, emailOn: false));
    container.read(featureSwitchesProvider.notifier).apply(const AppFeatures());
    await go(AtlasRoutes.signInClosed);
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
    await tester.pump(const Duration(seconds: 1));
    await settle();
  }

  /// Lets requests answer, pictures decode and transitions end: a few frames,
  /// then until no picture is still loading or decoding (and fails rather
  /// than drawing a screen with a picture missing).
  Future<void> settle() async {
    Future<void> frame() async {
      await tester.pump(const Duration(milliseconds: 40));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 4)));
    }

    for (var i = 0; i < 25; i++) {
      await frame();
    }
    for (var i = 0; _picturesLoading; i++) {
      if (i == 500) fail('pictures still loading after ${i * 40} ms of frames');
      await frame();
    }
    await tester.pump();
  }

  // A picture in the cache still loading or decoding, or an image on screen
  // still without its first frame (a failed one shows its error builder
  // instead, with no image box).
  bool get _picturesLoading =>
      PaintingBinding.instance.imageCache.pendingImageCount > 0 ||
      tester.allRenderObjects.whereType<RenderImage>().any((r) => r.image == null);

  ThemePreference get preference => container.read(themePreferenceProvider);
}

Map<String, Object?> _item(String id, String category, String? sub, List<String> colors) => {
  ...itemJson(id, category: category),
  'subcategory': sub,
  'colors': colors,
};
