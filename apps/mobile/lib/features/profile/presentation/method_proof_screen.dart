import 'dart:async';

import 'package:flutter/services.dart' show HapticFeedback;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/contact_code/code_entry_view.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_code_flow.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/support/support_contacts.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../data/account_protection_repository.dart';
import '../providers.dart';
import 'method_proof_flow.dart';

/// "Bu siz ekaningizni tasdiqlang" (docs/plan/AP-account-protection.md):
/// before a way to sign in changes, a code to a confirmed number or address
/// of the account, which the user picks; then the change that waited goes on
/// by itself ([MethodProofGate]). With nowhere to send one, what to do.
class MethodProofScreen extends ConsumerStatefulWidget {
  const MethodProofScreen({super.key});

  @override
  ConsumerState<MethodProofScreen> createState() => _MethodProofScreenState();
}

class _MethodProofScreenState extends ConsumerState<MethodProofScreen> {
  late final MethodProofGate _gate;
  late Future<MethodProofOptions> _options;
  bool _leaving = false;

  /// The way whose code is being typed; null at the choice.
  ContactChannel? _channel;

  @override
  void initState() {
    super.initState();
    _gate = ref.read(methodProofGateProvider.notifier);
    _read();
  }

  @override
  void dispose() {
    // Left without a proof, or taken away by a redirect; after one, [_proven]
    // answers. Not at once: the tree may be being built.
    final gate = _gate;
    if (!_leaving) scheduleMicrotask(() => gate.answer(proven: false));
    super.dispose();
  }

  void _read() {
    final options = _options = ref.read(accountProtectionRepositoryProvider).proof();
    // Proven meanwhile, or nothing to prove any more.
    unawaited(
      options.then((o) {
        if (mounted && !o.required) unawaited(_proven());
      }, onError: (_) {}),
    );
  }

  /// Back on the page of the change, which then goes on: closed first, so
  /// that what the change opens is on top.
  Future<void> _proven() async {
    if (_leaving) return;
    _leaving = true;
    final gate = _gate;
    _back();
    await WidgetsBinding.instance.endOfFrame;
    gate.answer(proven: true);
  }

  void _back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.profileSignInMethods);

  Future<void> _ask(ContactChannel channel) async {
    final outcome = await ref.read(methodProofFlowProvider(channel).notifier).ask();
    if (mounted && outcome != CodeRequestOutcome.refused) setState(() => _channel = channel);
  }

  @override
  Widget build(BuildContext context) {
    for (final channel in ContactChannel.values) {
      ref.listen(methodProofFlowProvider(channel).select((s) => s.step), (_, step) {
        if (step != ContactCodeStep.done) return;
        unawaited(HapticFeedback.lightImpact());
        unawaited(_proven());
      });
    }
    if (_channel case final channel?) {
      return PopScope(
        // Back from the code: the choice.
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop && !ref.read(methodProofFlowProvider(channel)).busy) setState(() => _channel = null);
        },
        child: CodeEntryView(
          flow: methodProofFlowProvider(channel),
          submitLabel: context.l10n.phoneLinkConfirm,
          changeable: false,
          onChangeContact: () => setState(() => _channel = null),
        ),
      );
    }
    return FutureBuilder(
      future: _options,
      builder: (context, read) => switch (read) {
        AsyncSnapshot(connectionState: != ConnectionState.done) ||
        AsyncSnapshot(
          data: MethodProofOptions(required: false),
        ) => const _Plain(child: LoadingView(key: Key('methodProof.loading'))),
        AsyncSnapshot(:final data?) => _choice(context, data),
        AsyncSnapshot(error: NoNetworkFailure()) => _Plain(child: OfflineStateView(onRetry: () => setState(_read))),
        AsyncSnapshot(:final error) => _Plain(
          child: ErrorStateView(
            key: const Key('methodProof.error'),
            message: error is ApiFailure ? error.userMessage : context.l10n.methodProofNone,
            onRetry: () => setState(_read),
          ),
        ),
      },
    );
  }

  Widget _choice(BuildContext context, MethodProofOptions options) {
    final l = context.l10n;
    final flows = {for (final c in ContactChannel.values) c: ref.watch(methodProofFlowProvider(c))};
    final busy = flows.values.any((s) => s.busy);
    final contacts = options.contacts;
    final failed = flows.values.where((s) => s.error != null).firstOrNull;
    return PopScope(
      canPop: !busy,
      child: AuthFormScaffold(
        header: AuthLogoHeader(logoKey: const Key('methodProof.logo'), onBack: busy ? null : _back),
        leading: const AuthIllustration(LucideGlyph.messageCircle, pictureKey: Key('methodProof.illustration')),
        title: l.methodProofTitle,
        subtitle: contacts.isNotEmpty
            ? l.methodProofIntro
            : options.telegram
            ? l.methodProofTelegram
            : l.methodProofNone,
        notice: failed == null
            ? null
            : AuthNotice(
                key: const Key('methodProof.refused'),
                message: failed.error!,
                tone: failed.switchedOff ? AuthNoticeTone.info : AuthNoticeTone.error,
              ),
        children: [
          for (final MapEntry(key: channel, value: contact) in contacts.entries) ...[
            _Way(
              channel: channel,
              contact: contact,
              busy: flows[channel]!.busy,
              onPressed: busy || flows[channel]!.switchedOff ? null : () => _ask(channel),
            ),
            const SizedBox(height: AtlasCards.gap),
          ],
          if (contacts.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.sm),
              child: Text(
                options.telegram ? l.methodProofLostTelegram : l.methodProofLost,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: context.palette.textSecondary),
              ),
            ),
          // With Telegram linked the way on is to sign in through it.
          if (!options.telegram) const SupportContactLinks(keyPrefix: 'methodProof.support'),
        ],
      ),
    );
  }
}

/// One confirmed number or address, whole, and the button that sends the code
/// to it.
class _Way extends StatelessWidget {
  const _Way({required this.channel, required this.contact, required this.busy, required this.onPressed});

  final ContactChannel channel;
  final String contact;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l = context.l10n;
    return LooklyCard(
      padding: const EdgeInsets.all(AtlasSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            channel.shown(contact),
            key: Key('methodProof.${channel.name}.contact'),
            semanticsLabel: channel == ContactChannel.email ? contact : null,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
          ),
          const SizedBox(height: AtlasSpacing.sm),
          LooklyPillButton(
            tapKey: Key('methodProof.${channel.name}'),
            label: switch (channel) {
              ContactChannel.phone => l.methodProofByPhone,
              ContactChannel.email => l.methodProofByEmail,
            },
            expand: true,
            loading: busy,
            onPressed: onPressed,
          ),
        ],
      ),
    );
  }
}

/// The page before the choice is known.
class _Plain extends StatelessWidget {
  const _Plain({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: context.palette.background,
    body: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.screen),
            child: AuthLogoHeader(
              onBack: () => context.canPop() ? context.pop() : context.go(AtlasRoutes.profileSignInMethods),
            ),
          ),
          Expanded(child: child),
        ],
      ),
    ),
  );
}
