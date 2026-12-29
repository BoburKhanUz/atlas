import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/navigation/routes.dart';
import '../features/profile/presentation/telegram_link_flow.dart';
import '../features/profile/providers.dart';

/// Brings the user back to the code step when the phone ended the app while
/// they were in Telegram getting the code (TG3): once, when the tabs first
/// show, if a linking that has not expired was left. Telegram itself is not
/// opened again.
class TelegramLinkResumer extends ConsumerStatefulWidget {
  const TelegramLinkResumer({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<TelegramLinkResumer> createState() => _TelegramLinkResumerState();
}

class _TelegramLinkResumerState extends ConsumerState<TelegramLinkResumer> {
  @override
  void initState() {
    super.initState();
    unawaited(_resume());
  }

  Future<void> _resume() async {
    await ref.read(telegramLinkFlowProvider.notifier).restored;
    if (!mounted || ref.read(telegramLinkFlowProvider).step != TelegramLinkStep.code) return;
    final router = GoRouter.of(context);
    if (router.state.matchedLocation == AtlasRoutes.profileTelegram) return;
    unawaited(router.push(AtlasRoutes.profileTelegram));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
