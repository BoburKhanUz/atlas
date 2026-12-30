import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/network/failure_words.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';

/// "Boshqa qurilmalardan chiqish" on "Kirish usullari"
/// (docs/plan/AP-account-protection.md): ends every other session of the
/// account, after a question that says so, and says how it went.
class SignOutOthersCard extends ConsumerStatefulWidget {
  const SignOutOthersCard({super.key});

  @override
  ConsumerState<SignOutOthersCard> createState() => _SignOutOthersCardState();
}

class _SignOutOthersCardState extends ConsumerState<SignOutOthersCard> {
  bool _busy = false;
  bool _done = false;
  String? _error;

  Future<void> _signOut() async {
    final l = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: l.signOutOthersTitle,
        message: l.signOutOthersBody,
        confirmLabel: l.signOutOthersConfirm,
        confirmKey: const Key('signOutOthers.confirm'),
        destructive: true,
      ),
    );
    if (sure != true || !mounted) return;
    setState(() {
      _busy = true;
      _done = false;
      _error = null;
    });
    String? error;
    try {
      await ref.read(accountProtectionRepositoryProvider).signOutOthers();
    } catch (e, stack) {
      final f = failureOf(e, stack);
      AppLog.info('other devices not signed out: ${f.describe()}');
      error = f.tooManyTriesMessage ?? f.userMessage;
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _done = error == null;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return LooklyCard(
      padding: const EdgeInsets.all(AtlasSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l.signOutOthersIntro,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
          ),
          const SizedBox(height: AtlasSpacing.md),
          if (_error case final error?) AuthNotice(key: const Key('signOutOthers.error'), message: error),
          if (_done)
            Padding(
              padding: const EdgeInsets.only(bottom: AtlasSpacing.md),
              child: Semantics(
                key: const Key('signOutOthers.done'),
                liveRegion: true,
                container: true,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    LucideIcon(LucideGlyph.check, size: 20, color: context.palette.ink),
                    const SizedBox(width: AtlasSpacing.sm),
                    Expanded(
                      child: Text(
                        l.signOutOthersDone,
                        style: TextStyle(color: context.palette.ink, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          LooklyPillButton(
            tapKey: const Key('signOutOthers'),
            label: l.signOutOthers,
            large: true,
            expand: true,
            loading: _busy,
            onPressed: _signOut,
          ),
        ],
      ),
    );
  }
}
