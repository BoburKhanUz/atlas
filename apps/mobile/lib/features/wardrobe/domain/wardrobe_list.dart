import 'wardrobe_item.dart';

/// One page of the wardrobe list, newest first.
final class WardrobePage {
  const WardrobePage(this.items, this.nextCursor);
  final List<WardrobeItem> items;

  /// Null on the last page.
  final String? nextCursor;
}

/// The size of the whole wardrobe and its newest clothes (for Home).
final class WardrobeOverview {
  const WardrobeOverview({required this.count, required this.more, required this.newest});

  /// From an unfiltered list ([more]: the server has further pages).
  factory WardrobeOverview.of(List<WardrobeItem> items, {required bool more}) =>
      WardrobeOverview(count: items.length, more: more, newest: items.take(newestShown).toList());

  static const newestShown = 3;

  /// Clothes loaded so far ([more]: the server has further pages).
  final int count;
  final bool more;
  final List<WardrobeItem> newest;

  WardrobeOverview inserted(WardrobeItem item) => newest.any((i) => i.id == item.id)
      ? this
      : WardrobeOverview(count: count + 1, more: more, newest: [item, ...newest].take(newestShown).toList());

  WardrobeOverview removed(String id) =>
      WardrobeOverview(count: count > 0 ? count - 1 : 0, more: more, newest: newest.where((i) => i.id != id).toList());

  WardrobeOverview replaced(WardrobeItem item) =>
      WardrobeOverview(count: count, more: more, newest: [for (final i in newest) i.id == item.id ? item : i]);
}
