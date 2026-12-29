import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import 'lucide_icon.dart';

/// Asks for one of [choices] in a white sheet: the [title], one row each,
/// the [current] one in violet with a check. Null when it was closed without
/// a choice.
Future<T?> showChoiceSheet<T>(
  BuildContext context, {
  required String title,
  required List<T> choices,
  required T current,
  required String Function(T) label,
  required Key sheetKey,
  required Key Function(T) keyOf,
}) => showModalBottomSheet<T>(
  context: context,
  useRootNavigator: true,
  useSafeArea: true,
  showDragHandle: true,
  isScrollControlled: true,
  backgroundColor: context.palette.surface,
  barrierColor: context.palette.scrim,
  shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
  builder: (context) {
    final text = Theme.of(context).textTheme;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: Column(
        key: sheetKey,
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.xs),
            child: Text(
              title,
              style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, color: context.palette.ink),
            ),
          ),
          Flexible(
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(AtlasSpacing.screen, 0, AtlasSpacing.screen, AtlasSpacing.md),
              children: [
                for (final c in choices)
                  Semantics(
                    button: true,
                    selected: c == current,
                    label: label(c),
                    excludeSemantics: true,
                    onTap: () => Navigator.of(context).pop(c),
                    child: InkWell(
                      key: keyOf(c),
                      borderRadius: BorderRadius.circular(AtlasCards.inner),
                      onTap: () => Navigator.of(context).pop(c),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 52),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                label(c),
                                style: text.titleMedium?.copyWith(
                                  fontWeight: c == current ? FontWeight.w800 : FontWeight.w600,
                                  color: c == current ? context.palette.accent : context.palette.ink,
                                ),
                              ),
                            ),
                            if (c == current) LucideIcon(LucideGlyph.check, color: context.palette.accent),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  },
);
