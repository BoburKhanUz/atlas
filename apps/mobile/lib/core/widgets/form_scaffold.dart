import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import 'atlas_brand.dart';
import 'fitted_title.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// Shared layout of the code steps, the closed sign-in, the consent, and
/// linking or changing a phone number or an e-mail in the profile (owner's
/// canvas, 2026-12-30): the [header] ([AuthLogoHeader]), [leading] (an
/// `AuthIllustration`), the title and the line under it centred, then
/// [fields] and [children] below them. With [formKey] the fields and the
/// children are one form. A screen with nothing to say under its title has no
/// subtitle.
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
    this.work = false,
    this.message = false,
  }) : assert(subtitle == null || subtitleSpan == null, 'one subtitle: plain or with styled parts'),
       assert(!(work && message), 'a page to work on, or one that says something');

  /// The top row.
  final Widget header;

  /// The title above the line.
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

  /// A page to do one thing on with the keyboard up (the code steps): its
  /// heading at the left, close to what is typed.
  final bool work;

  /// A page that says one thing: it stands in the middle, and the ways on
  /// ([children]) at the bottom, by the thumb.
  final bool message;

  /// A short screen or large text: no room is left empty, so that the form
  /// starts within the first screen.
  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 700 || MediaQuery.textScalerOf(context).scale(10) > 13;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final align = work ? TextAlign.start : TextAlign.center;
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
    final said = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        if (leading case final l?) ...[
          SizedBox(height: message && !compact(context) ? 142 : AtlasSpacing.sm),
          Center(child: l),
        ],
        const SizedBox(height: AtlasSpacing.sm),
        FittedTitle(
          title,
          textAlign: align,
          style: text.headlineMedium?.copyWith(
            color: context.palette.ink,
            fontSize: work ? 23 : 24,
            letterSpacing: work ? -0.46 : -0.48,
          ),
        ),
        if (subtitle != null || subtitleSpan != null) ...[
          SizedBox(height: work ? AtlasSpacing.xxs : AtlasSpacing.sm),
          Text.rich(
            subtitleSpan ?? TextSpan(text: subtitle),
            key: subtitleKey,
            textAlign: align,
            style: text.bodyMedium?.copyWith(fontSize: 15),
          ),
        ],
        SizedBox(height: work ? 14 : AtlasSpacing.lg),
        ?notice,
      ],
    );
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: AtlasTheme.overlayOf(context.palette),
      child: Scaffold(
        backgroundColor: context.palette.background,
        body: SafeArea(
          bottom: false,
          child: LayoutBuilder(
            builder: (context, box) {
              final below = AtlasSpacing.lg + bottom;
              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(AtlasSpacing.screen, AtlasSpacing.pageTop, AtlasSpacing.screen, below),
                child: Center(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: 440,
                      minHeight: message ? math.max(0, box.maxHeight - AtlasSpacing.pageTop - below) : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [said, body],
                    ),
                  ),
                ),
              );
            },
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

/// The top row of the code steps and the consent (owner's canvas,
/// 2026-12-30): the back button ("Orqaga", key `auth.back`) at the left and
/// the Lookly logo ([AtlasLogo]) centred; the consent, with nothing to go
/// back to, has the logo alone. The back button comes first for a screen
/// reader.
class AuthLogoHeader extends StatelessWidget {
  const AuthLogoHeader({super.key, required this.onBack, this.logoKey}) : back = true;

  /// The logo alone, for a screen with nothing to go back to (the consent).
  const AuthLogoHeader.logoOnly({super.key, this.logoKey}) : onBack = null, back = false;

  final VoidCallback? onBack;
  final Key? logoKey;

  /// Whether the back button is shown ([AuthLogoHeader.logoOnly] hides it).
  final bool back;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 48,
    child: Stack(
      alignment: Alignment.center,
      // The button's 44 pt line up with the content.
      clipBehavior: Clip.none,
      children: [
        if (back)
          Positioned(
            left: -2,
            child: RoundIconButton(
              key: const Key('auth.back'),
              glyph: LucideGlyph.chevronLeft,
              label: context.l10n.commonBack,
              onPressed: onBack,
            ),
          ),
        AtlasLogo(key: logoKey, size: 28),
      ],
    ),
  );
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
