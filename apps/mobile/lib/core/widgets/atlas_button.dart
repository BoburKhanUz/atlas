import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';

/// Full-width violet action button (the intro and update screens). While
/// [loading] it shows a spinner, ignores taps, keeps its size (no layout
/// jump) and is read as in progress, as the pill and round buttons are.
class AtlasButton extends StatelessWidget {
  const AtlasButton({super.key, required this.label, required this.onPressed, this.loading = false});

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final onTap = loading ? null : onPressed;
    final child = AnimatedSwitcher(
      duration: AtlasMotion.of(context, AtlasMotion.fast),
      child: loading
          ? const SizedBox.square(
              key: ValueKey('loading'),
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2.2, color: AtlasColors.onAccent),
            )
          : Text(label, key: const ValueKey('label'), overflow: TextOverflow.ellipsis),
    );
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: loading ? label : null,
      value: loading ? 'bajarilmoqda' : null,
      excludeSemantics: loading,
      child: SizedBox(
        width: double.infinity,
        child: FilledButton(
          onPressed: onTap,
          style: loading
              ? FilledButton.styleFrom(
                  disabledBackgroundColor: AtlasColors.accent,
                  disabledForegroundColor: AtlasColors.onAccent,
                )
              : null,
          child: child,
        ),
      ),
    );
  }
}
