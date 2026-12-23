import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../widgets/lucide_icon.dart';
import 'new_password_rules.dart';

/// The new password's rules under its field, ticked while the user types
/// ("Kamida 8 ta belgi", "Harf va raqam"; the owner's mockups
/// `design/m8-register-short.jpg`, `design/m8-password-change.jpg`).
class PasswordRules extends StatelessWidget {
  const PasswordRules({super.key, required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      final v = controller.text;
      return Padding(
        padding: const EdgeInsets.only(left: AtlasSpacing.xs, top: AtlasSpacing.xs),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _Rule(
              key: const Key('password.rule.length'),
              label: context.l10n.passwordRuleLength,
              met: NewPasswordRules.longEnough(v),
            ),
            const SizedBox(height: AtlasSpacing.xxs),
            _Rule(
              key: const Key('password.rule.mix'),
              label: context.l10n.passwordRuleMix,
              met: NewPasswordRules.lettersAndDigits(v),
            ),
          ],
        ),
      );
    },
  );
}

class _Rule extends StatelessWidget {
  const _Rule({super.key, required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.textScalerOf(context).scale(18).clamp(18.0, 26.0);
    return Semantics(
      container: true,
      label: '$label: ${met ? context.l10n.passwordRuleMet : context.l10n.passwordRuleNotMet}',
      excludeSemantics: true,
      child: Row(
        children: [
          AnimatedContainer(
            duration: AtlasMotion.of(context, AtlasMotion.fast),
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: met ? context.palette.success : null,
              border: met ? null : Border.all(color: context.palette.textSecondary, width: 1.5),
            ),
            child: met
                ? Center(
                    child: LucideIcon(LucideGlyph.check, size: size * 0.7, color: context.palette.onAccent),
                  )
                : null,
          ),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
            ),
          ),
        ],
      ),
    );
  }
}
