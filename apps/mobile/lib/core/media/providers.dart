import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'image_preparer.dart';
import 'photo_picker.dart';

/// The camera and gallery (tests use a fake).
final photoPickerProvider = Provider<PhotoPicker>((ref) => PlatformPhotoPicker());

/// Shrinks, re-encodes and checks a photo before it is sent (wardrobe uploads, the selfie).
final imagePreparerProvider = Provider<ImagePreparer>((ref) => const ImagePreparer(PlatformImageCompressor()));
