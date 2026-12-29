import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/providers.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/contact_code/contact_entry_view.dart';
import '../../../core/contact_code/leave_when_switched_off.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/theme.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/auth_illustration.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_block_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'phone_sign_in_art.dart';
import 'sign_in_flow.dart' show signInSwitchedOffMessage;
import 'sign_in_options.dart';
import 'signed_out_notice.dart';

/// The server stopped sending [channel]'s codes while the user is signing in
/// with one: on to the other way to sign in, or to the closed screen when
/// there is none. For both steps of the sign-in.
void leaveWhenSignInSwitchedOff(BuildContext context, WidgetRef ref, ContactChannel channel) => leaveWhenSwitchedOff(
  context,
  ref,
  channel,
  message: signInSwitchedOffMessage(channel),
  leave: () {
    final features = ref.read(featureSwitchesProvider);
    context.go(
      features.smsSignIn
          ? AtlasRoutes.phoneSignIn
          : features.emailSignIn
          ? AtlasRoutes.emailSignIn
          : AtlasRoutes.signInClosed,
    );
  },
);

/// The one way into Lookly (docs/plan/AU-one-sign-in.md), laid out as the
/// owner's mockup `design/m8-phone-sign-in.jpg`: on one even lilac-white
/// page, the Lookly logo, a picture, the title and the line under it, the
/// number after `+998 ⌄` or the e-mail address, "Kod olish", then "yoki" and
/// the other way while the server has it, and the legal line. There is no
/// password and no registration: a new number or address makes the account.
/// The phone number comes first while SMS sign-in is on (R3), otherwise the
/// address does; the first screen says why the user is signed out.
class SignInScreen extends ConsumerWidget {
  const SignInScreen({super.key, required this.channel});

  final ContactChannel channel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSignInSwitchedOff(context, ref, channel);
    final features = ref.watch(featureSwitchesProvider);
    final other = switch (channel) {
      ContactChannel.phone => ContactChannel.email,
      ContactChannel.email => ContactChannel.phone,
    };
    final otherOn = features.isOn(other.feature);
    final view = ContactEntryView(
      flow: signInFlowProvider(channel),
      notice: signedOutNotice(ref, supportKeyPrefix: '${channel.name}.support'),
      onCodeStep: () => context.go(switch (channel) {
        ContactChannel.phone => AtlasRoutes.phoneSignInCode,
        ContactChannel.email => AtlasRoutes.emailSignInCode,
      }),
      layout: (context, parts) => _Page(channel: channel, parts: parts, otherOn: otherOn),
    );
    if (channel == ContactChannel.phone) return view;
    // The number is the first screen while SMS sign-in is on: back from the
    // address returns to it instead of leaving the app.
    final busy = ref.watch(signInFlowProvider(channel).select((s) => s.busy));
    return PopScope(
      canPop: !otherOn,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !busy && otherOn) context.go(AtlasRoutes.phoneSignIn);
      },
      child: view,
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.channel, required this.parts, required this.otherOn});

  final ContactChannel channel;
  final ContactEntryParts parts;

  /// The other way to sign in is on: it is offered under "yoki".
  final bool otherOn;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final compact = AuthFormScaffold.compact(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    final l = context.l10n;
    final keys = channel.name;
    final (title, line, picture) = switch (channel) {
      ContactChannel.phone => (l.signInTitle, l.phoneSmsCode, PhoneSignInArt(size: compact ? 76 : 104)),
      ContactChannel.email => (
        l.phoneWithEmail,
        l.emailCodeLine,
        const AuthIllustration(AuthIllustration.envelope, pictureKey: Key('email.illustration')),
      ),
    };
    final (otherKey, otherLabel, otherGlyph, otherRoute) = switch (channel) {
      ContactChannel.phone => ('phone.toEmail', l.phoneWithEmail, LucideGlyph.mail, AtlasRoutes.emailSignIn),
      ContactChannel.email => ('email.toPhone', l.loginWithPhone, LucideGlyph.phone, AtlasRoutes.phoneSignIn),
    };
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AtlasTheme.overlayOf(context.palette),
      child: Scaffold(
        backgroundColor: context.palette.signInGround,
        // The backdrop fills the screen, however short the page is.
        body: SizedBox.expand(
          child: DecoratedBox(
            key: Key('$keys.backdrop'),
            decoration: BoxDecoration(color: context.palette.signInGround),
            child: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  AtlasSpacing.screen,
                  AtlasSpacing.xxs,
                  AtlasSpacing.screen,
                  AtlasSpacing.lg + bottom,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(child: AtlasLogo(size: compact ? 30 : 33)),
                        SizedBox(height: compact ? AtlasSpacing.sm : AtlasSpacing.md + 2),
                        Center(child: picture),
                        // The mockup sets the title close under the picture.
                        const SizedBox(height: AtlasSpacing.xxs - 2),
                        FittedTitle(
                          title,
                          textAlign: TextAlign.center,
                          style: text.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: context.palette.textPrimary,
                            fontSize: 27,
                            letterSpacing: -0.6,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: AtlasSpacing.xs),
                        Text(
                          line,
                          textAlign: TextAlign.center,
                          style: text.bodyLarge?.copyWith(color: context.palette.signInQuiet, fontSize: 15),
                        ),
                        const SizedBox(height: AtlasSpacing.lg),
                        ?parts.notice,
                        parts.field,
                        const SizedBox(height: AtlasSpacing.md + AtlasSpacing.xxs),
                        LooklyBlockButton(
                          key: Key('$keys.submit'),
                          label: l.phoneGetCode,
                          loading: parts.busy,
                          onPressed: parts.submit,
                        ),
                        if (otherOn) ...[
                          const SignInOrDivider(inset: AtlasSpacing.xl),
                          LooklyBlockButton(
                            key: Key(otherKey),
                            label: otherLabel,
                            glyph: otherGlyph,
                            outlined: true,
                            onPressed: parts.busy ? null : () => context.go(otherRoute),
                          ),
                        ],
                        const SizedBox(height: AtlasSpacing.sm),
                        // Narrower than the buttons, so it breaks as in the mockup.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 250),
                            child: SignInLegalLine(
                              key: Key('$keys.legal'),
                              onOpen: parts.busy ? null : (kind) => context.push(AtlasRoutes.legal(kind)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
