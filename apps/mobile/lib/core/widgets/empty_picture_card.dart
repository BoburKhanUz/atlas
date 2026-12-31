import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'fitted_title.dart';
import 'illustrated_page.dart';
import 'lookly_card.dart';

/// An empty list's card: one of the owner's illustrations, the title and a
/// hint, then the [action] if there is one. The picture is never higher than
/// 220 pt and keeps its shape on a narrow phone.
class EmptyPictureCard extends StatelessWidget {
  const EmptyPictureCard({
    super.key,
    required this.illustration,
    required this.title,
    required this.message,
    this.action,
  });

  final String illustration;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      padding: const EdgeInsets.all(AtlasSpacing.lg),
      child: Column(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: Illustration(asset: illustration),
          ),
          const SizedBox(height: AtlasSpacing.md),
          FittedTitle(
            title,
            textAlign: TextAlign.center,
            style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink, fontSize: 26),
          ),
          const SizedBox(height: AtlasSpacing.xs),
          Text(
            message,
            textAlign: TextAlign.center,
            style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
          if (action case final a?) ...[const SizedBox(height: AtlasSpacing.lg), a],
        ],
      ),
    );
  }
}
