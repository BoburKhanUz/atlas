import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lookly_pill_button.dart';

/// A question before an action (the item mockup's delete question): a white
/// rounded card, the question and its consequence centred, "Bekor qilish"
/// as the white pill (no outline) and the action in soft red ([destructive]) or violet. Side by
/// side when both labels fit on one line, else one under the other. Pops
/// true for the action.
class LooklyConfirmDialog extends StatelessWidget {
  const LooklyConfirmDialog({
    super.key,
    required this.title,
    required this.message,
    required this.confirmLabel,
    this.confirmKey,
    this.destructive = false,
  });

  final String title;
  final String message;
  final String confirmLabel;
  final Key? confirmKey;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // Read as a dialog named by its question, like an AlertDialog.
    return Semantics(
      scopesRoute: true,
      namesRoute: true,
      explicitChildNodes: true,
      label: title,
      child: Dialog(
        backgroundColor: context.palette.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        insetPadding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen, vertical: AtlasSpacing.lg),
        // A long question at large text on a small phone scrolls.
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(AtlasSpacing.md, AtlasSpacing.lg, AtlasSpacing.md, AtlasSpacing.md),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  textAlign: TextAlign.center,
                  style: text.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: context.palette.ink,
                    fontSize: 22,
                  ),
                ),
              ),
              const SizedBox(height: AtlasSpacing.xs),
              Text(
                message,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
              ),
              const SizedBox(height: AtlasSpacing.md),
              // Side by side when both labels fit, otherwise one under the other.
              LayoutBuilder(
                builder: (context, box) {
                  final cancel = LooklyPillButton(
                    label: context.l10n.commonCancel,
                    filled: false,
                    expand: true,
                    onPressed: () => Navigator.pop(context, false),
                  );
                  // A confirmed action: a firmer tap for one that cannot be undone.
                  void confirmed() {
                    unawaited(destructive ? HapticFeedback.mediumImpact() : HapticFeedback.lightImpact());
                    Navigator.pop(context, true);
                  }

                  final confirm = destructive
                      ? _DangerPill(key: confirmKey, label: confirmLabel, onPressed: confirmed)
                      : LooklyPillButton(tapKey: confirmKey, label: confirmLabel, expand: true, onPressed: confirmed);
                  if ((box.maxWidth - AtlasSpacing.xs) / 2 >= _choiceWidth(context)) {
                    return Row(
                      children: [
                        Expanded(child: cancel),
                        const SizedBox(width: AtlasSpacing.xs),
                        Expanded(child: confirm),
                      ],
                    );
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      confirm,
                      const SizedBox(height: AtlasSpacing.xs),
                      cancel,
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The width each of the two choices needs with its label on one line
  /// (pills with 20 pt sides; the red one 16), at the current text size.
  double _choiceWidth(BuildContext context) {
    final style = Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800, fontSize: 16);
    double width(String s) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: TextDirection.ltr,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    final cancel = width(context.l10n.commonCancel) + 2 * 20 + 1;
    final confirm = width(confirmLabel) + 2 * (destructive ? AtlasSpacing.md : 20) + 1;
    return cancel > confirm ? cancel : confirm;
  }
}

/// The soft red pill of a destructive choice.
class _DangerPill extends StatelessWidget {
  const _DangerPill({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    const radius = BorderRadius.all(Radius.circular(AtlasRadii.pill));
    return Semantics(
      button: true,
      label: label,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        color: context.palette.errorSoft,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onPressed,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 10),
              child: Center(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium
                      ?.copyWith(color: context.palette.error, fontWeight: FontWeight.w800, fontSize: 16),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
