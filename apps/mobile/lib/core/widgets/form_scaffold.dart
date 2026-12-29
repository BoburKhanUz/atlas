import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'atlas_brand.dart';
import 'fitted_title.dart';
import 'lucide_icon.dart';

/// Shared layout of the code steps of the sign-in, the closed sign-in, the
/// consent, and linking or changing a phone number or an e-mail in the
/// profile: the approved screens' violet backdrop, the [header]
/// ([AuthLogoHeader]), [leading] (an `AuthIllustration`), the title and the
/// line under it centred, then [fields] and [children] below them. With
/// [formKey] the fields and the children are one form. A screen with nothing
/// to say under its title has no subtitle.
class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    required this.header,
    required this.title,
    this.subtitle,
    this.subtitleSpan,
    this.subtitleKey,
    required this.children,
    this.leading,
    this.notice,
    this.fields = const [],
    this.formKey,
  }) : assert(subtitle == null || subtitleSpan == null, 'one subtitle: plain or with styled parts');

  /// The top row.
  final Widget header;

  /// The large title above the line.
  final String title;

  /// The line under the title, or [subtitleSpan] when part of it stands out
  /// (the SMS code screen's number in bold).
  final String? subtitle;
  final InlineSpan? subtitleSpan;
  final Key? subtitleKey;

  /// Above the title.
  final Widget? leading;

  /// A message above the fields (session ended, request failed).
  final Widget? notice;
  final List<Widget> fields;
  final List<Widget> children;
  final GlobalKey<FormState>? formKey;

  /// A short screen or large text: the picture shrinks, and the title (32 pt)
  /// and the gutter stay tight, so the form starts within the first screen.
  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 700 || MediaQuery.textScalerOf(context).scale(10) > 13;

  /// The Lookly logo's size in the [header] (the sign-in's first screen sizes
  /// its own to its mockup).
  static double logoSize(BuildContext context) => compact(context) ? 32 : 40;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;
    // `design/m5-sign-in.png` on every auth screen (owner, 2026-12-21): a
    // 40 pt title, a darker and a little larger line under it, more room
    // around them and a narrower gutter; on a short screen or at large text
    // the tight layout, so the form starts within the first screen.
    final roomy = !compact(context);
    // The mockup's pill reaches closer to the screen's edges.
    final gutter = roomy ? AtlasSpacing.screen - 6 : AtlasSpacing.screen;
    Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, field) in fields.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.md), field],
        ...children,
      ],
    );
    if (formKey case final key?) {
      body = Form(
        key: key,
        child: AutofillGroup(child: body),
      );
    }
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AtlasTheme.overlayOf(context.palette),
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: DecoratedBox(
          decoration: BoxDecoration(gradient: context.palette.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(gutter, AtlasSpacing.xs, gutter, AtlasSpacing.lg + bottom),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      header,
                      if (leading case final l?) ...[const SizedBox(height: AtlasSpacing.sm), Center(child: l)],
                      const SizedBox(height: AtlasSpacing.sm),
                      FittedTitle(
                        title,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: context.palette.ink,
                          fontSize: roomy ? 40 : 32,
                          letterSpacing: -0.6,
                        ),
                      ),
                      SizedBox(height: roomy ? AtlasSpacing.sm : AtlasSpacing.xs),
                      if (subtitle != null || subtitleSpan != null)
                        // Narrower than the form, so two lines come out balanced.
                        Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 340),
                            child: Text.rich(
                              subtitleSpan ?? TextSpan(text: subtitle),
                              key: subtitleKey,
                              textAlign: TextAlign.center,
                              style: text.bodyLarge?.copyWith(
                                color: context.palette.authFieldText,
                                fontSize: roomy ? 17 : null,
                              ),
                            ),
                          ),
                        ),
                      SizedBox(height: roomy ? AtlasSpacing.lg + 3 : AtlasSpacing.lg),
                      ?notice,
                      body,
                    ],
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

/// A field on the page with a Lucide [glyph] in front, its name above it
/// ([AuthFieldLabel]): white, with [hintText] inside.
InputDecoration authFieldDecoration({required LucideGlyph glyph, String? hintText, String? helperText}) =>
    InputDecoration(
      hintText: hintText,
      helperText: helperText,
      // A helper line wraps at a large text size instead of being cut.
      helperMaxLines: 3,
      // Align: the 48 pt box the field gives the icon would otherwise stretch
      // the drawing's canvas and put the icon at its top.
      prefixIcon: Align(
        widthFactor: 1,
        heightFactor: 1,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
          child: _AuthFieldIcon(glyph),
        ),
      ),
      prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    );

