import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../app_policy/providers.dart';

/// The owner switched SMS off (`features.smsSignIn`, which also governs
/// linking a number) while the user is on a phone screen (a FEATURE_DISABLED
/// answer, or the version check): back to [to], told [message] (docs/plan/M8.md, story 14). Call from the screen's build;
/// only the screen on top acts, as the phone step stays under the code step.
void leaveWhenSmsSwitchedOff(BuildContext context, WidgetRef ref, {required String message, required String to}) {
  ref.listen(featureSwitchesProvider.select((f) => f.smsSignIn), (wasOn, on) {
    if (on || wasOn != true || !context.mounted) return;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    context.go(to);
  });
}
