import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// One row of [showActionSheet].
@immutable
class SheetAction {
  const SheetAction({
    required this.key,
    required this.glyph,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.danger = false,
  });

  final Key key;
  final LucideGlyph glyph;
  final String label;
  final VoidCallback onTap;

  /// Already so (a given like): violet, with a check.
  final bool selected;

  /// It cannot be undone: red.
  final bool danger;
}

/// "Yana": the page's other actions in a sheet, one row each. The chosen one
/// runs once the sheet has closed.
Future<void> showActionSheet(BuildContext context, List<SheetAction> actions) async {
  final chosen = await showModalBottomSheet<SheetAction>(
    context: context,
    useRootNavigator: true,
    useSafeArea: true,
    showDragHandle: true,
    isScrollControlled: true,
    backgroundColor: context.palette.surface,
    barrierColor: context.palette.scrim,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (context) => SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(AtlasSpacing.xs, 0, AtlasSpacing.xs, AtlasSpacing.md),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [for (final a in actions) _Row(a)]),
      ),
    ),
  );
  chosen?.onTap();
}

class _Row extends StatelessWidget {
  const _Row(this.action);
  final SheetAction action;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final color = action.danger ? p.error : p.textPrimary;
    return Semantics(
      button: true,
      selected: action.selected,
      child: InkWell(
        key: action.key,
        borderRadius: AtlasRadii.box,
        onTap: () => Navigator.of(context).pop(action),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 54),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm, vertical: AtlasSpacing.xs),
            child: Row(
              children: [
                LucideIcon(action.glyph, size: 20, color: action.danger ? p.error : p.accent),
                const SizedBox(width: AtlasSpacing.sm),
                Expanded(
                  child: Text(
                    action.label,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontSize: 15, fontWeight: FontWeight.w600, color: color),
                  ),
                ),
                if (action.selected) LucideIcon(LucideGlyph.check, size: 20, color: p.accent),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
