import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/format/app_date.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/links/link_launcher.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_notice.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/telegram_link.dart';
import '../providers.dart';
import 'method_proof_flow.dart' show openMethodProof;
import 'telegram_link_controller.dart';
import 'telegram_link_flow.dart';
import 'telegram_link_steps.dart';
import 'telegram_notices_card.dart';

/// "Telegram" in the profile (docs/plan/TG-telegram-bot.md, TG3): links the
/// user's Telegram account, unlinks it, and chooses what the bot sends to it.
/// One page that shows how the account stands, and while an account is being
/// linked, the step it is at.
///
/// While the owner has the notifications switched off, nothing can be linked;
/// an account linked before is still shown, with the choice to unlink it.
class TelegramScreen extends ConsumerStatefulWidget {
  const TelegramScreen({super.key});

  @override
  ConsumerState<TelegramScreen> createState() => _TelegramScreenState();
}

class _TelegramScreenState extends ConsumerState<TelegramScreen> {
  late final AppLifecycleListener _lifecycle;
  Timer? _deadline;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _watchDeadline();
        // The bot may have been unblocked in Telegram meanwhile.
        if (ref.read(telegramLinkFlowProvider).step == null) _refresh();
      },
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refresh();
      _watchDeadline();
    });
  }

  @override
  void dispose() {
    _deadline?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  void _refresh() => unawaited(ref.read(telegramLinkProvider.notifier).refresh());

  void _watchDeadline() {
    if (!mounted) return;
    final flow = ref.read(telegramLinkFlowProvider.notifier)..checkDeadline();
    _deadline?.cancel();
    // A code is checked past the deadline: looked at again after it.
    if (flow.timeLeft() case final left? when left > Duration.zero) _deadline = Timer(left, _watchDeadline);
  }

  /// Reads out the title of the [step] now shown: no page opened.
  void _announce(TelegramLinkStep? step) {
    if (step == null) return;
    unawaited(
      SemanticsService.sendAnnouncement(View.of(context), telegramStepTitle(context, step), Directionality.of(context)),
    );
  }

  Future<void> _verify(String code) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    if (!await ref.read(telegramLinkFlowProvider.notifier).verify(code)) return;
    unawaited(HapticFeedback.lightImpact());
    messenger.showSnackBar(SnackBar(content: Text(l.telegramLinked)));
  }

  Future<void> _unlink() async {
    final messenger = ScaffoldMessenger.of(context);
    final l = context.l10n;
    final sure = await showDialog<bool>(
      context: context,
      barrierColor: context.palette.scrim,
      builder: (_) => LooklyConfirmDialog(
        title: l.telegramUnlinkTitle,
        message: l.telegramUnlinkBody,
        confirmLabel: l.telegramUnlink,
        confirmKey: const Key('telegram.confirmUnlink'),
        destructive: true,
      ),
    );
    if (sure != true || !mounted) return;
    // What was said about a linking no longer applies.
    ref.read(telegramLinkFlowProvider.notifier).discard();
    final (:unlinked, :error) = await ref.read(telegramLinkProvider.notifier).unlink();
    final said = unlinked ? l.telegramUnlinked : error;
    if (said != null) messenger.showSnackBar(SnackBar(content: Text(said)));
  }

  @override
  Widget build(BuildContext context) {
    openMethodProof(context, ref);
    ref
      ..listen(telegramLinkFlowProvider.select((f) => (f.attempt?.deadline, f.busy)), (_, _) => _watchDeadline())
      ..listen(telegramLinkFlowProvider.select((f) => f.step), (_, step) => _announce(step));
    final flow = ref.watch(telegramLinkFlowProvider);
    final notifier = ref.read(telegramLinkFlowProvider.notifier);
    return PopScope(
      // Back from a step ends the linking and shows how the account stands;
      // leaving the page gives up one that is still being asked for.
      canPop: flow.step == null,
      onPopInvokedWithResult: (didPop, _) {
        // Not at once when the page goes: a redirect takes it away while the
        // tree is being built, when a provider cannot change.
        if (didPop) {
          scheduleMicrotask(notifier.discard);
        } else if (!flow.busy) {
          notifier.discard();
        }
      },
      child: switch (flow.step) {
        TelegramLinkStep.code => TelegramCodeStep(onSubmit: _verify),
        TelegramLinkStep.over || TelegramLinkStep.inUse => TelegramLinkEnded(step: flow.step!),
        null => _account(context, flow),
      },
    );
  }

  Widget _account(BuildContext context, TelegramLinkFlowState flow) {
    final s = ref.watch(telegramLinkProvider);
    final check = ref.watch(featureCheckProvider);
    final on = ref.watch(featureSwitchesProvider.select((f) => f.telegramNotifications));
    final l = context.l10n;
    // Whether one can be linked is known only once the server has said so.
    final failure = s.link == null ? s.failure : check.failure;
    void retry() {
      if (s.link == null) _refresh();
      if (!check.known) {
        final switches = ref.read(featureSwitchesProvider.notifier);
        unawaited(switches.recheckSignIn(ways: const [AppFeature.telegramNotifications], now: true));
      }
    }

    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: l.telegramTitle,
                backKey: const Key('telegram.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: switch (s.link) {
                  final link? when link.linked || check.known => FadedEdges(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AtlasSpacing.screen,
                        AtlasSpacing.lg,
                        AtlasSpacing.screen,
                        AtlasSpacing.xl + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        if (s.failure case final f?) RefreshFailedBanner(message: f.userMessage, onRetry: _refresh),
                        if (link.linked)
                          ..._linked(context, s, link, flow, off: check.known && !on)
                        else
                          ..._notLinked(context, link, flow, on: on),
                      ],
                    ),
                  ),
                  _ when failure is NoNetworkFailure => OfflineStateView(onRetry: retry),
                  _ when failure != null => ErrorStateView(
                    key: const Key('telegram.loadError'),
                    message: failure.userMessage,
                    onRetry: retry,
                  ),
                  _ => const LoadingView(key: Key('telegram.loading')),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _notLinked(BuildContext context, TelegramLink link, TelegramLinkFlowState flow, {required bool on}) {
    final l = context.l10n;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    final signsIn = ref.watch(featureSwitchesProvider.select((f) => f.telegramSignIn));
    return [
      _AccountCard(
        value: l.signInMethodNone,
        linked: false,
        children: [
          const SizedBox(height: AtlasSpacing.xs),
          _besideAction(
            Text(
              [l.telegramLinkIntro, if (signsIn) l.telegramLinkSignsIn].join(' '),
              style: text.bodyMedium?.copyWith(color: p.textSecondary),
            ),
          ),
        ],
      ),
      const SizedBox(height: AtlasCards.gap),
      if (link.offered.isNotEmpty) ...[TelegramOffers(link.offered), const SizedBox(height: AtlasSpacing.md)],
      if (!on) ...[
        LooklyNotice(key: const Key('telegram.off'), message: l.telegramLinkOff, glyph: LucideGlyph.info),
        const SizedBox(height: AtlasSpacing.md),
      ],
      if (flow.error case final error?) AuthNotice(key: const Key('telegram.error'), message: error),
      LooklyPillButton(
        tapKey: const Key('telegram.link'),
        label: l.telegramLinkStart,
        glyph: LucideGlyph.send,
        large: true,
        expand: true,
        loading: flow.starting,
        onPressed: on ? () => unawaited(ref.read(telegramLinkFlowProvider.notifier).start()) : null,
      ),
      if (on) ...[
        const SizedBox(height: AtlasSpacing.sm),
        Text(
          l.telegramLinkCodeLine,
          textAlign: TextAlign.center,
          style: text.bodyMedium?.copyWith(color: p.textSecondary),
        ),
      ],
    ];
  }

  List<Widget> _linked(
    BuildContext context,
    TelegramLinkState s,
    TelegramLink link,
    TelegramLinkFlowState flow, {
    required bool off,
  }) {
    final l = context.l10n;
    final p = context.palette;
    final text = Theme.of(context).textTheme;
    return [
      if (flow.error case final error?) AuthNotice(key: const Key('telegram.error'), message: error),
      _AccountCard(
        value: l.telegramLinkedValue,
        linked: true,
        since: link.since,
        children: [
          if (s.unlinking)
            const _Unlinking()
          else if (link.canUnlink)
            AuthTextLink(key: const Key('telegram.unlink'), label: l.telegramUnlink, tight: true, onPressed: _unlink)
          else ...[
            const SizedBox(height: AtlasSpacing.xs),
            _besideAction(
              Text(
                l.telegramOnlySignIn,
                key: const Key('telegram.onlySignIn'),
                style: text.bodyMedium?.copyWith(color: p.textSecondary),
              ),
            ),
            AuthTextLink(
              key: const Key('telegram.signInMethods'),
              label: l.signInMethodsTitle,
              tight: true,
              onPressed: () async {
                await context.push(AtlasRoutes.profileSignInMethods);
                if (mounted) _refresh();
              },
            ),
          ],
        ],
      ),
      const SizedBox(height: AtlasCards.gap),
      if (link.blocked) ...[_BlockedNotice(bot: link.bot), const SizedBox(height: AtlasCards.gap)],
      // Nothing is sent while the owner has them off or the bot is down, also
      // when there are kinds to choose.
      if (off || link.offered.isEmpty) ...[
        LooklyNotice(key: const Key('telegram.noNotices'), message: l.telegramNoticesOff, glyph: LucideGlyph.info),
        if (link.offered.isNotEmpty) const SizedBox(height: AtlasCards.gap),
      ],
      if (link.offered.isNotEmpty)
        if (s.settings case final settings?)
          TelegramNoticesCard(offered: link.offered, settings: settings, enabled: !s.unlinking),
    ];
  }
}

