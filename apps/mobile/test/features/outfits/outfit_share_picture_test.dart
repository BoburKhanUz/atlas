import 'dart:io';
import 'dart:ui' as ui;

import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:atlas_mobile/features/outfits/data/outfit_share_card.dart';
import 'package:atlas_mobile/features/outfits/data/outfit_share_picture.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit.dart';
import 'package:atlas_mobile/features/outfits/domain/outfit_share.dart';
import 'package:dio/dio.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/app_fonts.dart';

const _url = '/api/v1/media/users/u1/coat1.webp?exp=4102444800&sig=secret-signature';

/// A [w]×[h] PNG filled with [colour].
Future<Uint8List> _png(int w, int h, Color colour) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = colour);
  final image = await recorder.endRecording().toImage(w, h);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return data!.buffer.asUint8List();
}

OutfitDetail _outfit(int photos) => OutfitDetail(
  id: 'o1',
  name: 'Juma kuni ofis',
  occasion: 'work',
  score: 86,
  explanation: null,
  isSaved: true,
  createdAt: DateTime.utc(2026, 12, 2),
  updatedAt: DateTime.utc(2026, 12, 2),
  reasons: const [],
  weatherSnapshot: const WeatherSnapshot(),
  items: [
    for (var i = 0; i < photos; i++)
      OutfitDetailItem(
        id: 'oi$i',
        role: null,
        wardrobeItemId: 'w$i',
        item: OutfitWardrobeItem(
          id: 'w$i',
          category: 'outerwear',
          subcategory: 'coat',
          colors: const ['gray'],
          images: [
            OutfitImage(
              id: 'img$i',
              url: i == 0 ? _url : '/m/w$i.webp',
              thumbnailUrl: '/m/w${i}_thumb.webp',
              urlExpiresAt: DateTime.utc(2100),
              isPrimary: true,
            ),
          ],
        ),
      ),
  ],
);

DioException _dio({int? status, DioExceptionType type = DioExceptionType.badResponse, Object? error}) {
  final request = RequestOptions(path: _url);
  return DioException(
    requestOptions: request,
    type: type,
    error: error,
    response: status == null ? null : Response<void>(requestOptions: request, statusCode: status),
  );
}

