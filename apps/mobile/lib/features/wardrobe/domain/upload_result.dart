import 'wardrobe_item.dart';

/// What an upload ended with: the analysed item.
final class UploadResult {
  const UploadResult({required this.item, required this.replayed});
  final WardrobeItem item;

  /// `Idempotent-Replayed: true`: the server had already accepted this key.
  final bool replayed;
}
