import 'package:material_ui/material_ui.dart';

import '../../design/palette.dart';
import '../../design/tokens.dart';
import '../../l10n/l10n.dart';
import '../../widgets/lucide_icon.dart';
import '../domain/ai_report.dart';
import 'ai_report_sheet.dart';

/// Under AI-written text: "Shikoyat qilish" (docs/plan/R4.md), or the mark
/// "Shikoyat yuborildi" once the user reported it. The button opens the
/// sheet; after it [onSent] lets the surface keep the mark, [onGone] read
/// its content again. Test keys: `<keyPrefix>.report` on the button,
/// `<keyPrefix>.reported` on the mark.
class AiReportAction extends StatelessWidget {
  const AiReportAction({
    super.key,
    required this.target,
    required this.reported,
    required this.keyPrefix,
    required this.onSent,
    required this.onGone,
  });

  final AiReportTarget target;

  /// The user already reported this text (as the server or the screen
  /// knows it).
  final bool reported;
  final String keyPrefix;
  final VoidCallback onSent;
  final VoidCallback onGone;

  @override
  Widget build(BuildContext context) {
    if (reported) return AiReportedMark(key: Key('$keyPrefix.reported'));
    return AiReportButton(
      key: Key('$keyPrefix.report'),
      onPressed: () async {
        final outcome = await showAiReportSheet(context, target);
        switch (outcome) {
          case AiReportOutcome.sent:
            onSent();
          case AiReportOutcome.gone:
            onGone();
          case null:
            break;
        }
      },
    );
  }
}

/// The small "Shikoyat qilish": the flag and the words in the secondary
/// text colour, a 48 pt target; read as "Bu javob haqida shikoyat qilish".
class AiReportButton extends StatelessWidget {
  const AiReportButton({super.key, required this.onPressed});
  final VoidCallback onPressed;

  static String get label => AppStrings.current.aiReportTitle;
  static String get spokenLabel => AppStrings.current.aiReportThis;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: spokenLabel,
      onTap: onPressed,
      excludeSemantics: true,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onPressed,
          borderRadius: AtlasRadii.field,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget, minWidth: kAtlasMinTouchTarget),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  LucideIcon(LucideGlyph.flagTriangleRight, size: 16, color: context.palette.textSecondary),
                  const SizedBox(width: 6),
                  Flexible(child: Text(label, style: _style(context))),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// "Shikoyat yuborildi" with a check, muted, in the button's place: not a
/// button.
class AiReportedMark extends StatelessWidget {
  const AiReportedMark({super.key});

  static String get label => AppStrings.current.aiReportDone;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: label,
      excludeSemantics: true,
      child: ConstrainedBox(
        // As tall as the button it replaces: nothing around it moves.
        constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LucideIcon(LucideGlyph.check, size: 16, color: context.palette.textSecondary),
              const SizedBox(width: 6),
              Flexible(child: Text(label, style: _style(context))),
            ],
          ),
        ),
      ),
    );
  }
}

TextStyle? _style(BuildContext context) =>
    Theme.of(context).textTheme.labelLarge?.copyWith(color: context.palette.textSecondary, fontWeight: FontWeight.w600);
