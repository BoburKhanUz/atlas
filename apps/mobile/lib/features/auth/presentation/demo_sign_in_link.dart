import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';

/// "Demo hisob bilan kirish", the last line of the sign-in screens while the
/// owner has the store reviewers' sign-in on (docs/plan/RV-store-reviewers.md);
/// nothing at any other time. It is plain to see: the stores refuse an app
/// with a hidden way in.
class DemoSignInLink extends ConsumerWidget {
  const DemoSignInLink({super.key, this.enabled = true});

  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(featureSwitchesProvider.select((f) => f.demoSignIn))) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AtlasSpacing.xs),
      child: Center(
        child: TextButton(
          key: const Key('demo.open'),
          onPressed: enabled ? () => context.push(AtlasRoutes.demoSignIn) : null,
          style: TextButton.styleFrom(
            foregroundColor: context.palette.textSecondary,
            minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
            textStyle: Theme.of(context).textTheme.bodyMedium?.copyWith(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          child: Text(context.l10n.demoSignInLink, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}
