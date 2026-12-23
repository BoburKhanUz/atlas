import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/palette.dart';
import '../../../core/design/theme.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/phone/leave_when_switched_off.dart';
import '../../../core/phone/phone_code_flow.dart';
import '../../../core/phone/phone_entry_view.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_block_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../providers.dart';
import 'phone_sign_in_art.dart';
import 'sign_in_options.dart';
import 'signed_out_notice.dart';

/// The phone sign-in's first step, laid out as the owner's mockup
/// `design/m8-phone-sign-in.jpg`: on one even lilac-white page, the
/// Lookly logo, the phone picture, "Telefon raqam bilan kirish" and the line
/// under it, the number after `+998 ⌄`, "Kod olish", "yoki", "Email bilan
/// kirish" and the legal line. While SMS sign-in is on it is the first screen
/// (R3), so it has no back button, and it says why the user is signed out as
/// the e-mail sign-in does.
class PhoneSignInScreen extends ConsumerWidget {
  const PhoneSignInScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    leaveWhenSmsSwitchedOff(context, ref, message: PhoneCodeFlow.switchedOffMessage, to: AtlasRoutes.login);
    return PhoneEntryView(
      flow: phoneSignInFlowProvider,
      notice: signedOutNotice(ref, supportKeyPrefix: 'phone.support'),
      onCodeStep: () => context.go(AtlasRoutes.phoneSignInCode),
      layout: (context, parts) => _Page(parts: parts),
    );
  }
}

class _Page extends StatelessWidget {
  const _Page({required this.parts});

  final PhoneEntryParts parts;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final compact = AuthFormScaffold.compact(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AtlasTheme.overlayOf(context.palette),
      child: Scaffold(
        backgroundColor: context.palette.signInGround,
        // The backdrop fills the screen, however short the page is.
        body: SizedBox.expand(
          child: DecoratedBox(
            key: const Key('phone.backdrop'),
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
                        Center(child: PhoneSignInArt(size: compact ? 76 : 104)),
                        // The mockup sets the title close under the picture.
                        const SizedBox(height: AtlasSpacing.xxs - 2),
                        FittedTitle(
                          context.l10n.loginWithPhone,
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
                          context.l10n.phoneSmsCode,
                          textAlign: TextAlign.center,
                          style: text.bodyLarge?.copyWith(color: context.palette.signInQuiet, fontSize: 15),
                        ),
                        const SizedBox(height: AtlasSpacing.lg),
                        ?parts.notice,
                        parts.field,
                        const SizedBox(height: AtlasSpacing.md + AtlasSpacing.xxs),
                        LooklyBlockButton(
                          key: const Key('phone.submit'),
                          label: context.l10n.phoneGetCode,
                          loading: parts.busy,
                          onPressed: parts.submit,
                        ),
                        const SignInOrDivider(inset: AtlasSpacing.xl),
                        LooklyBlockButton(
                          key: const Key('phone.toEmail'),
                          label: context.l10n.phoneWithEmail,
                          glyph: LucideGlyph.mail,
                          outlined: true,
                          onPressed: parts.busy ? null : () => context.go(AtlasRoutes.login),
                        ),
                        const SizedBox(height: AtlasSpacing.sm),
                        // Narrower than the buttons, so it breaks as in the mockup.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 250),
                            child: PhoneSignInLegalLine(
                              key: const Key('phone.legal'),
                              onOpen: (kind) => context.push(AtlasRoutes.legal(kind)),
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
