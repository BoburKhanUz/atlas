import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/theme.dart';
import '../design/tokens.dart';
import '../design/typography.dart';
import '../l10n/l10n.dart';
import 'atlas_brand.dart';
import 'fitted_title.dart';
import 'lookly_card.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// Shared layout of the sign-in, registration, password reset and re-consent
/// screens, the SMS and e-mail code steps, linking a phone and changing the
/// password in the profile (the owner's mockup `design/m5-sign-in.png`): the
/// approved screens' violet backdrop, an optional round back button (or a
/// [header] in its place), [leading] (the Lookly mark or an
/// `AuthIllustration`), the title and the line under it centred, then
/// [fields] on a white card (or on the page itself, [fieldsOnCard] false)
/// and [children] below them. With [formKey] the fields and the children
/// are one form. A screen whose title is in its [header] ([AuthTitleHeader])
/// has no [title]; one with nothing to say under it has no subtitle.
class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    this.title,
    this.subtitle,
    this.subtitleSpan,
    this.subtitleKey,
    required this.children,
    this.leading,
    this.onBack,
    this.notice,
    this.fields = const [],
    this.formKey,
    this.header,
    this.fieldsOnCard = true,
  }) : assert(header == null || onBack == null, 'the header carries its own back button'),
       assert(subtitle == null || subtitleSpan == null, 'one subtitle: plain or with styled parts');

  /// The large title above the line; null when the [header] carries it.
  final String? title;

  /// The line under the title, or [subtitleSpan] when part of it stands out
  /// (the SMS code screen's number in bold).
  final String? subtitle;
  final InlineSpan? subtitleSpan;
  final Key? subtitleKey;

  /// Above the title.
  final Widget? leading;

  /// A round back button at the top left ("Orqaga", key `auth.back`).
  final VoidCallback? onBack;

  /// A message above the card (session ended, request failed).
  final Widget? notice;
  final List<Widget> fields;
  final List<Widget> children;
  final GlobalKey<FormState>? formKey;

  /// In place of the round back button (registration's [AuthLogoHeader]).
  final Widget? header;

  /// The fields on a white card (sign-in, reset), or each on the page under
  /// its name (registration, `design/m8-register-short.jpg`).
  final bool fieldsOnCard;

  /// A short screen or large text: the mark and the picture shrink, and the
  /// title (32 pt), the gutter and the card's padding stay tight, so the form
  /// starts within the first screen.
  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 700 || MediaQuery.textScalerOf(context).scale(10) > 13;

  /// The Lookly mark's size above the title on the e-mail sign-in.
  static double markSize(BuildContext context) => compact(context) ? 56 : 112;

  /// The Lookly logo's size at the top of registration (the phone sign-in
  /// sizes its own to its mockup).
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
    // The mockup's card and pill reach closer to the screen's edges.
    final gutter = roomy ? AtlasSpacing.screen - 6 : AtlasSpacing.screen;
    final fieldColumn = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, field) in fields.indexed) ...[
          // On the card the mockup keeps the fields well apart.
          if (i > 0) SizedBox(height: fieldsOnCard ? AtlasSpacing.md + 2 : AtlasSpacing.md),
          field,
        ],
      ],
    );
    Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fields.isNotEmpty)
          fieldsOnCard
              ? LooklyCard(
                  padding: roomy
                      ? const EdgeInsets.fromLTRB(
                          AtlasSpacing.md + 2,
                          AtlasSpacing.lg - AtlasSpacing.xxs,
                          AtlasSpacing.md + 2,
                          AtlasSpacing.lg,
                        )
                      : const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
                  child: _CardFieldTheme(child: fieldColumn),
                )
              : fieldColumn,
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
                      if (header case final h?)
                        h
                      else if (onBack case final back?)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: RoundIconButton(
                            key: const Key('auth.back'),
                            glyph: LucideGlyph.chevronLeft,
                            label: context.l10n.commonBack,
                            onPressed: back,
                          ),
                        )
                      else
                        SizedBox(height: roomy ? AtlasSpacing.xl + 2 : AtlasSpacing.lg),
                      if (leading case final l?) ...[const SizedBox(height: AtlasSpacing.sm), Center(child: l)],
                      if (title case final title?) ...[
                        SizedBox(height: header == null ? AtlasSpacing.lg : AtlasSpacing.sm),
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
                      ] else
                        // The line under the picture (the reset by code), or
                        // the fields under the header (the password change).
                        SizedBox(height: leading == null ? AtlasSpacing.lg : AtlasSpacing.md),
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
                      if (title != null || subtitle != null || subtitleSpan != null)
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

