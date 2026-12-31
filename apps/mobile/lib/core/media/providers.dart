import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'background_remover.dart';
import 'image_preparer.dart';
import 'photo_picker.dart';
import 'sha256.dart';

/// The camera and gallery (tests use a fake).
final photoPickerProvider = Provider<PhotoPicker>((ref) => PlatformPhotoPicker());

/// Shrinks, re-encodes and checks a photo before it is sent (wardrobe uploads, the selfie).
final imagePreparerProvider = Provider<ImagePreparer>((ref) => const ImagePreparer(PlatformImageCompressor()));

/// The SHA-256 of a prepared photo, computed off the UI isolate (tests hold it
/// to stop a flow while the hash runs).
final contentHasherProvider = Provider<Future<String> Function(Uint8List)>((ref) => sha256HexInBackground);

/// Removes the background of a garment photo on the phone.
final backgroundRemoverProvider = Provider<BackgroundRemover>((ref) => const PlatformBackgroundRemover());

/// Waits used by the upload flow (IDEMPOTENCY_IN_PROGRESS); tests replace it.
final uploadSleepProvider = Provider<Future<void> Function(Duration)>((ref) => Future<void>.delayed);
