import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../design/typography.dart';
import 'atlas_brand.dart';
import 'fitted_title.dart';
import 'lookly_card.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// Shared layout of the sign-in, registration, password reset and re-consent
/// screens, the SMS code step and linking a phone in the profile (the owner's mockup `design/m5-sign-in.png`): the approved screens'
/// violet backdrop, an optional round back button (or a [header] in its
/// place), [leading] (the Lookly mark, an icon tile or a picture), the title
/// and the line under it centred, then [fields] on a white card (or on the
/// page itself, [fieldsOnCard] false) and [children] below them. With
/// [formKey] the fields and the children are one form.
class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    required this.title,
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
       assert((subtitle == null) != (subtitleSpan == null), 'one subtitle: plain or with styled parts');

  final String title;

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

  /// A short screen or large text: the mark and the icon tile shrink, and the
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
                  child: fieldColumn,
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
      value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
      child: Scaffold(
        backgroundColor: AtlasColors.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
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
                            label: 'Orqaga',
                            onPressed: back,
                          ),
                        )
                      else
                        SizedBox(height: roomy ? AtlasSpacing.xl + 2 : AtlasSpacing.lg),
                      if (leading case final l?) ...[const SizedBox(height: AtlasSpacing.sm), Center(child: l)],
                      SizedBox(height: header == null ? AtlasSpacing.lg : AtlasSpacing.sm),
                      FittedTitle(
                        title,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AtlasColors.ink,
                          fontSize: roomy ? 40 : 32,
                          letterSpacing: -0.6,
                        ),
                      ),
                      SizedBox(height: roomy ? AtlasSpacing.sm : AtlasSpacing.xs),
                      // Narrower than the form, so two lines come out balanced.
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Text.rich(
                            subtitleSpan ?? TextSpan(text: subtitle),
                            key: subtitleKey,
                            textAlign: TextAlign.center,
                            style: text.bodyLarge?.copyWith(
                              color: AtlasColors.authFieldText,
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
    // On the page: the theme's white and outline.
    fillColor: onCard ? AtlasColors.authFieldFill : null,
    enabledBorder: onCard
        ? const OutlineInputBorder(
            borderRadius: AtlasRadii.field,
            borderSide: BorderSide(color: AtlasColors.authFieldLine),
          )
        : null,
    labelStyle: onCard
        ? const TextStyle(fontFamily: AtlasType.family, color: AtlasColors.authFieldText, fontSize: 17)
        : null,
    // Align: the 48 pt box the field gives the icon would otherwise stretch
    // the drawing's canvas and put the icon at its top.
    prefixIcon: Align(
      widthFactor: 1,
      heightFactor: 1,
      child: Padding(
        padding: onCard
            ? const EdgeInsets.only(left: AtlasSpacing.md + 2, right: AtlasSpacing.sm - 1)
            : const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
        child: LucideIcon(
          glyph,
          size: onCard ? 24 : 22,
          color: onCard ? AtlasColors.authFieldText : AtlasColors.textSecondary,
        ),
      ),
    ),
    prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    suffixIcon: suffixIcon,
  );
}

/// Registration's and the SMS code's top row (`design/m8-register-short.jpg`,
/// `design/m8-sms-code-error.jpg`): a plain back chevron ("Orqaga", key `auth.back`) at the left and the Lookly logo
/// ([AtlasLogo]) centred. The back button comes first for a screen reader.
class AuthLogoHeader extends StatelessWidget {
  const AuthLogoHeader({super.key, required this.onBack, this.logoKey});

  final VoidCallback? onBack;
  final Key? logoKey;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: AtlasSpacing.xxl + AtlasSpacing.xs,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Align(
            alignment: Alignment.centerLeft,
            // Dimmed while it does nothing (a request runs), as the round
            // back button is.
            child: Opacity(
              opacity: onBack == null ? 0.5 : 1,
              child: IconButton(
                key: const Key('auth.back'),
                tooltip: 'Orqaga',
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: const LucideIcon(LucideGlyph.chevronLeft, size: 30, color: AtlasColors.ink),
                onPressed: onBack,
              ),
            ),
          ),
          AtlasLogo(key: logoKey, size: AuthFormScaffold.logoSize(context)),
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
    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.ink),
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

/// A rounded lavender tile with a violet Lucide icon, above a title
/// (the password reset's key).
class AuthIconTile extends StatelessWidget {
  const AuthIconTile(this.glyph, {super.key});
  final LucideGlyph glyph;

  @override
  Widget build(BuildContext context) {
    final size = AuthFormScaffold.compact(context) ? 64.0 : 96.0;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AtlasColors.iconTile,
        borderRadius: BorderRadius.circular(size / 4),
        boxShadow: AtlasShadows.tile,
      ),
      child: Center(
        child: LucideIcon(glyph, size: size / 2, color: AtlasColors.accent),
      ),
    );
  }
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
  });

  /// On the page under its name ([AuthLabelledField]): no label inside.
  final bool onPage;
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
      decoration:
          authFieldDecoration(
            label: widget.onPage ? null : 'Parol',
            glyph: LucideGlyph.lock,
            helperText: widget.helperText,
          ).copyWith(
            suffixIcon: IconButton(
              key: const Key('password.visibility'),
              focusNode: _eyeFocus,
              tooltip: _visible ? 'Parolni yashirish' : 'Parolni ko‘rsatish',
              icon: LucideIcon(
                _visible ? LucideGlyph.eyeOff : LucideGlyph.eye,
                size: widget.onPage ? 22 : 24,
                color: widget.onPage ? AtlasColors.textSecondary : AtlasColors.authFieldText,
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
        Text(question, style: style?.copyWith(color: AtlasColors.textSecondary)),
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
      foregroundColor: AtlasColors.accent,
      minimumSize: const Size(48, 48),
      padding: tight ? const EdgeInsets.symmetric(horizontal: AtlasSpacing.xxs) : null,
      textStyle: Theme.of(context).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

/// How an [AuthNotice] reads: a failure, information (the session ended),
/// or something done (the reset link was sent).
enum AuthNoticeTone { error, info, success }

/// An inline message above the form (session ended, request failed, link sent).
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
      AuthNoticeTone.error => (AtlasColors.errorSoft, AtlasColors.error, LucideGlyph.circleAlert),
      AuthNoticeTone.info => (AtlasColors.warningSoft, AtlasColors.warning, LucideGlyph.info),
      AuthNoticeTone.success => (AtlasColors.successSoft, AtlasColors.success, LucideGlyph.circleCheck),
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