/// The look of the fields on the sign-in card (`design/m5-sign-in.png`): a
/// lavender-tinted fill, a soft lavender outline and the muted violet name
/// inside, in the palette in use.
class _CardFieldTheme extends StatelessWidget {
  const _CardFieldTheme({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Theme(
      data: theme.copyWith(
        inputDecorationTheme: theme.inputDecorationTheme.copyWith(
          fillColor: p.authFieldFill,
          enabledBorder: OutlineInputBorder(
            borderRadius: AtlasRadii.field,
            borderSide: BorderSide(color: p.authFieldLine),
          ),
          labelStyle: TextStyle(fontFamily: AtlasType.family, color: p.authFieldText, fontSize: 17),
        ),
      ),
      child: child,
    );
  }
}

/// The Lucide icon in front of a sign-in field.
class _AuthFieldIcon extends StatelessWidget {
  const _AuthFieldIcon(this.glyph, {required this.onCard});
  final LucideGlyph glyph;
  final bool onCard;

  @override
  Widget build(BuildContext context) => LucideIcon(
    glyph,
    size: onCard ? 24 : 22,
    color: onCard ? context.palette.authFieldText : context.palette.textSecondary,
  );
}

/// A field of the sign-in forms with a Lucide icon in front: on a white card
/// the [label] is inside and the field lavender-tinted with a soft lavender
/// outline (`design/m5-sign-in.png`); on the page itself ([label] null, its
/// name above it: [AuthLabelledField]) the field is white with [hintText]
/// inside.
InputDecoration authFieldDecoration({
  String? label,
  required LucideGlyph glyph,
  String? hintText,
  String? helperText,
  Widget? suffixIcon,
}) {
  final onCard = label != null;
  return InputDecoration(
    labelText: label,
    hintText: hintText,
    helperText: helperText,
    // A helper line wraps at a large text size instead of being cut.
    helperMaxLines: 3,
    // On the card: 52 pt tall, as in the mockup.
    contentPadding: onCard ? const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: 14.5) : null,
    // The fill, outline and label: the card's (`_CardFieldTheme`) or, on the
    // page, the theme's white and outline.
    // Align: the 48 pt box the field gives the icon would otherwise stretch
    // the drawing's canvas and put the icon at its top.
    prefixIcon: Align(
      widthFactor: 1,
      heightFactor: 1,
      child: Padding(
        padding: onCard
            ? const EdgeInsets.only(left: AtlasSpacing.md + 2, right: AtlasSpacing.sm - 1)
            : const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
        child: _AuthFieldIcon(glyph, onCard: onCard),
      ),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    suffixIcon: suffixIcon,
  );
}

/// The top row of registration, the SMS steps, the password reset and the
/// consent (`design/m8-register-short.jpg`, `design/m8-sms-code-error.jpg`):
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

/// The top row of a screen whose title is short and stays at the top (the
/// owner's mockups `design/m8-password-reset-code.jpg`,
/// `design/m8-password-change.jpg`): the back chevron at the left, as on
/// [AuthLogoHeader], and [title] centred in bold. A long title at large
/// text takes a second line rather than running under the chevron.
class AuthTitleHeader extends StatelessWidget {
  const AuthTitleHeader({super.key, required this.title, required this.onBack, this.titleKey});

  final String title;
  final VoidCallback? onBack;
  final Key? titleKey;

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AtlasSpacing.xxl + AtlasSpacing.xs),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            child: Center(child: _AuthBackButton(onBack: onBack)),
          ),
          // Clear of the chevron on both sides, so the title stays centred.
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxl + AtlasSpacing.xxs),
            child: FittedTitle(
              title,
              key: titleKey,
              textAlign: TextAlign.center,
              style: (Theme.of(context).textTheme.titleLarge?.merge(AtlasType.headerTitle) ?? AtlasType.headerTitle)
                  .copyWith(color: context.palette.ink),
            ),
          ),
        ],
      ),
    );
  }
}

