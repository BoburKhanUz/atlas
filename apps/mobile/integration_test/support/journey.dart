import 'dart:convert';
import 'dart:io' show ContentType, HttpClient, Platform;
import 'dart:typed_data';

import 'package:atlas_mobile/app/app.dart';
import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/media/image_preparer.dart';
import 'package:atlas_mobile/core/media/photo_picker.dart';
import 'package:atlas_mobile/core/media/providers.dart';
import 'package:atlas_mobile/core/network/connectivity.dart';
import 'package:atlas_mobile/core/network/providers.dart';
import 'package:atlas_mobile/core/session/token_store.dart';
import 'package:atlas_mobile/core/weather/data/device_locator.dart';
import 'package:atlas_mobile/core/weather/data/location.dart';
import 'package:atlas_mobile/core/weather/providers.dart';
import 'package:atlas_mobile/core/widgets/lookly_tab_bar.dart';
import 'package:atlas_mobile/features/wardrobe/data/background_remover.dart';
import 'package:atlas_mobile/features/wardrobe/providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'garments.dart';

/// Widgets whose string key matches [pattern] (keys that carry a server id).
Finder keyed(RegExp pattern) => find.byWidgetPredicate(
  (w) => switch (w.key) {
    ValueKey<String>(:final value) => pattern.hasMatch(value),
    _ => false,
  },
);

/// The account [waitForResponsiveServer] signs up to measure sign-ins.
Credentials? _warmUp;

