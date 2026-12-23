import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/l10n/l10n.dart';
import 'outfit.dart';
import 'outfit_title.dart';

/// One item in the shared picture: its name and its photo.
class ShareTile {
  const ShareTile({required this.name, required this.image});

  /// "Kulrang palto" (main colour and type).
  final String name;
  final OutfitImage image;

  @override
  String toString() => 'ShareTile($name)';
}

/// What an outfit's shared picture and caption say (R2, approved by the owner
/// on 2026-12-20): the title, what it is for under a name, the items with a
/// photo, and the caption naming every item.
class OutfitShare {
  const OutfitShare._({required this.title, required this.subtitle, required this.tiles, required this.caption});

  /// The picture of [outfit]; null when none of its items has a photo
  /// (nothing to draw: the page shows no share button).
  static OutfitShare? of(OutfitDetail outfit) {
    final tiles = [
      for (final item in outfit.items)
        if (item.item.coverImage case final image?) ShareTile(name: _name(item.item), image: image),
    ];
    if (tiles.isEmpty) return null;
    final names = [for (final item in outfit.items) _name(item.item).toLowerCase()];
    return OutfitShare._(
      title: outfit.name ?? occasionTitle(outfit.occasion),
      subtitle: _subtitle(outfit),
      tiles: tiles.take(maxTiles).toList(growable: false),
      caption: '${AppStrings.current.shareCaption(names.join(', '))}\n$footerLine',
    );
  }

  /// What it is for, under a name that does not already say it.
  static String? _subtitle(OutfitDetail outfit) {
    final name = outfit.name;
    if (name == null || outfit.occasion == null) return null;
    final occasion = occasionTitle(outfit.occasion);
    return name.trim().toLowerCase() == occasion.toLowerCase() ? null : occasion;
  }

  static String _name(OutfitWardrobeItem item) =>
      WardrobeLabels.itemName(category: item.category, subcategory: item.subcategory, colors: item.colors);

  /// The caption's second line, the same for every outfit.
  static String get footerLine => AppStrings.current.shareFooter;

  /// Three rows of two fit the picture; an outfit has at most five items.
  static const maxTiles = 6;

  /// The outfit's name, else what it is for.
  final String title;

  /// What it is for, under a name; null when the title already says it or
  /// the outfit was made for no occasion.
  final String? subtitle;

  /// The items with a photo, in the outfit's order, at most [maxTiles].
  final List<ShareTile> tiles;

  /// Sent with the picture where the receiving app takes text.
  final String caption;
}
