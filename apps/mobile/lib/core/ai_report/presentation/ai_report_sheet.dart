import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../design/palette.dart';
import '../../design/tokens.dart';
import '../../l10n/l10n.dart';
import '../../widgets/form_scaffold.dart' show AuthNotice;
import '../../widgets/lookly_pill_button.dart';
import '../../widgets/lucide_icon.dart';
import '../domain/ai_report.dart';
import '../providers.dart';
import 'ai_report_controller.dart';

/// The notice after a report was sent (or the server already had it).
String get aiReportSentNotice => AppStrings.current.aiReportSent;

/// The notice when the reported text is gone or was replaced.
String get aiReportGoneNotice => AppStrings.current.aiReportGone;

/// How a report sheet ended; null: "Bekor qilish" (nothing was sent).
enum AiReportOutcome {
  /// The server has the report: the surface shows "Shikoyat yuborildi".
  sent,

  /// The reported text is gone or was replaced: the surface reads it again
  /// (a generated outfit's card drops the button).
  gone,
}

/// Opens the report sheet for [target] and, once it closes, tells the user
/// how it ended ("Shikoyatingiz yuborildi. Rahmat!", or that the result is
/// gone). The outcome lets the surface show its mark or read the content
/// again; null when the user cancelled.
Future<AiReportOutcome?> showAiReportSheet(BuildContext context, AiReportTarget target) async {
  final messenger = ScaffoldMessenger.of(context);
  final outcome = await showModalBottomSheet<AiReportOutcome>(
    context: context,
    // Over the whole app, the tab bar included, as every sheet of the app.
    useRootNavigator: true,
    isScrollControlled: true,
    // Below the status bar when the content (or the keyboard) leaves the
    // sheet the whole height.
    useSafeArea: true,
    // A drag would close it even while the report is sent (a drag pops
    // the route without asking the sheet); "Bekor qilish" is the way out.
    enableDrag: false,
    showDragHandle: false,
    backgroundColor: context.palette.surface,
    barrierColor: context.palette.scrim,
    shape: const RoundedRectangleBorder(borderRadius: AtlasRadii.sheet),
    builder: (_) => AiReportSheet(target: target),
  );
  switch (outcome) {
    case AiReportOutcome.sent:
      messenger.showSnackBar(SnackBar(key: const Key('aiReport.sentNotice'), content: Text(aiReportSentNotice)));
    case AiReportOutcome.gone:
      messenger.showSnackBar(SnackBar(key: const Key('aiReport.goneNotice'), content: Text(aiReportGoneNotice)));
    case null:
      break;
  }
  return outcome;
}

/// "Shikoyat qilish" (docs/plan/R4.md, the sheet): the four reasons in the
/// owner's order, none picked at first; an optional note of at most 500
/// characters with its count; "Yuborish" once a reason is picked (a spinner
/// while it is sent, the choices and the note locked) and "Bekor qilish".
/// A failure keeps the sheet open with what the user chose; it closes with
/// the outcome when the report is sent or its text is gone.
class AiReportSheet extends ConsumerStatefulWidget {
  const AiReportSheet({super.key, required this.target});
  final AiReportTarget target;

  @override
  ConsumerState<AiReportSheet> createState() => _AiReportSheetState();
}

class _AiReportSheetState extends ConsumerState<AiReportSheet> {
  final _note = TextEditingController();

