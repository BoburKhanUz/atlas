import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// A field of the sign-in with its [label] above it: read out with the
/// field, not on its own.
class LabelledField extends StatelessWidget {
  const LabelledField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  /// The white box of these fields, 54 high at the usual text size.
  static InputDecoration decoration(BuildContext context) {
    final p = context.palette;
    OutlineInputBorder outline(Color color, double width) => OutlineInputBorder(
      borderRadius: AtlasRadii.control,
      borderSide: BorderSide(color: color, width: width),
    );
    return InputDecoration(
      errorMaxLines: 3,
      contentPadding: const EdgeInsets.fromLTRB(0, 15, AtlasSpacing.sm, 15),
      constraints: const BoxConstraints(minHeight: 54),
      enabledBorder: outline(p.fieldLine, 1),
      disabledBorder: outline(p.hairline, 1),
      focusedBorder: outline(p.accent, 2),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ExcludeSemantics(
        child: Text(
          label,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(fontSize: 14, fontWeight: FontWeight.w700),
        ),
      ),
      const SizedBox(height: 6),
      Semantics(label: label, child: child),
    ],
  );
}
