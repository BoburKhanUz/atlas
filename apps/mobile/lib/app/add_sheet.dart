import 'package:material_ui/material_ui.dart';

import '../core/design/palette.dart';
import '../core/design/tokens.dart';
import '../core/l10n/l10n.dart';
import '../core/navigation/routes.dart';
import '../core/widgets/lucide_icon.dart';

/// "Nima qilamiz?" (owner's canvas, 2026-12-30): what the "+" button does
/// while the buying check is on. Returns the route of the choice, null when
/// the sheet was closed.
Future<String?> showAddSheet(BuildContext context) => showModalBottomSheet<String>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: false, // its own, closer to the title
  backgroundColor: context.palette.background,
  barrierColor: context.palette.scrim,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  builder: (context) {
    final l = context.l10n;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        key: const Key('addSheet'),
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.sm, AtlasSpacing.screen, AtlasSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: context.palette.outline, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: AtlasSpacing.md),
            Semantics(
              header: true,
              child: Text(
                l.addSheetTitle,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(fontSize: 22, height: 1.2, letterSpacing: -0.44),
              ),
            ),
            const SizedBox(height: AtlasSpacing.sm),
            _Option(
              key: const Key('addSheet.own'),
              glyph: LucideGlyph.shirt,
              title: l.addSheetOwn,
              line: l.addSheetOwnBody,
              route: AtlasRoutes.wardrobeAdd,
            ),
            const SizedBox(height: AtlasSpacing.sm),
            _Option(
              key: const Key('addSheet.check'),
              glyph: LucideGlyph.shoppingBag,
              title: l.addSheetCheck,
              line: l.addSheetCheckBody,
              route: AtlasRoutes.check,
            ),
          ],
        ),
      ),
    );
  },
);

class _Option extends StatelessWidget {
  const _Option({super.key, required this.glyph, required this.title, required this.line, required this.route});
  final LucideGlyph glyph;
  final String title;
  final String line;
  final String route;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      child: Material(
        color: p.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: p.hairline),
        ),
        child: InkWell(
          onTap: () => Navigator.of(context).pop(route),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 76),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
              child: Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(16)),
                    child: Center(child: LucideIcon(glyph, size: 24, color: p.accent)),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: text.titleMedium?.copyWith(height: 1.3)),
                        const SizedBox(height: 2),
                        Text(line, style: text.bodyMedium?.copyWith(fontSize: 14, height: 1.4)),
                      ],
                    ),
                  ),
                  const SizedBox(width: 14),
                  LucideIcon(LucideGlyph.chevronRight, size: 20, color: p.textSecondary),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
