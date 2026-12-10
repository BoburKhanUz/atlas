import 'dart:io' show Platform;

import 'package:flutter/services.dart';

import '../../../core/logging/app_log.dart';
import 'studio_cutout.dart';

/// Removes the background of a garment photo on the phone, before upload.
abstract interface class BackgroundRemover {
  /// The garment on the cut-out colour with its soft shadow, cropped to it
  /// (an image the preparer turns into the upload); null when removal is
  /// not available or found no garment — the caller then keeps the
  /// original photo.
  Future<Uint8List?> cutout(Uint8List photo);
}

/// The phone recognises the garment over a channel and answers it on a
/// transparent background (Android: ML Kit subject segmentation,
/// android/…/SubjectCutout.kt; iOS 17+: Vision, ios/Runner/SubjectCutout.swift);
/// [StudioCutout] gives it the studio look. The photo never leaves the phone.
/// Other platforms have no removal.
class PlatformBackgroundRemover implements BackgroundRemover {
  const PlatformBackgroundRemover({this.supported, this.timeout = defaultTimeout, this.studio = const StudioCutout()});

  static const _channel = MethodChannel('uz.lookly.app/subject_cutout');

  /// Android's side has its own 20 s limit; this one also covers iOS, where
  /// Vision has none, and a stuck channel.
  static const defaultTimeout = Duration(seconds: 25);

  /// Whether the phone can recognise garments; null: Android and iOS can.
  final bool? supported;
  final Duration timeout;
  final StudioCutout studio;

  bool get _available => supported ?? (Platform.isAndroid || Platform.isIOS);

  @override
  Future<Uint8List?> cutout(Uint8List photo) async {
    if (!_available) return null;
    final Uint8List? foreground;
    try {
      foreground = await _channel.invokeMethod<Uint8List>('foreground', photo).timeout(timeout);
    } on PlatformException catch (e) {
      // The phone's kind of failure (e.g. vision, segmentation), never the photo.
      AppLog.info('background removal failed on the phone (${e.code}: ${e.message})');
      return null;
    } on Object catch (e) {
      AppLog.info('background removal unavailable (${e.runtimeType})');
      return null;
    }
    if (foreground == null) {
      AppLog.info('background kept: no garment found');
      return null;
    }
    // StudioCutout logs its own reason when it gives no cut-out.
    return studio.compose(foreground);
  }
}
