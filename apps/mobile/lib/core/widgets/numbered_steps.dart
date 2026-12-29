import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';

/// What to do, one short step under the other, each with its number in a
/// lavender circle (above the boxes of the Telegram bot's code).
class NumberedSteps extends StatelessWidget {
  const NumberedSteps(this.steps, {super.key});

  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    // The circle grows with the number in it.
    final circle = MediaQuery.textScalerOf(context).scale(26);
    return Column(
      children: [
        for (final (i, step) in steps.indexed)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : AtlasSpacing.sm),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: circle,
                    height: circle,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(color: context.palette.accentSoft, shape: BoxShape.circle),
                    child: Text(
                      '${i + 1}',
                      style: text.labelLarge?.copyWith(
                        color: context.palette.accentStrong,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(step, style: text.bodyLarge?.copyWith(color: context.palette.authFieldText)),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
