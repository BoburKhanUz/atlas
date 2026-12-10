import '../../../core/catalog/outfit_labels.dart';
import 'outfit.dart';

/// The title an outfit is shown with: its name, else what it is for.
String outfitTitle(OutfitSummary outfit) =>
    outfit.name ??
    switch (outfit.occasion) {
      null => 'Obraz',
      'casual' => 'Kundalik obraz',
      final o => '${OutfitLabels.occasion(o)} uchun obraz',
    };
