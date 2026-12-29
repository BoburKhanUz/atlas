import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../design/tokens.dart';
import '../support/support_contacts.dart';
import '../widgets/auth_illustration.dart';
import '../widgets/code_boxes.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';

/// The look of every step where a six-digit code is typed (the owner's
/// mockup `design/m8-sms-code-error.jpg`): the back chevron and the Lookly
/// logo on one row, the [picture], the [title] and the line under it, what
/// comes [before] the boxes, the six boxes, what comes [after] them (a new
/// code), the button and the [footer]. A wrong code is told under the boxes,
/// anything else in a box above them. Where the code came from, and what
/// sends it, are the caller's (`CodeEntryView`, the Telegram sign-in).
class CodeStepView extends StatefulWidget {
  const CodeStepView({
    super.key,
    required this.picture,
    required this.title,
    required this.codeLabel,
    required this.submitLabel,
    required this.onSubmit,
    required this.onBack,
    required this.onEdited,
    this.subtitleSpan,
    this.onPopped,
    this.busy = false,
    this.enabled = true,
    this.error,
    this.note,
    this.codeRejected = false,
    this.blocked = false,
    this.codeResets = 0,
    this.autofocus = true,
    this.before = const [],
    this.after,
    this.footer,
  });

  final AuthIllustration picture;
  final String title;
  final InlineSpan? subtitleSpan;

  /// What a screen reader calls the code field.
  final String codeLabel;
  final String submitLabel;

  /// Given what is typed.
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;
  final VoidCallback onEdited;

  /// The page was left by a system back.
  final VoidCallback? onPopped;

  /// A request runs: progress on the button, and no leaving, as its answer
  /// belongs to this screen.
  final bool busy;

  /// Off while a code could not be checked (switched off, blocked).
  final bool enabled;

  final String? error;

  /// Information that is no failure; [error] comes before it.
  final String? note;
  final bool codeRejected;

  /// The account is blocked: the support contacts under the message.
  final bool blocked;

  /// The boxes are emptied when it changes.
  final int codeResets;
  final bool autofocus;
  final List<Widget> before;
  final Widget? after;
  final Widget? footer;

  @override
  State<CodeStepView> createState() => _CodeStepViewState();
}

class _CodeStepViewState extends State<CodeStepView> {
  final _code = TextEditingController();

  @override
  void didUpdateWidget(CodeStepView old) {
    super.didUpdateWidget(old);
    if (old.codeResets != widget.codeResets) _code.clear();
  }

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _submit() => widget.onSubmit(_code.text);

  @override
  Widget build(BuildContext context) {
    final CodeStepView(:busy, :enabled, :error, :note, :codeRejected) = widget;
    final message = codeRejected ? null : error ?? note;
    return PopScope(
      canPop: !busy,
      // Not at once: a redirect (the session ended, a consent is due) takes
      // the page away while the tree is being built, when a provider cannot
      // change.
      onPopInvokedWithResult: (didPop, _) {
        if (widget.onPopped case final popped? when didPop) scheduleMicrotask(popped);
      },
      child: AuthFormScaffold(
        header: AuthLogoHeader(logoKey: const Key('code.logo'), onBack: busy ? null : widget.onBack),
        leading: widget.picture,
        title: widget.title,
        subtitleKey: const Key('code.sentTo'),
        subtitleSpan: widget.subtitleSpan,
        notice: message == null
            ? null
            : AuthNotice(
                key: const Key('code.error'),
                message: message,
                tone: error == null ? AuthNoticeTone.info : AuthNoticeTone.error,
                footer: widget.blocked
                    ? const Padding(
                        padding: EdgeInsets.only(top: AtlasSpacing.xxs),
                        child: SupportContactLinks(keyPrefix: 'code.support'),
                      )
                    : null,
              ),
        children: [
          ...widget.before,
          CodeBoxes(
            fieldKey: const Key('code.field'),
            controller: _code,
            label: widget.codeLabel,
            rejected: codeRejected,
            enabled: !busy && enabled,
            autofocus: widget.autofocus,
            onChanged: (_) => widget.onEdited(),
            onSubmitted: (_) => _submit(),
          ),
          if (codeRejected && error != null) CodeRejectedMessage(error, textKey: const Key('code.rejected')),
          if (widget.after case final after?) ...[const SizedBox(height: AtlasSpacing.sm), after],
          const SizedBox(height: AtlasSpacing.lg),
          LooklyPillButton(
            key: const Key('code.submit'),
            label: widget.submitLabel,
            large: true,
            expand: true,
            loading: busy,
            onPressed: enabled ? _submit : null,
          ),
          if (widget.footer case final footer?) ...[const SizedBox(height: AtlasSpacing.xs), Center(child: footer)],
        ],
      ),
    );
  }
}
