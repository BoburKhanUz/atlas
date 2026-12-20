import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/error_mapper.dart';
import '../../../core/network/interceptors.dart' show AtlasRetryInterceptor;
import '../../../core/widgets/signed_image.dart' show MediaFetcher, SignedImageLoadException;
import '../domain/outfit_share.dart';
import 'outfit_share_card.dart';

/// Why the picture could not be made, when it is not the network (a
/// connection that failed is thrown as the app's own [ApiFailure]).
enum SharePictureProblem {
  /// A photo's signed link was refused (expired): fresh links may help.
  linkRefused,

  /// Anything else (a photo that does not decode, a drawing failure).
  other,
}

/// The picture could not be made; never carries a URL.
class SharePictureException implements Exception {
  const SharePictureException(this.problem);
  final SharePictureProblem problem;

  @override
  String toString() => 'SharePictureException(${problem.name})';
}

/// Makes an outfit's shared picture: loads its photos (the display
/// renditions, the same signed links the page shows) and the Lookly mark,
/// and draws them.
class OutfitSharePicture {
  const OutfitSharePicture({required this.fetch, required this.loadAsset, required this.hasNetwork});

  final MediaFetcher fetch;
  final Future<ByteData> Function(String key) loadAsset;

  /// Whether the phone has a network at all: a connection that failed is
  /// "no network" without one, "the server cannot be reached" with one.
  final Future<bool> Function() hasNetwork;

  static const markAsset = 'assets/brand/mark.png';

  /// A photo wider than this is decoded smaller (a tile is about 420 px).
  static const decodeWidth = 900;

  Future<Uint8List> draw(OutfitShare share) async {
    final images = <ui.Image>[];
    try {
      for (final tile in share.tiles) {
        images.add(await _decode(await _fetch(tile.image.url)));
      }
      final mark = await _decode((await loadAsset(markAsset)).buffer.asUint8List());
      images.add(mark);
      return await drawOutfitShareCard(share: share, photos: images.sublist(0, share.tiles.length), mark: mark);
    } on SharePictureException {
      rethrow;
    } on ApiFailure {
      rethrow;
    } on Error catch (e, stack) {
      // A bug (in the drawing, say): reported by its type only, since its
      // text could quote a signed link.
      AppLog.error('outfit share picture: ${e.runtimeType}');
      UnexpectedErrors.report(UnsupportedError('outfit share picture: ${e.runtimeType}'), stack);
      throw const SharePictureException(SharePictureProblem.other);
    } on Object {
      throw const SharePictureException(SharePictureProblem.other);
    } finally {
      for (final image in images) {
        image.dispose();
      }
    }
  }

  Future<Uint8List> _fetch(String url) async {
    try {
      final bytes = await fetch(url);
      if (bytes.isEmpty) throw const SharePictureException(SharePictureProblem.other);
      return bytes;
    } on DioException catch (e) {
      // Never rethrow the original: Dio errors carry the signed URL. The
      // same rules as the page's own photos and the app's requests.
      if (SignedImageLoadException(e.response?.statusCode).urlRejected) {
        throw const SharePictureException(SharePictureProblem.linkRefused);
      }
      if (AtlasRetryInterceptor.isTransportFailure(e) || e.type == DioExceptionType.badCertificate) {
        throw ApiErrorMapper.fromDio(e, deviceHasNetwork: await hasNetwork());
      }
      throw const SharePictureException(SharePictureProblem.other);
    }
  }

  static Future<ui.Image> _decode(Uint8List bytes) async {
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    ui.ImageDescriptor? descriptor;
    ui.Codec? codec;
    try {
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      codec = await descriptor.instantiateCodec(targetWidth: descriptor.width > decodeWidth ? decodeWidth : null);
      return (await codec.getNextFrame()).image;
    } finally {
      codec?.dispose();
      descriptor?.dispose();
      buffer.dispose();
    }
  }
}