/// In line with an action's own side padding.
Widget _besideAction(Widget child) => Padding(
  padding: const EdgeInsets.only(left: AtlasSpacing.xxs),
  child: child,
);

/// The Telegram account as "Kirish usullari" shows a way to sign in: its
/// name, whether it is linked, and under it what can be done.
class _AccountCard extends StatelessWidget {
  const _AccountCard({required this.value, required this.linked, this.since, required this.children});

  final String value;
  final bool linked;
  final DateTime? since;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    return LooklyCard(
      key: const Key('telegram.account'),
      padding: EdgeInsets.fromLTRB(
        AtlasSpacing.md,
        AtlasSpacing.md,
        AtlasSpacing.md,
        // An action's own 48 pt already leaves room under it.
        linked ? AtlasSpacing.xxs : AtlasSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
            child: Center(child: LucideIcon(LucideGlyph.send, size: 22, color: p.accent)),
          ),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _besideAction(
                  MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(context.l10n.telegramTitle, style: text.bodyMedium?.copyWith(color: p.textSecondary)),
                        Text(
                          value,
                          key: const Key('telegram.value'),
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: linked ? p.ink : p.textSecondary,
                          ),
                        ),
                        if (since case final since?)
                          Text(
                            context.l10n.telegramLinkedSince(fullDate(since.toLocal())),
                            style: text.bodyMedium?.copyWith(color: p.textSecondary),
                          ),
                      ],
                    ),
                  ),
                ),
                ...children,
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// In place of "Uzish" while the server unlinks, as tall as it.
class _Unlinking extends StatelessWidget {
  const _Unlinking();