/// Waits until the journey server answers its health check quickly five
/// times in a row, then signs in quickly twice in a row, for at most three
/// minutes in all. On CI's macOS runner the Mac stays saturated for a while
/// after the app's Xcode build and launch: the first journey's sign-up or
/// sign-in then ran past the app's 12 s timeout although the server was
/// healthy. A health check costs the server almost nothing, so it passes
/// while the Mac is still busy; a sign-in checks a password as a sign-up
/// hashes one, and is what the first journey waits on. The warm-up account
/// is signed up once (sign-ups are limited per hour) and signed in until two
/// sign-ins in a row take under 2 s (a successful sign-in is not counted
/// against its limit). Prints how long it waited.
Future<void> waitForResponsiveServer() async {
  final health = AtlasEnvironmentConfig.fromEnvironment().apiBaseUrl.resolve('/api/health');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  final end = DateTime.now().add(const Duration(minutes: 3));
  final waited = Stopwatch()..start();
  var quick = 0;
  var attempts = 0;
  try {
    while (quick < 5) {
      if (DateTime.now().isAfter(end)) {
        fail('the journey server at $health did not answer quickly within 3 minutes');
      }
      attempts++;
      final watch = Stopwatch()..start();
      try {
        final response = await (await client.getUrl(health)).close().timeout(const Duration(seconds: 5));
        await response.drain<void>();
        quick = response.statusCode == 200 && watch.elapsedMilliseconds < 300 ? quick + 1 : 0;
      } on Exception {
        quick = 0;
      }
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    // ignore: avoid_print
    print('journey server responsive after ${waited.elapsed.inSeconds} s ($attempts health checks)');
    final journeyServer = _JourneyServer(client, health.resolve('/'), end);
    _warmUp = await journeyServer.signUpWarmUp();
    final signIns = await journeyServer.quickSignIns(_warmUp!);
    // ignore: avoid_print
    print('journey server signs in quickly after ${waited.elapsed.inSeconds} s ($signIns sign-ins)');
  } finally {
    client.close(force: true);
  }
}

/// Signs the warm-up account in until two sign-ins in a row take under
/// 2 s, for at most two minutes, right before a journey's own sign-up or
/// sign-in. The Mac can saturate again after [waitForResponsiveServer]:
/// once the app was pumped, its first requests took 3 to 5 s and its
/// sign-up ran past the 12 s timeout (load average 410 on the runner). The
/// app's request is still the one the journey checks, under the same
/// timeout; this only waits until the Mac can answer one in time.
Future<void> waitForQuickSignIn() async {
  final warmUp = _warmUp;
  if (warmUp == null) fail('waitForResponsiveServer did not run before the journeys');
  final base = AtlasEnvironmentConfig.fromEnvironment().apiBaseUrl.resolve('/');
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  final waited = Stopwatch()..start();
  try {
    final signIns = await _JourneyServer(
      client,
      base,
      DateTime.now().add(const Duration(minutes: 2)),
    ).quickSignIns(warmUp);
    if (signIns > 2) {
      // ignore: avoid_print
      print('journey server signs in quickly again after ${waited.elapsed.inSeconds} s ($signIns sign-ins)');
    }
  } finally {
    client.close(force: true);
  }
}

/// The journey server, called directly (not through the app) to measure
/// how quickly it answers, failing once [end] has passed.
class _JourneyServer {
  _JourneyServer(this.client, this.base, this.end);

  final HttpClient client;
  final Uri base;
  final DateTime end;

  Future<(int, Map<String, dynamic>?, int)> _call(String method, String path, [Map<String, Object?>? body]) async {
    final watch = Stopwatch()..start();
    final request = await client.openUrl(method, base.resolve(path));
    request.headers.set('X-Atlas-Client', 'mobile');
    if (body != null) {
      request.headers.contentType = ContentType.json;
      request.write(jsonEncode(body));
    }
    final response = await request.close().timeout(const Duration(seconds: 20));
    final text = await response.transform(utf8.decoder).join();
    final json = text.isEmpty ? null : jsonDecode(text);
    return (response.statusCode, json is Map<String, dynamic> ? json : null, watch.elapsedMilliseconds);
  }

  void _giveUp(String what) {
    if (DateTime.now().isAfter(end)) fail('the journey server did not $what in time');
  }

  /// Signs up a fresh warm-up account and returns its sign-in.
  Future<Credentials> signUpWarmUp() async {
    final fresh = Credentials.fresh();
    final warmUp = Credentials('warmup-${fresh.email}', fresh.password);
    int? signUp;
    while (signUp != 201 && signUp != 409) {
      _giveUp('sign up the warm-up account');
      if (signUp != null) fail('the warm-up sign-up answered $signUp');
      try {
        final (_, legal, _) = await _call('GET', '/api/v1/legal');
        final (status, _, _) = await _call('POST', '/api/v1/auth/register', {
          'email': warmUp.email,
          'password': warmUp.password,
          'acceptedLegalVersion': legal?['version'],
          'ageConfirmed': true,
          'birthDate': '1990-05-17',
        });
        // 409: an earlier attempt that timed out here was stored after all.
        signUp = status;
      } on Exception {
        await Future<void>.delayed(const Duration(seconds: 2));
      }
    }
    return warmUp;
  }

  /// Signs [warmUp] in until two sign-ins in a row take under 2 s.
  /// Returns how many sign-ins it took.
  Future<int> quickSignIns(Credentials warmUp) async {
    var quick = 0;
    var signIns = 0;
    while (quick < 2) {
      _giveUp('sign in quickly');
      signIns++;
      int? status;
      var took = 0;
      try {
        (status, _, took) = await _call('POST', '/api/v1/auth/login', {
          'email': warmUp.email,
          'password': warmUp.password,
        });
      } on Exception {
        status = null;
      }
      if (status != null && status != 200) fail('the warm-up sign-in answered $status');
      quick = status == 200 && took < 2000 ? quick + 1 : 0;
      await Future<void>.delayed(const Duration(seconds: 1));
    }
    return signIns;
  }
}

/// One journey's app: the app as shipped, pointed at the journey server
/// (`--dart-define=ATLAS_API_BASE_URL=...`, development), with the three
/// stand-ins of docs/plan/M6.md: the photo picker, the device location and
/// background removal.
class JourneyApp {
  JourneyApp(this.tester);

  final WidgetTester tester;
  final picker = JourneyPicker();

  /// Starts the app as after a fresh install: nothing stored on the device.
  Future<void> start() async {
    await PlatformSecureKeyValueStore().deleteAll();
    if (Platform.isLinux) {
      // The desktop window is wide; lay the app out as on a phone.
      tester.view.physicalSize = const Size(393 * 3, 852 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
    }
    final config = AtlasEnvironmentConfig.fromEnvironment();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          environmentConfigProvider.overrideWithValue(config),
          photoPickerProvider.overrideWithValue(picker),
          deviceLocatorProvider.overrideWithValue(const TashkentLocator()),
          backgroundRemoverProvider.overrideWithValue(const PlatformBackgroundRemover(supported: false)),
          // A desktop build (local development only) has no NetworkManager
          // to ask and no platform JPEG encoder; phones keep the real plugins.
          if (Platform.isLinux) ...[
            deviceNetworkProvider.overrideWithValue(const DesktopNetwork()),
            imagePreparerProvider.overrideWithValue(const ImagePreparer(DesktopCompressor())),
          ],
        ],
        child: const AtlasApp(),
      ),
    );
  }

  /// Pumps frames until [finder] finds a widget, failing after [timeout]
  /// (the app polls and animates, so it never settles).
  Future<void> waitFor(Finder finder, {Duration timeout = const Duration(seconds: 30)}) async {
    final end = DateTime.now().add(timeout);
    while (finder.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) {
        fail('not shown within ${timeout.inSeconds} s: ${finder.describeMatch(Plurality.zero)}\n${screenText()}');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// What the screen says, for a failure message: the texts on screen and
  /// the keys of the widgets that have one.
  String screenText() {
    final texts = find
        .byWidgetPredicate((w) => w is Text || w is SelectableText)
        .evaluate()
        .map(
          (e) => switch (e.widget) {
            Text(:final data) || SelectableText(:final data) => data ?? '',
            _ => '',
          },
        )
        .where((t) => t.isNotEmpty);
    final keys = find
        .byWidgetPredicate((w) => w.key is ValueKey<String>)
        .evaluate()
        .map((e) => (e.widget.key! as ValueKey<String>).value);
    return 'on screen: ${texts.take(40).join(' | ')}\nkeys: ${keys.take(60).join(', ')}';
  }

  Future<void> tapKey(String key) => tap(find.byKey(Key(key)));

  /// Scrolls the screen's list down until [finder] is built (lists build
  /// their rows lazily), then into view.
  Future<void> scrollTo(Finder finder) async {
    await waitFor(find.byType(Scrollable).hitTestable());
    try {
      await tester.scrollUntilVisible(
        finder,
        300,
        scrollable: find.byType(Scrollable).hitTestable().first,
        maxScrolls: 40,
        duration: const Duration(milliseconds: 100),
      );
    } on StateError {
      fail('not found by scrolling: ${finder.describeMatch(Plurality.zero)}\n${screenText()}');
    }
  }

  /// Waits for [finder], scrolls it into view and taps it once a tap at
  /// its centre would reach it: on a phone the keyboard opening or closing
  /// after typing moves the layout for a moment.
  Future<void> tap(Finder finder) async {
    await waitFor(finder);
    final end = DateTime.now().add(const Duration(seconds: 10));
    while (true) {
      await tester.ensureVisible(finder.first);
      await tester.pump(const Duration(milliseconds: 300));
      if (finder.first.hitTestable().evaluate().isNotEmpty) break;
      if (DateTime.now().isAfter(end)) {
        fail('not tappable within 10 s: ${finder.describeMatch(Plurality.one)}\n${screenText()}');
      }
    }
    await tester.tap(finder.first);
    await tester.pump(const Duration(milliseconds: 300));
  }

  Future<void> type(String key, String text) async {
    final field = find.byKey(Key(key));
    await waitFor(field);
    await tester.ensureVisible(field);
    await tester.enterText(field, text);
    await tester.pump(const Duration(milliseconds: 200));
  }

  /// A tab of the floating tab bar, by its label.
  Future<void> tab(String label) => tap(find.descendant(of: find.byType(LooklyTabBar), matching: find.text(label)));

  /// From the first launch to Home: Uzbek chosen on the language screen
  /// (the journeys find widgets by their Uzbek texts, whatever the device's
  /// language), the intro skipped, a new adult's account registered
  /// with the consent, onboarding skipped. Returns its sign-in.
  Future<Credentials> registerNewUser() async {
    final who = Credentials.fresh();
    await tapKey('language.uz');
    await tapKey('language.continue');
    await tapKey('intro.skip');
    await tapKey('login.toRegister');
    await type('register.email', who.email);
    await type('register.password', who.password);
    await pickBirthYear();
    await tap(find.descendant(of: find.byKey(const Key('register.consent')), matching: find.byType(Checkbox)));
    await waitForQuickSignIn();
    await tapKey('register.submit');
    await tapKey('onboarding.skipAll');
    await waitFor(find.byKey(const Key('home.addItem')));
    return who;
  }

  /// Turns the year wheel of registration's birth date back from its
  /// starting place, twenty years ago: an adult's date, whichever year the
  /// wheel stops on.
  Future<void> pickBirthYear() async {
    await tapKey('register.birthDate');
    final wheel = find.byKey(const Key('birthDate.year'));
    await waitFor(wheel);
    await tester.pump(const Duration(milliseconds: 500)); // the sheet is up
    await tester.timedDrag(wheel, const Offset(0, 90), const Duration(milliseconds: 600));
    await tester.pump(const Duration(seconds: 1)); // the wheel has stopped
    await tapKey('birthDate.done');
    await tester.pump(const Duration(milliseconds: 500)); // the sheet is gone
  }

  /// Adds [garment] from the gallery, starting on the Wardrobe tab, and
  /// waits until the server's analysis has turned it into an item.
  Future<void> addGarment(Garment garment) async {
    final before = wardrobeItems.evaluate().length;
    picker.add(garment.photo);
    // An empty wardrobe offers its add button inside the empty card.
    await tapKey(before == 0 ? 'wardrobe.emptyAdd' : 'wardrobe.add');
    await tapKey('add.gallery');
    if (before == 0) await giveAiConsents();
    await tapKey('add.upload');
    // The app goes back to the wardrobe as soon as the server took the
    // photo and shows it there at once as analysing; the worker analyses it
    // in the background.
    await waitFor(keyed(RegExp(r'^wardrobe\.upload\.[^.]+$')));
    await waitFor(find.byKey(const Key('wardrobe.add')));
    final end = DateTime.now().add(const Duration(seconds: 60));
    while (wardrobeItems.evaluate().length <= before) {
      if (DateTime.now().isAfter(end)) fail('${garment.name}: no new wardrobe item within 60 s\n${screenText()}');
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  /// The sheet before a new account's first AI function: both boxes, "Roziman".
  Future<void> giveAiConsents() async {
    for (final box in ['aiConsent.aiProcessing', 'aiConsent.crossBorder']) {
      await tap(find.descendant(of: find.byKey(Key(box)), matching: find.byType(Checkbox)));
    }
    await tapKey('aiConsent.agree');
  }

  /// The wardrobe's item tiles (analysed photos; not the uploads still waiting).
  Finder get wardrobeItems => keyed(RegExp(r'^wardrobe\.item\.[^.]+$'));

  Future<void> signIn(Credentials who) async {
    await type('login.email', who.email);
    await type('login.password', who.password);
    await waitForQuickSignIn();
    await tapKey('login.submit');
  }
}

/// A journey's account: a unique address on each run.
class Credentials {
  const Credentials(this.email, this.password);

  factory Credentials.fresh() {
    final stamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return Credentials('journey-$stamp@test.lookly.uz', 'Journey-$stamp-9');
  }

  final String email;
  final String password;
}

/// The system photo picker's stand-in: hands the app the next queued
/// picture (see garments.dart).
class JourneyPicker implements PhotoPicker {
  final _queue = <PickedPhoto>[];

  void add(PickedPhoto photo) => _queue.add(photo);

  @override
  Future<PickedPhoto?> pick(PhotoSource source, {bool preferFront = false}) async =>
      _queue.isEmpty ? null : _queue.removeAt(0);

  @override
  Future<PickedPhoto?> recoverLost() async => null;

  /// The journeys add one photo at a time: the gallery returns the next one.
  @override
  Future<GalleryChoice> pickGallery({required int limit}) async =>
      GalleryChoice([if (_queue.isNotEmpty) _QueuedPhoto(_queue.removeAt(0))]);
}

class _QueuedPhoto implements GalleryPhoto {
  _QueuedPhoto(this._photo);
  final PickedPhoto _photo;

  @override
  String get name => _photo.name;

  @override
  Future<PickedPhoto> read() async => _photo;

  @override
  Future<void> discard() async {}
}

/// The JPEG encoder as a desktop build has it: none. The journeys' photos
/// are already clean JPEGs within the limits, so they pass unchanged; the
/// preparer still checks and strips them. Anything that needs re-encoding
/// fails as unreadable.
class DesktopCompressor implements ImageCompressor {
  const DesktopCompressor();

  @override
  Future<Uint8List> toJpeg(Uint8List source, {required int quality, int? targetShortestSide}) async {
    if (targetShortestSide != null) throw UnsupportedError('no JPEG encoder on the desktop');
    return source;
  }
}

/// The network as a desktop build sees it: always there.
class DesktopNetwork implements DeviceNetwork {
  const DesktopNetwork();

  @override
  Future<bool> hasNetwork() async => true;

  @override
  Stream<bool> get changes => const Stream.empty();
}

/// The device location without a system prompt: Tashkent.
class TashkentLocator implements DeviceLocator {
  const TashkentLocator();

  @override
  Future<bool> serviceEnabled() async => true;

  @override
  Future<LocationAccess> access() async => LocationAccess.granted;

  @override
  Future<LocationAccess> requestAccess() async => LocationAccess.granted;

  @override
  Future<LocationResult> currentLocation(Duration timeout) async => Located(RoundedLocation.round(41.31, 69.28)!);

  @override
  Future<void> openAppSettings() async {}

  @override
  Future<void> openLocationSettings() async {}
}
