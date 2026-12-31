import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';

/// The button that starts a sign-in through Telegram, opens the bot and shows
/// the code step; when it could not start, why, right above it (key
/// `telegram.start`, `telegram.error`).
class TelegramStart extends ConsumerStatefulWidget {
  /// "Telegram orqali kirish" on a first sign-in screen, [outlined] below
  /// another way.
  const TelegramStart({super.key, required this.outlined, this.enabled = true}) : again = false;

  /// "Yangi kod olish" where an attempt ended.
  const TelegramStart.again({super.key}) : again = true, outlined = false, enabled = true;

  final bool again;
  final bool outlined;
  final bool enabled;

  @override
  ConsumerState<TelegramStart> createState() => _TelegramStartState();
}

class _TelegramStartState extends ConsumerState<TelegramStart> {
  String? _error;

  Future<void> _start() async {
    final telegram = ref.read(telegramSignInProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    // The keyboard of the number or the address would send it meanwhile.
    FocusScope.of(context).unfocus();
    setState(() => _error = null);
    final (:started, :error) = await telegram.start();
    if (!mounted) return;
    if (started) {
      if (!widget.again) context.go(AtlasRoutes.telegramSignInCode);
      return unawaited(telegram.open());
    }
    if (error == null) return;
    if (ref.read(featureSwitchesProvider).telegramSignIn) return setState(() => _error = error);
    // Switched off: this button goes, so it is said below the
    // page; a page of Telegram's own is left, and says it itself.
    if (widget.outlined) messenger.showSnackBar(SnackBar(content: Text(error)));
  }

  @override
  Widget build(BuildContext context) {
    final starting = ref.watch(telegramSignInProvider.select((s) => s.starting));
    final l = context.l10n;
    const key = Key('telegram.start');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error case final error?) AuthNotice(key: const Key('telegram.error'), message: error),
        if (widget.again)
          LooklyPillButton(
            key: key,
            label: l.telegramStartAgain,
            glyph: LucideGlyph.send,
            expand: true,
            loading: starting,
            onPressed: _start,
          )
        else
          LooklyPillButton(
            key: key,
            label: l.loginWithTelegram,
            glyph: LucideGlyph.send,
            filled: !widget.outlined,
            accentGlyph: widget.outlined,
            expand: true,
            loading: starting,
            onPressed: widget.enabled ? _start : null,
          ),
      ],
    );
  }
}