/// The name of a field on the page, above it ("Email", "Parol").
class AuthFieldLabel extends StatelessWidget {
  const AuthFieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: context.palette.ink),
  );
}

/// A field on the page under its name ([AuthFieldLabel]). The name is
/// read out as the field's own: the visible line is left out of the
/// screen reader's order.
class AuthLabelledField extends StatelessWidget {
  const AuthLabelledField({super.key, required this.label, required this.child});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ExcludeSemantics(child: AuthFieldLabel(label)),
      const SizedBox(height: AtlasSpacing.xs),
      Semantics(label: label, child: child),
    ],
  );
}

/// A password field with a show/hide button.
class PasswordFormField extends StatefulWidget {
  const PasswordFormField({
    super.key,
    required this.controller,
    required this.validator,
    required this.autofillHints,
    this.enabled = true,
    this.helperText,
    this.onFieldSubmitted,
    this.textInputAction = TextInputAction.done,
    this.onPage = false,
    this.errorText,
    this.onChanged,
  });

  /// On the page under its name ([AuthLabelledField]): no label inside.
  final bool onPage;

  /// The server's refusal of this field, shown under it as a failed check
  /// is (e.g. "Hozirgi parol noto‘g‘ri."); null when there is none.
  final String? errorText;
  final ValueChanged<String>? onChanged;
  final TextEditingController controller;
  final FormFieldValidator<String> validator;
  final Iterable<String> autofillHints;
  final bool enabled;
  final String? helperText;
  final ValueChanged<String>? onFieldSubmitted;
  final TextInputAction textInputAction;

  @override
  State<PasswordFormField> createState() => _PasswordFormFieldState();
}

class _PasswordFormFieldState extends State<PasswordFormField> {
  bool _visible = false;
  // The keyboard's "next" goes to the next field, not to the eye.
  final _eyeFocus = FocusNode(skipTraversal: true);

  @override
  void dispose() {
    _eyeFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      enabled: widget.enabled,
      obscureText: !_visible,
      autocorrect: false,
      enableSuggestions: false,
      autofillHints: widget.autofillHints,
      textInputAction: widget.textInputAction,
      onFieldSubmitted: widget.onFieldSubmitted,
      onChanged: widget.onChanged,
      forceErrorText: widget.errorText,
      decoration:
          authFieldDecoration(
            label: widget.onPage ? null : context.l10n.authPassword,
            glyph: LucideGlyph.lock,
            helperText: widget.helperText,
          ).copyWith(
            suffixIcon: IconButton(
              key: const Key('password.visibility'),
              focusNode: _eyeFocus,
              tooltip: _visible ? context.l10n.passwordHide : context.l10n.passwordShow,
              icon: LucideIcon(
                _visible ? LucideGlyph.eyeOff : LucideGlyph.eye,
                size: widget.onPage ? 22 : 24,
                color: widget.onPage ? context.palette.textSecondary : context.palette.authFieldText,
              ),
              onPressed: () => setState(() => _visible = !_visible),
            ),
          ),
      validator: widget.validator,
    );
  }
}

/// "Hisobingiz yo‘qmi? Ro‘yxatdan o‘ting": a line of text and a link.
class AuthSwitchLink extends StatelessWidget {
  const AuthSwitchLink({
    super.key,
    required this.question,
    required this.action,
    required this.onPressed,
    this.actionKey,
  });

  final String question;
  final Key? actionKey;
  final String action;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.bodyLarge;
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(question, style: style?.copyWith(color: context.palette.textSecondary)),
        AuthTextLink(key: actionKey, label: action, onPressed: onPressed, tight: true),
      ],
    );
  }
}

/// A violet text link of the sign-in screens ("Parolni unutdingizmi?",
/// "Kirishga qaytish"): bold, at least 48 pt to tap.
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

/// How an [AuthNotice] reads: a failure, information (the session ended),
/// or something done (the password was reset).
enum AuthNoticeTone { error, info, success }

/// An inline message above the form (session ended, request failed, password reset).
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
      AuthNoticeTone.success => (context.palette.successSoft, context.palette.success, LucideGlyph.circleCheck),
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
