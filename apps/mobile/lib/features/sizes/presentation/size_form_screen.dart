import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/design/tokens.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/network/api_failure.dart';
import '../../../core/widgets/faded_edges.dart';
import '../../../core/widgets/lookly_card.dart';
import '../../../core/widgets/lookly_choice_pill.dart';
import '../../../core/widgets/lookly_confirm_dialog.dart';
import '../../../core/widgets/lookly_pill_button.dart';
import '../../../core/widgets/lookly_top_bar.dart';
import '../../../core/widgets/lucide_icon.dart';
import '../../../core/widgets/round_icon_button.dart';
import '../../../core/widgets/skeleton.dart' show LoadingView;
import '../../../core/widgets/state_views.dart';
import '../domain/size_person.dart';
import '../domain/size_text.dart';
import '../providers.dart';
import 'size_form_controller.dart';

/// Adding a person to the size passport ([personId] null) or changing one:
/// the name, who they are, the size system and the measurements. Opened
/// from the passport, which it reads again after a save or a deletion.
class SizeFormScreen extends ConsumerStatefulWidget {
  const SizeFormScreen({super.key, this.personId});
  final String? personId;

  @override
  ConsumerState<SizeFormScreen> createState() => _SizeFormScreenState();
}

class _SizeFormScreenState extends ConsumerState<SizeFormScreen> {
  /// The form was shown: it stays while the page leaves, even when the
  /// passport read again after a deletion no longer holds the person.
  bool _shown = false;

  @override
  Widget build(BuildContext context) {
    final personId = widget.personId;
    final people = ref.watch(sizePeopleProvider);
    void back() => context.canPop() ? context.pop() : context.go(AtlasRoutes.profileSizes);
    // The form starts from the people as read; a later reload (after its
    // own save) does not reset what is being typed.
    final found = personId == null || (people.value?.any((p) => p.id == personId) ?? false);
    if (_shown || (people.hasValue && found)) {
      _shown = true;
      return _Form(personId: personId, onDone: back);
    }
    final body = switch (people) {
      AsyncValue(hasValue: true) => EmptyStateView(
        glyph: LucideGlyph.ruler,
        title: 'Topilmadi',
        message: 'Bu kishi pasportda yo‘q: o‘chirilgan bo‘lishi mumkin.',
        actionLabel: 'Pasportga qaytish',
        onAction: back,
      ),
      AsyncError(error: NoNetworkFailure()) => OfflineStateView(onRetry: () => ref.invalidate(sizePeopleProvider)),
      AsyncError(:final error) => ErrorStateView(
        message: error is ApiFailure ? error.userMessage : 'Yuklab bo‘lmadi. Qayta urinib ko‘ring.',
        onRetry: () => ref.invalidate(sizePeopleProvider),
      ),
      _ => const LoadingView(items: 2),
    };
    return Scaffold(
      backgroundColor: AtlasColors.background,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              LooklyTopBar(title: _title(personId), backKey: const Key('sizeForm.back'), onBack: back),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

String _title(String? personId) => personId == null ? 'Kishi qo‘shish' : 'O‘lchamlarni o‘zgartirish';

class _Form extends ConsumerStatefulWidget {
  const _Form({required this.personId, required this.onDone});
  final String? personId;
  final VoidCallback onDone;

  @override
  ConsumerState<_Form> createState() => _FormState();
}

class _FormState extends ConsumerState<_Form> {
  late final TextEditingController _name;
  late final Map<Measure, TextEditingController> _measures;
  ApiFailure? _failure;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(sizeFormProvider(widget.personId)).draft;
    _name = TextEditingController(text: draft.name);
    _measures = {for (final m in Measure.values) m: TextEditingController(text: draft.texts[m] ?? '')};
  }

  @override
  void dispose() {
    _name.dispose();
    for (final c in _measures.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _failure = null);
    final outcome = await ref.read(sizeFormProvider(widget.personId).notifier).save();
    if (!mounted) return;
    switch (outcome) {
      case SizeFormDone():
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('O‘lchamlar saqlandi')));
        widget.onDone();
      case SizeFormFailed(:final failure):
        setState(() => _failure = failure);
      case SizeFormInvalid():
        break;
    }
  }