  @override
  Widget build(BuildContext context) => SizedBox(
    key: const Key('telegram.unlinking'),
    height: 48,
    child: _besideAction(
      Align(
        alignment: Alignment.centerLeft,
        child: SizedBox.square(
          dimension: 20,
          child: CircularProgressIndicator(
            strokeWidth: 2,
            color: context.palette.accent,
            semanticsLabel: context.l10n.wardrobeLoading,
          ),
        ),
      ),
    ),
  );
}

/// The bot cannot write to the user: so nothing comes, and the way to it.
class _BlockedNotice extends ConsumerWidget {
  const _BlockedNotice({required this.bot});
  final Uri? bot;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = context.l10n;
    Future<void> open(Uri bot) async {
      final messenger = ScaffoldMessenger.of(context);
      if (await openLink(ref.read(linkLauncherProvider), bot)) return;
      messenger.showSnackBar(SnackBar(content: Text(l.telegramBotNotOpened)));
    }

    return LooklyNotice(
      key: const Key('telegram.blocked'),
      message: l.telegramBlocked,
      actions: [
        if (bot case final bot?)
          LooklyNoticeAction(
            key: const Key('telegram.openBot'),
            label: l.telegramOpenBot,
            glyph: LucideGlyph.send,
            onPressed: () => unawaited(open(bot)),
          ),
      ],
    );
  }
}
