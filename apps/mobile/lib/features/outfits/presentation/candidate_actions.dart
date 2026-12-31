import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/catalog/wardrobe_labels.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/outfit_composition.dart';
import '../domain/outfit_candidate.dart';
import '../providers.dart';
import 'generate_controller.dart';
import 'outfit_images.dart';

/// A made outfit as one picture (Home and Outfits).
class CandidateComposition extends StatelessWidget {
  const CandidateComposition({super.key, required this.candidate, required this.height, this.around});
  final OutfitCandidate candidate;
  final double height;

  /// The garment the outfit was asked for with: always in the picture, which
  /// has room for one accessory only.
  final String? around;

  @override
  Widget build(BuildContext context) => OutfitComposition(
    height: height,
    semanticLabel: candidate.items.map((i) => WardrobeLabels.subcategory(i.subcategory ?? i.category)).join(', '),
    pieces: [
      for (final i in [
        ...candidate.items.where((i) => i.id == around),
        ...candidate.items.where((i) => i.id != around),
      ])
        OutfitPiece(
          place: OutfitPlace.of(i.layeringRole),
          picture: GeneratedItemImage(itemId: i.id, imageUrl: i.imageUrl, fit: BoxFit.contain),
        ),
    ],
  );
}

/// Opens the page of the made outfit [tempId], storing it first when it is
/// not stored yet; says why when that fails.
Future<void> openCandidate(BuildContext context, WidgetRef ref, String tempId) async {
  final id = await storeCandidate(context, ref, tempId);
  if (id != null && context.mounted) await context.push(AtlasRoutes.outfitDetail(id));
}

/// The server's id of the made outfit [tempId] ([saved]: put among the saved
/// ones too); null when it could not be stored, and the reason is said.
Future<String?> storeCandidate(BuildContext context, WidgetRef ref, String tempId, {bool saved = false}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l = context.l10n;
  final id = await ref.read(generateControllerProvider.notifier).stored(tempId, saved: saved);
  if (id != null || !context.mounted) return id;
  final c = ref.read(generateControllerProvider).candidate(tempId);
  final message = c.save == SaveStatus.unknown
      ? l.candidateSaveUnknownShort
      : c.save == SaveStatus.failed
      ? c.failure?.userMessage ?? l.candidateSaveFailed
      : null;
  if (message != null) messenger.showSnackBar(SnackBar(content: Text(message)));
  return null;
}
