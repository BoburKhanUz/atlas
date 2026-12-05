import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import 'fitted_title.dart';
import 'lookly_card.dart';
import 'lucide_icon.dart';
import 'round_icon_button.dart';

/// Shared layout of the sign-in, registration, password reset and re-consent
/// screens (the owner's mockup `design/m5-sign-in.png`): the approved screens'
/// violet backdrop, an optional round back button, [leading] (the Lookly mark
/// or an icon tile), the title and the line under it centred, then [fields]
/// on a white card and [children] below it. With [formKey] the card and the
/// children are one form (fields on the card, checkboxes below it).
class AuthFormScaffold extends StatelessWidget {
  const AuthFormScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.leading,
    this.onBack,
    this.notice,
    this.fields = const [],
    this.formKey,
  });

  final String title;
  final String subtitle;

  /// Above the title.
  final Widget? leading;

  /// A round back button at the top left ("Orqaga", key `auth.back`).
  final VoidCallback? onBack;

  /// A message above the card (session ended, request failed).
  final Widget? notice;
  final List<Widget> fields;
  final List<Widget> children;
  final GlobalKey<FormState>? formKey;

  /// A short screen or large text: the mark and the icon tile shrink so the
  /// form starts within the first screen.
  static bool compact(BuildContext context) =>
      MediaQuery.sizeOf(context).height < 700 || MediaQuery.textScalerOf(context).scale(10) > 13;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final bottom = MediaQuery.paddingOf(context).bottom;
    Widget body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (fields.isNotEmpty)
          LooklyCard(
            padding: const EdgeInsets.all(AtlasSpacing.sm),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, field) in fields.indexed) ...[if (i > 0) const SizedBox(height: AtlasSpacing.sm), field],
              ],
            ),
          ),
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
              padding: EdgeInsets.fromLTRB(
                AtlasSpacing.screen,
                AtlasSpacing.xs,
                AtlasSpacing.screen,
                AtlasSpacing.lg + bottom,
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 440),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (onBack case final back?)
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
                        const SizedBox(height: AtlasSpacing.lg),
                      if (leading case final l?) ...[const SizedBox(height: AtlasSpacing.sm), Center(child: l)],
                      const SizedBox(height: AtlasSpacing.lg),
                      FittedTitle(
                        title,
                        textAlign: TextAlign.center,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AtlasColors.ink,
                          fontSize: 32,
                          letterSpacing: -0.6,
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.xs),
                      // Narrower than the form, so two lines come out balanced.
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 340),
                          child: Text(
                            subtitle,
                            textAlign: TextAlign.center,
                            style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary),
                          ),
                        ),
                      ),
                      const SizedBox(height: AtlasSpacing.lg),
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

/// A field of the sign-in forms: the label inside, a Lucide icon in front,
/// on the page's light lavender (the card around it is white).
InputDecoration authFieldDecoration({
  required String label,
  required LucideGlyph glyph,
  String? helperText,
  Widget? suffixIcon,
}) => InputDecoration(
  labelText: label,
  helperText: helperText,
  // A helper line wraps at a large text size instead of being cut.
  helperMaxLines: 3,
  fillColor: AtlasColors.background,
  // Align: the 48 pt box the field gives the icon would otherwise stretch
  // the drawing's canvas and put the icon at its top.
  prefixIcon: Align(
    widthFactor: 1,
    heightFactor: 1,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.sm),
      child: LucideIcon(glyph, size: 22, color: AtlasColors.textSecondary),
    ),
  ),
  prefixIconConstraints: const BoxConstraints(minWidth: 48, minHeight: 48),
  suffixIcon: suffixIcon,
);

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
  });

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
      decoration: authFieldDecoration(label: 'Parol', glyph: LucideGlyph.lock, helperText: widget.helperText).copyWith(
        suffixIcon: IconButton(
          key: const Key('password.visibility'),
          focusNode: _eyeFocus,
          tooltip: _visible ? 'Parolni yashirish' : 'Parolni ko‘rsatish',
          icon: LucideIcon(_visible ? LucideGlyph.eyeOff : LucideGlyph.eye, size: 22, color: AtlasColors.textSecondary),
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
