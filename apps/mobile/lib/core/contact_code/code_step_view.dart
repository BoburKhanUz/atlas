import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../design/palette.dart';
import '../design/tokens.dart';
import '../l10n/l10n.dart';
import '../logging/app_log.dart';
import '../support/support_contacts.dart';
import '../widgets/code_boxes.dart';
import '../widgets/form_scaffold.dart';
import '../widgets/lookly_pill_button.dart';
import '../widgets/lucide_icon.dart';

/// The look of every step where a six-digit code is typed (owner,
/// 2026-12-30, on the design canvas): the back chevron and the Lookly logo on
/// one row, the [title] and the line under it, and at once the six boxes, so
/// the keyboard never covers them. The sixth digit sends the code; there is a
/// button only to send it again when no answer came. Under the boxes a wrong
/// code is told, then stand [quiet] (the new code's countdown, how long the
/// code lives) and "Kodni qo‘yish", which takes a copied code; then [help]
/// and [footer]. Anything else is said in a box above the boxes. Where the
/// code came from, and what sends it, are the caller's (`CodeEntryView`, the
/// Telegram sign-in).
class CodeStepView extends StatefulWidget {
  const CodeStepView({
    super.key,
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
    this.focusOnReturn = false,
    this.quiet,
    this.quietStays = false,
    this.help,
    this.footer,
  });

  final String title;
  final InlineSpan? subtitleSpan;

  /// What a screen reader calls the code field.
  final String codeLabel;

  /// The button that sends the code again after a failure.
  final String submitLabel;

  /// Given what is typed.
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;
  final VoidCallback onEdited;

  /// The page was left by a system back.
  final VoidCallback? onPopped;

  /// A request runs: "Tekshirilmoqda…", and no leaving, as its answer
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

  /// The code is fetched from another app: back from it, the keyboard opens.
  final bool focusOnReturn;

  final Widget? quiet;

  /// [quiet] is the way to a new code: it stays under a refused one.
  final bool quietStays;
  final Widget? help;
  final Widget? footer;

  @override
  State<CodeStepView> createState() => _CodeStepViewState();
}

class _CodeStepViewState extends State<CodeStepView> {
  final _code = TextEditingController();
  final _focus = FocusNode();
  late final AppLifecycleListener _lifecycle;

  /// "Kodni qo‘yish" found no code to paste.
  bool _nothingToPaste = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (widget.focusOnReturn && widget.enabled && !widget.busy) _focus.requestFocus();
      },
    );
  }

  @override
  void didUpdateWidget(CodeStepView old) {
    super.didUpdateWidget(old);
    if (old.codeResets != widget.codeResets) _code.clear();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _focus.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submit() => widget.onSubmit(_code.text);

  void _edited() {
    if (_nothingToPaste) setState(() => _nothingToPaste = false);
    widget.onEdited();
    if (_code.text.length == CodeBoxes.length) _submit();
  }

  /// Takes the first six digits standing together in what was copied, alone
  /// or with the message around them.
  Future<void> _paste() async {
    var copied = '';
    try {
      copied = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    } catch (error) {
      // Told as nothing to paste; what was copied is never logged.
      AppLog.info('clipboard not read: ${error.runtimeType}');
    }
    if (!mounted || widget.busy || !widget.enabled) return;
    final code = RegExp(r'(?<!\d)\d{6}(?!\d)').firstMatch(copied)?.group(0);
    if (code == null) return setState(() => _nothingToPaste = true);
    _code.value = TextEditingValue(
      text: code,
      selection: const TextSelection.collapsed(offset: CodeBoxes.length),
    );
    _edited();
  }

  @override
  Widget build(BuildContext context) {
    final CodeStepView(:busy, :enabled, :error, :note, :codeRejected) = widget;
    final message = codeRejected ? null : error ?? note;
    final l = context.l10n;
    final small = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: context.palette.textSecondary, fontSize: 15, fontWeight: FontWeight.w600);
    final rejection = codeRejected ? error : null;
    return PopScope(
      canPop: !busy,
      // Not at once: a redirect (the session ended, a consent is due) takes
      // the page away while the tree is being built, when a provider cannot
      // change.
      onPopInvokedWithResult: (didPop, _) {
        if (widget.onPopped case final popped? when didPop) scheduleMicrotask(popped);
      },
      child: AuthFormScaffold(
        work: true,
        header: AuthLogoHeader(logoKey: const Key('code.logo'), onBack: busy ? null : widget.onBack),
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
          CodeBoxes(
            fieldKey: const Key('code.field'),
            controller: _code,
            focusNode: _focus,
            label: widget.codeLabel,
            rejected: codeRejected,
            enabled: enabled,
            checking: busy,
            autofocus: widget.autofocus,
            onChanged: (_) => _edited(),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 14),
          // One row under the boxes: what a refused code was refused for, or
          // how long the code lasts and the way to paste one (side by side
          // while both fit, else one under the other).
          if (rejection != null && !busy)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Quiet(child: CodeRejectedMessage(rejection, textKey: const Key('code.rejected'))),
                if (widget.quiet case final quiet? when widget.quietStays)
                  _Quiet(
                    child: DefaultTextStyle.merge(style: small, child: quiet),
                  ),
              ],
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AtlasSpacing.sm,
              children: [
                if (busy)
                  Semantics(
                    liveRegion: true,
                    child: _Quiet(
                      child: Text(l.codeChecking, key: const Key('code.checking'), style: small),
                    ),
                  )
                else if (_nothingToPaste)
                  _Quiet(child: CodeRejectedMessage(l.codePasteNone, textKey: const Key('code.pasteNone')))
                else if (widget.quiet case final quiet?)
                  _Quiet(
                    child: DefaultTextStyle.merge(style: small, child: quiet),
                  ),
                TextButton.icon(
                  key: const Key('code.paste'),
                  style: TextButton.styleFrom(
                    foregroundColor: context.palette.accent,
                    minimumSize: const Size(kAtlasMinTouchTarget, kAtlasMinTouchTarget),
                    padding: EdgeInsets.zero,
                    textStyle: small?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  onPressed: enabled && !busy ? _paste : null,
                  icon: LucideIcon(
                    LucideGlyph.clipboardPaste,
                    size: 18,
                    color: enabled && !busy ? context.palette.accent : context.palette.textDisabled,
                  ),
                  label: Text(l.codePaste),
                ),
              ],
            ),
          // Nothing was said about the code itself (no connection, a limit):
          // the same one can be sent again.
          ValueListenableBuilder(
            valueListenable: _code,
            builder: (context, code, _) =>
                code.text.length == CodeBoxes.length &&
                    error != null &&
                    enabled &&
                    !busy &&
                    !codeRejected &&
                    !widget.blocked
                ? Padding(
                    padding: const EdgeInsets.only(top: AtlasSpacing.sm),
                    child: LooklyPillButton(
                      key: const Key('code.submit'),
                      label: widget.submitLabel,
                      expand: true,
                      onPressed: _submit,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          if (widget.help case final help?) ...[const SizedBox(height: 14), help],
          if (widget.footer case final footer?) Align(alignment: Alignment.centerLeft, child: footer),
        ],
      ),
    );
  }
}

/// As tall as the button beside it, so the line does not move when what it
/// says changes.
class _Quiet extends StatelessWidget {
  const _Quiet({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget),
    child: Align(alignment: Alignment.centerLeft, widthFactor: 1, heightFactor: 1, child: child),
  );
}
