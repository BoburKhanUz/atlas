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
import '../../../core/widgets/lookly_pill_button.dart';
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

/// The layout of every first step of the sign-in (owner's canvas,
/// 2026-12-30): the Lookly logo, the garments, the [title] and the [line]
/// under it, the way itself ([body]) with the [others] below, and the legal
/// line. [keys] starts the widget keys.
class SignInPage extends StatelessWidget {
  const SignInPage({
    super.key,
    required this.keys,
    required this.line,
    required this.body,
    required this.others,
    required this.busy,
  });

  final String keys;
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
    final compact = AuthFormScaffold.compact(context);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AtlasTheme.overlayOf(context.palette),
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: SafeArea(
          bottom: false,
          child: SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              AtlasSpacing.screen,
              compact ? AtlasSpacing.md : 40,
              AtlasSpacing.screen,
              AtlasSpacing.lg + bottom,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: AtlasLogo(size: compact ? 36 : 44),
                    ),
                    const SizedBox(height: 20),
                    SignInGarments(key: Key('$keys.garments'), height: compact ? 150 : 236),
                    const SizedBox(height: 20),
                    FittedTitle(
                      context.l10n.signInTitle,
                      style: text.headlineMedium?.copyWith(fontSize: 26, letterSpacing: -0.52, height: 1.2),
                    ),
                    const SizedBox(height: AtlasSpacing.xxs),
                    Text(line, style: text.bodyMedium?.copyWith(fontSize: 15, height: 1.45)),
                    const SizedBox(height: 20),
                    ...body,
                    for (final other in others) ...[const SizedBox(height: 10), other],
                    const SizedBox(height: 20),
                    SignInLegalLine(
                      key: Key('$keys.legal'),
                      onOpen: busy ? null : (kind) => context.push(AtlasRoutes.legal(kind)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A jacket, a dress and a shoe on the light garment ground: what Lookly is
/// about. Decorative.
class SignInGarments extends StatelessWidget {
  const SignInGarments({super.key, required this.height});
  final double height;

  @override
  Widget build(BuildContext context) {
    final k = height / 236;
    Widget garment(String name, double high) =>
        Image.asset('assets/illustrations/sign_in_$name.webp', height: high * k, filterQuality: FilterQuality.medium);
    return ExcludeSemantics(
      child: Container(
        height: height,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(color: context.palette.cutout, borderRadius: BorderRadius.circular(28)),
        child: Stack(
          children: [
            Positioned(left: 14, top: 22 * k, child: garment('jacket', 170)),
            Positioned(right: 16, top: 26 * k, child: garment('dress', 186)),
            Positioned(left: 98 * k, bottom: 14 * k, child: garment('shoe', 56)),
          ],
        ),
      ),
    );
  }
}

/// "Telefon raqam bilan kirish" ([to] the number) or "Email bilan kirish" (to
/// the address).
LooklyPillButton signInOtherWay(
  BuildContext context, {
  required Key key,
  required ContactChannel to,
  required bool enabled,
}) {
  final (label, glyph, route) = switch (to) {
    ContactChannel.phone => (context.l10n.loginWithPhone, LucideGlyph.phone, AtlasRoutes.phoneSignIn),
    ContactChannel.email => (context.l10n.phoneWithEmail, LucideGlyph.mail, AtlasRoutes.emailSignIn),
  };
  return LooklyPillButton(
    key: key,
    label: label,
    glyph: glyph,
    filled: false,
    accentGlyph: true,
    expand: true,
    onPressed: enabled ? () => context.go(route) : null,
  );
}
