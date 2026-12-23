import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lookly_card.dart';

/// The title card at the top of an M5 tab ("Garderobim", "Obrazlar"): a large
/// bold title on one line (it shrinks rather than breaks at a large text
/// size) and an optional grey line under it.
class LooklyHeaderCard extends StatelessWidget {
  const LooklyHeaderCard({super.key, required this.title, this.subtitle, this.subtitleKey});

  final String title;
  final String? subtitle;
  final Key? subtitleKey;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final subtitle = this.subtitle;
    return Padding(
      padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.xs, AtlasSpacing.screen, AtlasSpacing.sm),
      child: LooklyCard(
        padding: const EdgeInsets.fromLTRB(20, AtlasSpacing.sm, 20, AtlasSpacing.sm),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                title,
                maxLines: 1,
                style: text.headlineMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: context.palette.ink,
                  fontSize: 26,
                  height: 1.15,
                ),
              ),
            ),
            if (subtitle != null)
              Text(
                subtitle,
                key: subtitleKey,
                style: text.bodyLarge?.copyWith(color: context.palette.textSecondary, fontSize: 15, height: 1.3),
              ),
          ],
        ),
      ),
    );
  }
}