Future<Object?> _failure(OutfitSharePicture picture) async {
  try {
    await picture.draw(OutfitShare.of(_outfit(2))!);
  } on Object catch (e) {
    return e;
  }
  return null;
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadAppFonts();
  });

  final mark = File('assets/brand/mark.png').readAsBytesSync();
  Future<ByteData> loadAsset(String key) async {
    expect(key, OutfitSharePicture.markAsset);
    return ByteData.sublistView(mark);
  }

  test('a 1080×1350 PNG with every photo drawn in its tile, from the display links', () async {
    final red = await _png(1200, 1600, const Color(0xFFE01010));
    final fetched = <String>[];
    final picture = OutfitSharePicture(
      hasNetwork: () async => true,
      fetch: (url) async {
        fetched.add(url);
        return red;
      },
      loadAsset: loadAsset,
    );
    final share = OutfitShare.of(_outfit(4))!;
    final png = await picture.draw(share);
    expect(fetched, [_url, '/m/w1.webp', '/m/w2.webp', '/m/w3.webp']);

    final codec = await ui.instantiateImageCodec(png);
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (1080, 1350));
    final rgba = (await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
    bool redAt(double x, double y) {
      final i = (y.round() * image.width + x.round()) * 4;
      return rgba.getUint8(i) > 200 && rgba.getUint8(i + 1) < 60 && rgba.getUint8(i + 2) < 60;
    }

    // Red only inside the four tiles of the geometry (their columns exactly;
    // their rows within the header's few points of play), never in the
    // header, the footer, the margins or the gaps; and in each tile.
    final tiles = [
      for (final t in ShareCardGeometry.tiles(4, top: 230, bottom: 1170))
        Rect.fromLTRB(t.left, t.top - 30, t.right, t.bottom + 30),
    ];
    var inTiles = 0;
    for (var y = 0.0; y < 1350; y += 6) {
      for (var x = 0.0; x < 1080; x += 6) {
        if (!redAt(x, y)) continue;
        expect(tiles.any((t) => t.contains(Offset(x, y))), isTrue, reason: 'red at ($x, $y) outside the tiles');
        inTiles++;
      }
    }
    expect(inTiles, greaterThan(1000));
    // Whole and centred (contain): the 3:4 photo is narrower than its area,
    // so it spans about 110 points either side of the tile's middle and
    // leaves the backdrop showing beside it.
    for (final t in tiles) {
      final (cx, cy) = (t.center.dx, t.center.dy);
      expect(redAt(cx, cy), isTrue, reason: 'the photo in the tile at ${t.topLeft}');
      expect(redAt(cx - 100, cy) && redAt(cx + 100, cy), isTrue, reason: 'as wide either side at ${t.topLeft}');
      expect(redAt(cx - 125, cy) || redAt(cx + 125, cy), isFalse, reason: 'not cropped to fill at ${t.topLeft}');
    }
    image.dispose();
    codec.dispose();
  });

  test('one photo, and six: both draw', () async {
    final photo = await _png(600, 800, const Color(0xFF2040C0));
    final picture = OutfitSharePicture(hasNetwork: () async => true, fetch: (_) async => photo, loadAsset: loadAsset);
    for (final n in [1, 6]) {
      final png = await picture.draw(OutfitShare.of(_outfit(n))!);
      final codec = await ui.instantiateImageCodec(png);
      final image = (await codec.getNextFrame()).image;
      expect((image.width, image.height), (1080, 1350), reason: '$n photos');
      image.dispose();
      codec.dispose();
    }
  });

  group('a photo that does not load says why, and never carries its link', () {
    for (final (name, error, problem) in [
      ('400', _dio(status: 400), SharePictureProblem.linkRefused),
      ('403', _dio(status: 403), SharePictureProblem.linkRefused),
      ('404', _dio(status: 404), SharePictureProblem.linkRefused),
      ('500', _dio(status: 500), SharePictureProblem.other),
      ('cancelled', _dio(type: DioExceptionType.cancel), SharePictureProblem.other),
      ('not a Dio error', StateError(_url), SharePictureProblem.other),
    ]) {
      test(name, () async {
        final picture = OutfitSharePicture(
          hasNetwork: () async => true,
          fetch: (_) async => throw error,
          loadAsset: loadAsset,
        );
        final caught = await _failure(picture);
        expect(caught, isA<SharePictureException>().having((e) => e.problem, 'problem', problem));
        expect(caught.toString(), isNot(contains('secret-signature')));
        expect(caught.toString(), isNot(contains('/api/v1/media')));
      });
    }

    for (final (name, error, network, failure) in [
      ('no connection, no network', _dio(type: DioExceptionType.connectionError), false, isA<NoNetworkFailure>()),
      ('no connection, network up', _dio(type: DioExceptionType.connectionError), true, isA<ApiUnreachableFailure>()),
      (
        'a socket error, no network',
        _dio(type: DioExceptionType.unknown, error: const SocketException('down')),
        false,
        isA<NoNetworkFailure>(),
      ),
      ('connect timeout', _dio(type: DioExceptionType.connectionTimeout), true, isA<TimeoutFailure>()),
      ('send timeout', _dio(type: DioExceptionType.sendTimeout), true, isA<TimeoutFailure>()),
      ('receive timeout', _dio(type: DioExceptionType.receiveTimeout), true, isA<TimeoutFailure>()),
      ('a bad certificate', _dio(type: DioExceptionType.badCertificate), true, isA<InsecureConnectionFailure>()),
    ]) {
      test('$name: the app\'s own network failure', () async {
        final picture = OutfitSharePicture(
          hasNetwork: () async => network,
          fetch: (_) async => throw error,
          loadAsset: loadAsset,
        );
        final caught = await _failure(picture);
        expect(caught, failure);
        expect(caught.toString(), isNot(contains('secret-signature')));
      });
    }

    test('a bug while drawing is reported by its type only, and the user told it failed', () async {
      final reported = <Object>[];
      final previous = UnexpectedErrors.report;
      UnexpectedErrors.report = (e, _) => reported.add(e);
      addTearDown(() => UnexpectedErrors.report = previous);
      final picture = OutfitSharePicture(
        hasNetwork: () async => true,
        fetch: (_) async => throw StateError('broken $_url'),
        loadAsset: loadAsset,
      );
      final caught = await _failure(picture);
      expect(caught, isA<SharePictureException>().having((e) => e.problem, 'problem', SharePictureProblem.other));
      expect(reported, hasLength(1));
      expect(reported.single.toString(), contains('StateError'));
      expect(reported.single.toString(), isNot(contains('secret-signature')));
    });

    test('empty bytes and bytes that are not a picture', () async {
      for (final bytes in [Uint8List(0), Uint8List.fromList(List.filled(64, 7))]) {
        final picture = OutfitSharePicture(
          hasNetwork: () async => true,
          fetch: (_) async => bytes,
          loadAsset: loadAsset,
        );
        await expectLater(
          picture.draw(OutfitShare.of(_outfit(1))!),
          throwsA(isA<SharePictureException>().having((e) => e.problem, 'problem', SharePictureProblem.other)),
        );
      }
    });

    test('the Lookly mark missing from the app', () async {
      final photo = await _png(10, 10, const Color(0xFF000000));
      final picture = OutfitSharePicture(
        hasNetwork: () async => true,
        fetch: (_) async => photo,
        loadAsset: (_) async => throw StateError('Unable to load asset'),
      );
      await expectLater(
        picture.draw(OutfitShare.of(_outfit(1))!),
        throwsA(isA<SharePictureException>().having((e) => e.problem, 'problem', SharePictureProblem.other)),
      );
    });
  });
}
