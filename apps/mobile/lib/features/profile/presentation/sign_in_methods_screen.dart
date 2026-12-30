import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../providers.dart';
import 'sign_out_others_card.dart';

/// "Kirish usullari" in the profile (docs/plan/AU-one-sign-in.md): the phone
/// number and the e-mail address the account signs in with, each with what
/// can be done about it: link one, change it, or confirm an address never
/// confirmed. An action shows only while the server can send that code; until
/// it has said so, the page says that instead of showing the cards. A
/// method cannot be taken away, so an account never loses its way in. Under
/// them, signing out of the other devices (AP).
class SignInMethodsScreen extends ConsumerWidget {
  const SignInMethodsScreen({super.key});

  /// The ways this page links; Telegram is not one of them.
  static const ways = [AppFeature.smsSignIn, AppFeature.emailSignIn];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(profileProvider);
    final features = ref.watch(featureSwitchesProvider);
    final check = ref.watch(featureCheckProvider);
    void askAgain() => unawaited(ref.read(featureSwitchesProvider.notifier).recheckSignIn(ways: ways, now: true));
    // Until the server has said which codes it can send, the cards would
    // have no actions and no reason why.
    final failure = s.profile == null ? s.failure : check.failure;
    void retry() {
      if (s.profile == null) unawaited(ref.read(profileProvider.notifier).refresh());
      if (!check.known) askAgain();
    }

    final l = context.l10n;
    return Scaffold(
      backgroundColor: context.palette.background,
      body: DecoratedBox(
        decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(
                title: l.signInMethodsTitle,
                backKey: const Key('signInMethods.back'),
                onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profile),
              ),
              Expanded(
                child: switch (s.profile) {
                  final p? when check.known => FadedEdges(
                    child: ListView(
                      padding: EdgeInsets.fromLTRB(
                        AtlasSpacing.screen,
                        AtlasSpacing.lg,
                        AtlasSpacing.screen,
                        AtlasSpacing.xl + MediaQuery.paddingOf(context).bottom,
                      ),
                      children: [
                        if (check.failure case final f? when !(features.smsSignIn && features.emailSignIn))
                          RefreshFailedBanner(message: f.userMessage, onRetry: askAgain),
                        Text(
                          l.signInMethodsIntro,
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
                        ),
                        const SizedBox(height: AtlasSpacing.md),
                        _MethodCard(
                          channel: ContactChannel.phone,
                          glyph: LucideGlyph.smartphone,
                          label: l.profilePhone,
                          contact: p.phone,
                          canSend: features.isOn(ContactChannel.phone.feature),
                          open: AtlasRoutes.profilePhone,
                        ),
                        const SizedBox(height: AtlasCards.gap),
                        _MethodCard(
                          channel: ContactChannel.email,
                          glyph: LucideGlyph.mail,
                          label: l.authEmail,
                          contact: p.email,
                          unconfirmed: p.emailUnconfirmed,
                          canSend: features.isOn(ContactChannel.email.feature),
                          open: AtlasRoutes.profileEmail,
                        ),
                        const SizedBox(height: AtlasSpacing.lg),
                        const SignOutOthersCard(),
                      ],
                    ),
                  ),
                  _ when failure is NoNetworkFailure => OfflineStateView(onRetry: retry),
                  _ when failure != null => ErrorStateView(
                    key: const Key('signInMethods.error'),
                    message: failure.userMessage,
                    onRetry: retry,
                  ),
                  _ => const LoadingView(key: Key('signInMethods.loading')),
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One way to sign in: its name, the number or the address (or "Ulanmagan"),
/// and its actions under it, so a long address and large text have room.
class _MethodCard extends StatelessWidget {
  const _MethodCard({
    required this.channel,
    required this.glyph,
    required this.label,
    required this.contact,
    this.unconfirmed = false,
    required this.canSend,
    required this.open,
  });

  final ContactChannel channel;
  final LucideGlyph glyph;
  final String label;
  final String? contact;

  /// The address was never confirmed: said under it, with "Tasdiqlash".
  final bool unconfirmed;

  /// The server can send this method's codes now.
  final bool canSend;

  /// The route that links or changes it.
  final String open;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final p = context.palette;
    final l = context.l10n;
    final contact = this.contact;
    final keys = 'signInMethods.${channel.name}';
    return LooklyCard(
      key: Key(keys),
      padding: EdgeInsets.fromLTRB(
        AtlasSpacing.md,
        AtlasSpacing.md,
        AtlasSpacing.md,
        // An action's own 48 pt already leaves room under it.
        canSend ? AtlasSpacing.xxs : AtlasSpacing.md,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: p.accentSoft, borderRadius: BorderRadius.circular(12)),
            child: Center(child: LucideIcon(glyph, size: 22, color: p.accent)),
          ),
          const SizedBox(width: AtlasSpacing.xs),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  // In line with the action's own side padding.
                  padding: const EdgeInsets.only(left: AtlasSpacing.xxs),
                  child: MergeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: text.bodyMedium?.copyWith(color: p.textSecondary)),
                        Text(
                          contact == null ? l.signInMethodNone : channel.shown(contact),
                          key: Key('$keys.value'),
                          semanticsLabel: contact == null || channel == ContactChannel.phone ? null : contact,
                          style: text.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: contact == null ? p.textSecondary : p.ink,
                          ),
                        ),
                        if (unconfirmed)
                          // One word: whole at large text too.
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              l.signInMethodUnconfirmed,
                              key: Key('$keys.unconfirmed'),
                              style: text.bodyMedium?.copyWith(color: p.warning, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (canSend)
                  Wrap(
                    spacing: AtlasSpacing.md,
                    children: [
                      for (final (name, action, route) in [
                        if (unconfirmed) ('confirm', l.phoneLinkConfirm, AtlasRoutes.profileEmailConfirm),
                        ('change', contact == null ? l.signInMethodLink : l.signInMethodChange, open),
                      ])
                        MergeSemantics(
                          child: Semantics(
                            // Two cards have the same words: a screen reader
                            // hears which method each is about.
                            hint: label,
                            child: AuthTextLink(
                              key: Key('$keys.$name'),
                              label: action,
                              tight: true,
                              onPressed: () => context.push(route),
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