  Future<void> _delete(String name) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (_) => LooklyConfirmDialog(
        title: 'O‘chirilsinmi?',
        message: '$name va uning o‘lchamlari pasportdan o‘chadi.',
        confirmLabel: 'O‘chirish',
        confirmKey: const Key('sizeForm.deleteConfirm'),
        destructive: true,
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _failure = null);
    final outcome = await ref.read(sizeFormProvider(widget.personId).notifier).delete();
    if (!mounted) return;
    switch (outcome) {
      case SizeFormDone():
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('O‘chirildi')));
        widget.onDone();
      case SizeFormFailed(:final failure):
        setState(() => _failure = failure);
      case SizeFormInvalid():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(sizeFormProvider(widget.personId));
    final c = ref.read(sizeFormProvider(widget.personId).notifier);
    final draft = s.draft;
    final text = Theme.of(context).textTheme;
    final person = s.person;
    const gap = SizedBox(height: AtlasCards.gap);

    String? measureError(Measure m) => switch (draft.problemOf(m)) {
      null => null,
      DraftProblem.notANumber => 'Raqam yozing',
      DraftProblem.outOfRange => '${uzNumber(m.min)} dan ${uzNumber(m.max)} sm gacha bo‘lsin',
      DraftProblem.tooManyDecimals => m.tenths ? 'Ko‘pi bilan bir xona kasr (masalan, 24,5)' : 'Butun son yozing',
      DraftProblem.nameEmpty || DraftProblem.nameTooLong => null,
    };
    final nameError = switch (draft.nameProblem) {
      DraftProblem.nameEmpty when s.showProblems => 'Ismni yozing',
      DraftProblem.nameTooLong => 'Ko‘pi bilan $sizeNameMax ta belgi',
      _ => null,
    };

    return PopScope(
      canPop: !s.busy,
      child: Scaffold(
        backgroundColor: AtlasColors.background,
        body: DecoratedBox(
          decoration: const BoxDecoration(gradient: AtlasColors.homeBackdrop),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                LooklyTopBar(
                  title: _title(widget.personId),
                  backKey: const Key('sizeForm.back'),
                  onBack: s.busy ? null : widget.onDone,
                  actions: [
                    if (person != null)
                      RoundIconButton(
                        key: const Key('sizeForm.delete'),
                        glyph: LucideGlyph.trash,
                        label: 'O‘chirish',
                        color: AtlasColors.error,
                        onPressed: s.busy ? null : () => _delete(person.name),
                      ),
                  ],
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, page) => Column(
                      children: [
                        Expanded(
                          child: FadedEdges(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                AtlasSpacing.screen,
                                AtlasSpacing.sm,
                                AtlasSpacing.screen,
                                AtlasSpacing.md,
                              ),
                              children: [
                                _Section(
                                  title: 'Ism',
                                  child: _Field(
                                    fieldKey: const Key('sizeForm.name'),
                                    controller: _name,
                                    enabled: !s.busy,
                                    maxLength: sizeNameMax,
                                    capitalization: TextCapitalization.words,
                                    hint: 'Masalan, Dilnoza',
                                    errorText: nameError,
                                    onChanged: c.setName,
                                  ),
                                ),
                                gap,
                                _Section(
                                  title: 'Kim',
                                  errorText: s.showProblems && draft.relation == null ? 'Kimligini tanlang' : null,
                                  child: Wrap(
                                    spacing: AtlasSpacing.xs,
                                    children: [
                                      for (final r in SizeRelation.values)
                                        LooklyChoicePill(
                                          key: Key('sizeForm.relation.${r.wire}'),
                                          label: r.label,
                                          selected: draft.relation == r,
                                          onTap: s.busy || (r == SizeRelation.self && s.selfTaken)
                                              ? null
                                              : () => c.setRelation(r),
                                        ),
                                    ],
                                  ),
                                ),
                                gap,
                                _Section(
                                  title: 'O‘lcham turi',
                                  errorText: s.showProblems && draft.body == null ? 'O‘lcham turini tanlang' : null,
                                  child: Wrap(
                                    spacing: AtlasSpacing.xs,
                                    children: [
                                      for (final b in SizeBody.values)
                                        LooklyChoicePill(
                                          key: Key('sizeForm.body.${b.wire}'),
                                          label: b.label,
                                          selected: draft.body == b,
                                          onTap: s.busy ? null : () => c.setBody(b),
                                        ),
                                    ],
                                  ),
                                ),
                                if (draft.body != null) ...[
                                  gap,
                                  _Section(
                                    title: 'O‘lchamlar',
                                    subtitle: 'Bilganingizni yozing, qolganini keyin qo‘shasiz.',
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.stretch,
                                      children: [
                                        for (final m in draft.shown) ...[
                                          const SizedBox(height: AtlasSpacing.xs),
                                          _Field(
                                            fieldKey: Key('sizeForm.measure.${m.wire}'),
                                            controller: _measures[m]!,
                                            enabled: !s.busy,
                                            label: m.label,
                                            suffix: 'sm',
                                            numeric: true,
                                            decimal: m.tenths,
                                            errorText: measureError(m),
                                            onChanged: (v) => c.setMeasure(m, v),
                                          ),
                                        ],
                                        Align(
                                          alignment: AlignmentDirectional.centerStart,
                                          child: TextButton.icon(
                                            key: const Key('sizeForm.howTo'),
                                            onPressed: () => _showHowTo(context, draft.shown),
                                            icon: const LucideIcon(
                                              LucideGlyph.circleHelp,
                                              size: 20,
                                              color: AtlasColors.accent,
                                            ),
                                            label: const Text('Qanday o‘lchanadi?'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: AtlasSpacing.sm),
                                Text(
                                  sizeApproximateNote,
                                  style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(
                            AtlasSpacing.screen,
                            AtlasSpacing.xs,
                            AtlasSpacing.screen,
                            AtlasSpacing.md + MediaQuery.paddingOf(context).bottom,
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (_failure case final f?)
                                // At most a third of the page (keyboard up, large
                                // text): the reason scrolls rather than push the
                                // pill off the screen.
                                ConstrainedBox(
                                  constraints: BoxConstraints(maxHeight: page.maxHeight / 3),
                                  child: SingleChildScrollView(
                                    padding: const EdgeInsets.only(bottom: AtlasSpacing.xs),
                                    child: Semantics(
                                      liveRegion: true,
                                      child: Text(
                                        f.userMessage,
                                        key: const Key('sizeForm.failure'),
                                        textAlign: TextAlign.center,
                                        style: text.bodyMedium?.copyWith(
                                          color: AtlasColors.error,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              LooklyPillButton(
                                key: const Key('sizeForm.save'),
                                label: 'Saqlash',
                                glyph: LucideGlyph.check,
                                expand: true,
                                loading: s.busy,
                                onPressed: s.busy ? null : _save,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// How to take each measurement the form asks for.
void _showHowTo(BuildContext context, List<Measure> shown) {
  final text = Theme.of(context).textTheme;
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AtlasColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.85),
        child: ListView(
          key: const Key('sizeForm.howToSheet'),
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(
            AtlasSpacing.screen,
            AtlasSpacing.lg,
            AtlasSpacing.screen,
            AtlasSpacing.lg,
          ),
          children: [
            Semantics(
              header: true,
              child: Text(
                'Qanday o‘lchanadi?',
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
              ),
            ),
            const SizedBox(height: AtlasSpacing.xs),
            Text(
              'Yumshoq santimetr lenta oling. Lentani tanaga tegib tursin, lekin tortmang; '
              'yupqa kiyimda yoki kiyimsiz o‘lchang.',
              style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary),
            ),
            for (final m in shown) ...[
              const SizedBox(height: AtlasSpacing.sm),
              Text(
                m.label,
                style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700, color: AtlasColors.ink),
              ),
              Text(howToMeasure(m), style: text.bodyLarge?.copyWith(color: AtlasColors.textSecondary)),
            ],
          ],
        ),
      ),
    ),
  );
}

/// A white card with a title, an optional grey line and an error under it.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.subtitle, this.errorText});
  final String title;
  final String? subtitle;
  final String? errorText;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return LooklyCard(
      padding: const EdgeInsets.fromLTRB(AtlasCards.padding, AtlasSpacing.sm, AtlasCards.padding, AtlasSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              title,
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: AtlasColors.ink),
            ),
          ),
          if (subtitle != null) Text(subtitle!, style: text.bodyMedium?.copyWith(color: AtlasColors.textSecondary)),
          const SizedBox(height: AtlasSpacing.xs),
          child,
          if (errorText != null)
            Padding(
              padding: const EdgeInsets.only(top: AtlasSpacing.xs),
              child: Semantics(
                liveRegion: true,
                child: Text(
                  errorText!,
                  style: text.bodyMedium?.copyWith(color: AtlasColors.error, fontWeight: FontWeight.w600),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.controller,
    required this.enabled,
    required this.onChanged,
    this.label,
    this.hint,
    this.suffix,
    this.errorText,
    this.maxLength,
    this.numeric = false,
    this.decimal = false,
    this.capitalization = TextCapitalization.none,
  });

  final Key fieldKey;
  final TextEditingController controller;
  final bool enabled;
  final ValueChanged<String> onChanged;
  final String? label;
  final String? hint;
  final String? suffix;
  final String? errorText;
  final int? maxLength;
  final bool numeric;
  final bool decimal;
  final TextCapitalization capitalization;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    const none = OutlineInputBorder(borderRadius: AtlasRadii.control, borderSide: BorderSide.none);
    return TextField(
      key: fieldKey,
      controller: controller,
      enabled: enabled,
      maxLength: maxLength,
      textCapitalization: capitalization,
      keyboardType: numeric ? TextInputType.numberWithOptions(decimal: decimal) : TextInputType.name,
      inputFormatters: numeric ? [FilteringTextInputFormatter.allow(RegExp(decimal ? r'[0-9.,]' : r'[0-9]'))] : null,
      style: text.bodyLarge?.copyWith(color: AtlasColors.ink, fontWeight: FontWeight.w600),
      // The limit is told by the field itself, not read on every keystroke.
      buildCounter: maxLength == null
          ? null
          : (context, {required currentLength, required isFocused, maxLength}) => ExcludeSemantics(
              child: Text(
                '$currentLength / $maxLength',
                style: text.bodySmall?.copyWith(color: AtlasColors.textSecondary),
              ),
            ),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        suffixText: suffix,
        filled: true,
        fillColor: AtlasColors.lilac,
        border: none,
        enabledBorder: none,
        disabledBorder: none,
        focusedBorder: const OutlineInputBorder(
          borderRadius: AtlasRadii.control,
          borderSide: BorderSide(color: AtlasColors.accentBright, width: 1.5),
        ),
        errorMaxLines: 2,
        errorText: errorText,
      ),
      onChanged: onChanged,
    );
  }
}
