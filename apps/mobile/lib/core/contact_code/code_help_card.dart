import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';

/// "Kod kelmadimi?" under the boxes of a code the Telegram bot sends: what to
/// do there, and the button that opens it again (key `telegram.open`).
class CodeHelpCard extends StatelessWidget {
  const CodeHelpCard({
    super.key,
    required this.question,
    required this.answer,
    required this.label,
    required this.onOpen,
  });

  final String question;
  final String answer;
  final String label;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(color: context.palette.accentSoft, borderRadius: BorderRadius.circular(18)),
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$question ',
                  style: TextStyle(fontWeight: FontWeight.w700, color: context.palette.ink),
                ),
                TextSpan(text: answer),
              ],
            ),
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: context.palette.textSecondary, fontSize: 14, height: 1.45),
          ),
          const SizedBox(height: 10),
          LooklyPillButton(
            key: const Key('telegram.open'),
            label: label,
            glyph: LucideGlyph.send,
            filled: false,
            accentGlyph: true,
            dense: true,
            expand: true,
            onPressed: onOpen,
          ),
        ],
      ),
    ),
  );
}
