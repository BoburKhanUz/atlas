import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'lucide_icon.dart';

/// The full-width buttons of the phone sign-in mockup
/// (`design/m8-phone-sign-in.jpg`): a rectangle with softly rounded corners,
/// solid violet with white text (the main action, "Kod olish") or, with
/// [outlined], white with a soft violet outline and ink text ("Email bilan
/// kirish"). No shadow. Always one semantics node that keeps its tap.
class LooklyBlockButton extends StatelessWidget {
  const LooklyBlockButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.glyph,
    this.outlined = false,
    this.loading = false,
  });

  final String label;

  /// Null: disabled.
  final VoidCallback? onPressed;

  /// The icon before the label: violet when [outlined], else as the label.
  final LucideGlyph? glyph;
  final bool outlined;

  /// A spinner before the label; taps are ignored.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null && !loading;
    final fg = outlined ? context.palette.textPrimary : context.palette.onAccent;
    final icon = loading
        ? SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2, color: outlined ? context.palette.accent : fg),
          )
        : glyph == null
        ? null
        : LucideIcon(glyph!, size: 24, color: outlined ? context.palette.accentVivid : fg);
    return Semantics(
      button: true,
      enabled: enabled,
      label: label,
      // Busy: read as in progress (as the pill buttons are).
      value: loading ? context.l10n.commonBusy : null,
      onTap: enabled ? onPressed : null,
      excludeSemantics: true,
      child: Opacity(
        opacity: onPressed == null && !loading ? 0.5 : 1,
        child: Material(
          color: outlined ? context.palette.surface : context.palette.accentFill,
          shape: RoundedRectangleBorder(
            borderRadius: AtlasRadii.control,
            side: outlined ? BorderSide(color: context.palette.lavenderLine, width: 1.5) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: enabled ? onPressed : null,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.xs),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[icon, const SizedBox(width: AtlasSpacing.sm)],
                    // One line beside its icon: on a narrow phone at large
                    // text the label shrinks instead of wrapping away from it.
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: fg,
                            fontWeight: FontWeight.w800,
                            fontSize: outlined ? 16.5 : 18,
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