/// The Lucide icon in front of a field.
class _AuthFieldIcon extends StatelessWidget {
  const _AuthFieldIcon(this.glyph);
  final LucideGlyph glyph;

  @override
  Widget build(BuildContext context) => LucideIcon(glyph, size: 22, color: context.palette.textSecondary);
}

/// The top row of the code steps and the consent
/// (`design/m8-sms-code-error.jpg`):
/// a plain back chevron ("Orqaga", key `auth.back`) at the left and the
/// Lookly logo ([AtlasLogo]) centred; the consent, with nothing to go back
/// to, has the logo alone. The back button comes first for a screen reader.
class AuthLogoHeader extends StatelessWidget {
  const AuthLogoHeader({super.key, required this.onBack, this.logoKey}) : back = true;

  /// The logo alone, for a screen with nothing to go back to (the consent).
  const AuthLogoHeader.logoOnly({super.key, this.logoKey}) : onBack = null, back = false;

  final VoidCallback? onBack;
  final Key? logoKey;

  /// Whether the chevron is shown ([AuthLogoHeader.logoOnly] hides it).
  final bool back;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AtlasSpacing.xxl + AtlasSpacing.xs,
      child: Stack(
        alignment: Alignment.center,
        children: [
          if (back)
            Align(
              alignment: Alignment.centerLeft,
              child: _AuthBackButton(onBack: onBack),
            ),
          AtlasLogo(key: logoKey, size: AuthFormScaffold.logoSize(context)),
        ],
      ),
    );
  }
}

/// The auth screens' back chevron: 48 pt to tap, dimmed while it does
/// nothing (a request runs), as the round back button is.
class _AuthBackButton extends StatelessWidget {
  const _AuthBackButton({required this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onBack == null ? kAtlasDisabledOpacity : 1,
      child: IconButton(
        key: const Key('auth.back'),
        tooltip: context.l10n.commonBack,
        constraints: const BoxConstraints(minWidth: kAtlasMinTouchTarget, minHeight: kAtlasMinTouchTarget),
        icon: LucideIcon(LucideGlyph.chevronLeft, size: AtlasAuthHeader.chevron, color: context.palette.ink),
        onPressed: onBack,
      ),
    );
  }
}

/// The name of a field on the page, above it ("Tug‘ilgan sana").
class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
  );
}

/// A violet text link of the sign-in screens ("Kodni qayta yuborish",
/// "Emailni o‘zgartirish"): bold, at least 48 pt to tap.
class AuthTextLink extends StatelessWidget {
  const AuthTextLink({super.key, required this.label, required this.onPressed, this.tight = false});

  final String label;
  final VoidCallback? onPressed;

  /// Little side padding: the link follows a question on the same line.
  final bool tight;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    style: TextButton.styleFrom(
      foregroundColor: context.palette.accent,
      minimumSize: const Size(48, 48),
      padding: tight ? const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs) : null,
      textStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

/// How an [AuthNotice] reads: a failure, or information (the session ended).
enum AuthNoticeTone { error, info }

/// An inline message above the form (session ended, request failed).
class AuthNotice extends StatelessWidget {
  const AuthNotice({super.key, required this.message, this.tone = AuthNoticeTone.error, this.footer});

  final String message;
  final AuthNoticeTone tone;

  /// Under the message, in the same box (e.g. the support contacts of a
  /// blocked account).
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final (background, foreground, glyph) = switch (tone) {
      AuthNoticeTone.error => (context.palette.errorSoft, context.palette.error, LucideGlyph.circleAlert),
      AuthNoticeTone.info => (context.palette.warningSoft, context.palette.warning, LucideGlyph.info),
    };
    return Semantics(
      liveRegion: true,
      child: Container(
        margin: const EdgeInsets.only(bottom: AtlasSpacing.md),
        padding: const EdgeInsets.all(AtlasSpacing.sm),
        decoration: BoxDecoration(color: background, borderRadius: AtlasRadii.field),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LucideIcon(glyph, size: 20, color: foreground),
            const SizedBox(width: AtlasSpacing.xs),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(message, style: TextStyle(color: foreground)),
                  ?footer,
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