  /// The error notice, scrolled into view when it appears (the user pressed
  /// "Yuborish" at the bottom of the sheet; the notice is at its top).
  final _errorAnchor = GlobalKey();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = aiReportControllerProvider(widget.target);
    final s = ref.watch(provider);
    final c = ref.read(provider.notifier);
    ref.listen(provider.select((x) => x.status), (_, status) {
      switch (status) {
        case AiReportStatus.sent:
          unawaited(HapticFeedback.lightImpact());
          Navigator.pop(context, AiReportOutcome.sent);
        case AiReportStatus.gone:
          Navigator.pop(context, AiReportOutcome.gone);
        case AiReportStatus.editing || AiReportStatus.sending:
          break;
      }
    });
    ref.listen(provider.select((x) => x.error), (_, error) {
      if (error == null) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final anchor = _errorAnchor.currentContext;
        if (anchor == null || !anchor.mounted) return;
        unawaited(Scrollable.ensureVisible(anchor, duration: AtlasMotion.of(anchor, AtlasMotion.fast)));
      });
    });
    final text = Theme.of(context).textTheme;
    final locked = s.status != AiReportStatus.editing;
    // While the report is sent the sheet stays: not closed by the scrim or
    // the back button (the outcome would be lost).
    return PopScope(
      canPop: !s.sending,
      child: Padding(
        // Above the keyboard: the note field scrolls into view.
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: SafeArea(
          top: false,
          child: SingleChildScrollView(
            key: const Key('aiReport.sheet'),
            padding: const EdgeInsets.fromLTRB(
              AtlasSpacing.screen,
              AtlasSpacing.lg,
              AtlasSpacing.screen,
              AtlasSpacing.md,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(
                    context.l10n.aiReportTitle,
                    textAlign: TextAlign.center,
                    style: text.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: context.palette.ink,
                      fontSize: 22,
                    ),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.xs),
                Text(
                  context.l10n.aiReportBody,
                  textAlign: TextAlign.center,
                  style: text.bodyMedium?.copyWith(color: context.palette.textSecondary),
                ),
                const SizedBox(height: AtlasSpacing.md),
                if (s.error case final error?)
                  KeyedSubtree(
                    key: _errorAnchor,
                    child: AuthNotice(key: const Key('aiReport.error'), message: error),
                  ),
                for (final reason in AiReportReason.values) ...[
                  _ReasonRow(
                    key: Key('aiReport.reason.${reason.name}'),
                    label: reason.label,
                    selected: s.reason == reason,
                    onTap: locked
                        ? null
                        : () {
                            unawaited(HapticFeedback.selectionClick());
                            c.choose(reason);
                          },
                  ),
                  const SizedBox(height: AtlasSpacing.xs),
                ],
                const SizedBox(height: AtlasSpacing.xs),
                TextField(
                  key: const Key('aiReport.note'),
                  controller: _note,
                  enabled: !locked,
                  minLines: 2,
                  maxLines: 5,
                  // No `maxLength`: Flutter counts characters as people see
                  // them (an emoji is one), the server counts the trimmed
                  // text's UTF-16 code units (an emoji is two). The field
                  // stops where the server does.
                  inputFormatters: [_TrimmedUtf16Limit(AiReportNote.maxLength)],
                  textCapitalization: TextCapitalization.sentences,
                  onChanged: (_) => c.noteEdited(),
                  // Counted as the server counts. A screen reader hears the
                  // limit, not a number that changes on every keystroke.
                  buildCounter: (context, {required currentLength, required isFocused, maxLength}) => Semantics(
                    label: context.l10n.profileEditNameMax(AiReportNote.maxLength),
                    excludeSemantics: true,
                    child: Text(
                      '${AiReportNote.lengthOf(_note.text)}/${AiReportNote.maxLength}',
                      key: const Key('aiReport.noteCount'),
                      style: text.bodySmall?.copyWith(color: context.palette.textSecondary),
                    ),
                  ),
                  decoration: InputDecoration(
                    labelText: context.l10n.aiReportNote,
                    hintText: context.l10n.aiReportNoteHint,
                    errorText: s.noteError,
                    errorMaxLines: 3,
                    alignLabelWithHint: true,
                    filled: true,
                    fillColor: context.palette.lilac,
                    border: const OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none),
                    enabledBorder: const OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide(color: context.palette.accentVivid, width: 1.5),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide(color: context.palette.error, width: 1.5),
                    ),
                    focusedErrorBorder: OutlineInputBorder(
                      borderRadius: AtlasRadii.control,
                      borderSide: BorderSide(color: context.palette.error, width: 1.5),
                    ),
                  ),
                ),
                const SizedBox(height: AtlasSpacing.sm),
                LooklyPillButton(
                  tapKey: const Key('aiReport.send'),
                  label: context.l10n.chatSend,
                  glyph: LucideGlyph.flagTriangleRight,
                  expand: true,
                  loading: s.sending,
                  onPressed: s.canSend ? () => c.send(_note.text) : null,
                ),
                const SizedBox(height: AtlasSpacing.xs),
                LooklyPillButton(
                  tapKey: const Key('aiReport.cancel'),
                  label: context.l10n.commonCancel,
                  filled: false,
                  expand: true,
                  onPressed: s.sending ? null : () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One reason: a round mark and its words on a soft row, at least 48 pt;
/// read as one of a group where only one is picked.
class _ReasonRow extends StatelessWidget {
  const _ReasonRow({super.key, required this.label, required this.selected, required this.onTap});
  final String label;
  final bool selected;

  /// Null while the report is sent.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: enabled,
      focusable: enabled,
      label: label,
      onTap: onTap,
      excludeSemantics: true,
      child: Opacity(
        opacity: enabled || selected ? 1 : kAtlasDisabledOpacity,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: onTap,
            borderRadius: AtlasRadii.control,
            child: AnimatedContainer(
              duration: AtlasMotion.of(context, AtlasMotion.fast),
              constraints: const BoxConstraints(minHeight: kAtlasMinTouchTarget + AtlasSpacing.xs),
              padding: const EdgeInsets.symmetric(horizontal: AtlasSpacing.md, vertical: AtlasSpacing.sm),
              decoration: BoxDecoration(
                color: selected ? context.palette.accentSoft : context.palette.surface,
                borderRadius: AtlasRadii.control,
                border: Border.all(
                  color: selected ? context.palette.accentVivid : context.palette.hairline,
                  width: 1.5,
                ),
              ),
              child: Row(
                children: [
                  _RoundMark(selected: selected),
                  const SizedBox(width: AtlasSpacing.sm),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                        color: selected ? context.palette.accentStrong : context.palette.ink,
                        fontSize: 16,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A radio's round mark: an outline, filled at its middle when picked.
class _RoundMark extends StatelessWidget {
  const _RoundMark({required this.selected});
  final bool selected;

  static const _size = 22.0;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: _size,
      height: _size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: context.palette.surface,
        border: Border.all(color: selected ? context.palette.accent : context.palette.textSecondary, width: 2),
      ),
      alignment: Alignment.center,
      child: selected
          ? Container(
              width: _size / 2,
              height: _size / 2,
              decoration: BoxDecoration(shape: BoxShape.circle, color: context.palette.accent),
            )
          : null,
    );
  }
}

/// Stops the note where the server does: [max] UTF-16 code units of the
/// trimmed text ([AiReportNote.lengthOf]). An edit that would pass it keeps
/// only as much of what it inserts as fits (never half of a surrogate
/// pair); the text around it stays as it was, and the cursor and the
/// composing range follow the kept part.
class _TrimmedUtf16Limit extends TextInputFormatter {
  _TrimmedUtf16Limit(this.max);
  final int max;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final text = newValue.text;
    if (AiReportNote.lengthOf(text) <= max) return newValue;
    final old = oldValue.text;
    // What the edit inserted: the new text between what it kept of the old
    // text's start and end.
    var start = 0;
    final shorter = old.length < text.length ? old.length : text.length;
    while (start < shorter && old.codeUnitAt(start) == text.codeUnitAt(start)) {
      start++;
    }
    var end = 0;
    while (end < shorter - start && old.codeUnitAt(old.length - 1 - end) == text.codeUnitAt(text.length - 1 - end)) {
      end++;
    }
    // Never start or end the comparison inside a surrogate pair.
    if (start > 0 && _isHighSurrogate(text.codeUnitAt(start - 1))) start--;
    if (end > 0 && _isLowSurrogate(text.codeUnitAt(text.length - end))) end--;
    final head = text.substring(0, start);
    final inserted = text.substring(start, text.length - end);
    final tail = text.substring(text.length - end);
    // As much of the insert as fits, never ending inside a surrogate pair.
    // Removing n units shortens the trimmed text by at most n, so the
    // overflow gives where to start looking.
    var kept = inserted.length - (AiReportNote.lengthOf(text) - max);
    if (kept < 0) kept = 0;
    if (kept > 0 && _isHighSurrogate(inserted.codeUnitAt(kept - 1))) kept--;
    while (kept > 0 && AiReportNote.lengthOf('$head${inserted.substring(0, kept)}$tail') > max) {
      kept--;
      if (kept > 0 && _isHighSurrogate(inserted.codeUnitAt(kept - 1))) kept--;
    }
    if (kept == 0 && AiReportNote.lengthOf('$head$tail') > max) return oldValue;
    final result = '$head${inserted.substring(0, kept)}$tail';
    final cut = inserted.length - kept;
    // A position in the new text, in the kept one.
    int place(int offset) {
      if (offset <= start) return offset;
      if (offset <= start + inserted.length) return offset - start > kept ? start + kept : offset;
      return offset - cut;
    }

    final selection = newValue.selection;
    final composing = newValue.composing;
    return TextEditingValue(
      text: result,
      selection: selection.isValid
          ? selection.copyWith(baseOffset: place(selection.baseOffset), extentOffset: place(selection.extentOffset))
          : TextSelection.collapsed(offset: start + kept),
      composing: composing.isValid && !composing.isCollapsed
          ? TextRange(start: place(composing.start), end: place(composing.end))
          : TextRange.empty,
    );
  }

  static bool _isHighSurrogate(int unit) => unit >= 0xD800 && unit <= 0xDBFF;
  static bool _isLowSurrogate(int unit) => unit >= 0xDC00 && unit <= 0xDFFF;
}
