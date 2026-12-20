import '../../../core/catalog/outfit_labels.dart';
import 'outfit.dart';

/// The title an outfit is shown with: its name, else what it is for.
String outfitTitle(OutfitSummary outfit) => outfit.name ?? occasionTitle(outfit.occasion);

/// What an outfit is for, as a title ("Ish uchun obraz", "Kundalik obraz";
/// "Obraz" when it was made for no occasion).
String occasionTitle(String? occasion) => switch (occasion) {
  null => 'Obraz',
  'casual' => 'Kundalik obraz',
  final o => '${OutfitLabels.occasion(o)} uchun obraz',
};
