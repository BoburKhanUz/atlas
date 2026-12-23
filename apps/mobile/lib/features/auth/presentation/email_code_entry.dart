import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/widgets/code_boxes.dart';
import '../../../core/widgets/resend_code_link.dart';
import '../providers.dart';
import 'email_code_state.dart';

/// The six boxes of an e-mailed code, the server's refusal under them in
/// red and "Kodni qayta yuborish" with its countdown (the owner's mockups
/// `design/m8-email-code.jpg`, `design/m8-password-reset-code.jpg`), shared
/// by registration's code screen and the password reset's.
class EmailCodeEntry extends ConsumerWidget {
  const EmailCodeEntry({
    super.key,
    required this.step,
    required this.controller,
    required this.enabled,
    required this.onEdited,
    required this.onResend,
    this.onSubmitted,
  });

  final EmailCodeState step;
  final TextEditingController controller;

  /// Typing and asking for a new code are off while a request runs.
  final bool enabled;
  final VoidCallback onEdited;
  final VoidCallback onResend;
  final VoidCallback? onSubmitted;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final EmailCodeState(:codeRejected, :error, :resendAt) = step;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CodeBoxes(
          fieldKey: const Key('emailCode.field'),
          controller: controller,
          label: context.l10n.codeEmailLabel,
          rejected: codeRejected,
          enabled: enabled,
          onChanged: (_) => onEdited(),
          onSubmitted: onSubmitted == null ? null : (_) => onSubmitted!(),
        ),
        if (codeRejected && error != null) CodeRejectedMessage(error, textKey: const Key('emailCode.rejected')),
        const SizedBox(height: AtlasSpacing.sm),
        ResendCodeLink(
          key: const Key('emailCode.resend'),
          resendAt: resendAt,
          now: ref.read(emailCodeClockProvider),
          onResend: enabled ? onResend : null,
        ),
      ],
    );
  }
}
