import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/app_policy/app_policy.dart';
import '../../../core/contact_code/contact_channel.dart';
import '../../../core/design/palette.dart';
import '../../../core/design/theme.dart';
import '../../../core/design/tokens.dart';
import '../../../core/l10n/l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/widgets/atlas_brand.dart';
import '../../../core/widgets/fitted_title.dart';
import '../../../core/widgets/form_scaffold.dart';
import '../../../core/widgets/lookly_block_button.dart';
import '../../../core/widgets/lucide_icon.dart';
import 'sign_in_options.dart';

/// The first sign-in screen's route while [features] are on: the number, the
/// address, Telegram alone, or the closed screen.
String firstSignInRoute(AppFeatures features) => switch (features) {
  AppFeatures(smsSignIn: true) => AtlasRoutes.phoneSignIn,
  AppFeatures(emailSignIn: true) => AtlasRoutes.emailSignIn,
  AppFeatures(telegramSignIn: true) => AtlasRoutes.telegramSignIn,
  _ => AtlasRoutes.signInClosed,
};

/// The layout of every first step of the sign-in (the owner's mockup
/// `design/m8-phone-sign-in.jpg`): on one even lilac-white page, the Lookly
/// logo, a [picture], the [title] and the [line] under it, the way itself
/// ([body]), then "yoki" and the [others] while there are any, and the legal
/// line. [keys] starts the widget keys.
class SignInPage extends StatelessWidget {
  const SignInPage({
    super.key,
    required this.keys,
    required this.picture,
    required this.title,
    required this.line,
    required this.body,
    required this.others,
    required this.busy,
  });

  /// A short screen or large text: a smaller picture.
  static bool compact(BuildContext context) => AuthFormScaffold.compact(context);

  final String keys;
  final Widget picture;
  final String title;
  final String line;
  final List<Widget> body;

  /// The other ways to sign in, one button each.
  final List<Widget> others;

  /// A request runs: the legal links do nothing, as its answer would close
  /// the document under the reader.
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final compact = SignInPage.compact(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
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
                        ...body,
                        if (others.isNotEmpty) const SignInOrDivider(inset: AtlasSpacing.xl),
                        for (final (i, other) in others.indexed) ...[
                          if (i > 0) const SizedBox(height: AtlasSpacing.sm),
                          other,
                        ],
                        const SizedBox(height: AtlasSpacing.sm),
                        // Narrower than the buttons, so it breaks as in the mockup.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 250),
                            child: SignInLegalLine(
                              key: Key('$keys.legal'),
                              onOpen: busy ? null : (kind) => context.push(AtlasRoutes.legal(kind)),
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

/// "Telefon raqam bilan kirish" ([to] the number) or "Email bilan kirish" (to
/// the address) under "yoki".
LooklyBlockButton signInOtherWay(
  BuildContext context, {
  required Key key,
  required ContactChannel to,
  required bool enabled,
}) {
  final (label, glyph, route) = switch (to) {
    ContactChannel.phone => (context.l10n.loginWithPhone, LucideGlyph.phone, AtlasRoutes.phoneSignIn),
    ContactChannel.email => (context.l10n.phoneWithEmail, LucideGlyph.mail, AtlasRoutes.emailSignIn),
  };
  return LooklyBlockButton(
    key: key,
    label: label,
    glyph: glyph,
    outlined: true,
    onPressed: enabled ? () => context.go(route) : null,
  );
}
