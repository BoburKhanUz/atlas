import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../app_policy/providers.dart';
import 'contact_channel.dart';

/// The server stopped sending [channel]'s codes while the user is on one of
/// its screens (a FEATURE_DISABLED answer, or the version check): [leave]
/// takes them away, told [message] (docs/plan/M8.md, story 14). Call from the
/// screen's build; only the screen on top acts, as the first step stays under
/// the code step.
void leaveWhenSwitchedOff(
  BuildContext context,
  WidgetRef ref,
  ContactChannel channel, {
  required String message,
  required VoidCallback leave,
}) {
  ref.listen(featureSwitchesProvider.select((f) => f.isOn(channel.feature)), (wasOn, on) {
    if (on || wasOn != true || !context.mounted) return;
    if (!(ModalRoute.isCurrentOf(context) ?? true)) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    leave();
  });
}
