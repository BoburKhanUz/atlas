import 'dart:convert';
import 'dart:ui' show CheckedState;

import 'package:atlas_mobile/core/ai_report/domain/ai_report.dart';
import 'package:atlas_mobile/core/ai_report/presentation/ai_report_action.dart';
import 'package:atlas_mobile/core/ai_report/presentation/ai_report_sheet.dart';
import 'package:atlas_mobile/core/design/theme.dart';
import 'package:atlas_mobile/core/design/tokens.dart';
import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/app_fonts.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import '../../support/l10n.dart';
import 'ai_report_fixtures.dart';

Finder _key(String k) => find.byKey(Key(k));

/// "Shikoyat qilish" and its sheet on a bare page, as every surface uses
/// them: the button opens the sheet, the page keeps whether it was
/// reported and counts the "gone" outcomes.
class _Host {
  _Host(this.tester);
  final WidgetTester tester;
  final h = SessionHarness(stored: pair(1));
  var gone = 0;

  static const target = AiReportTarget.stylistAnswer('m1');

  Future<void> start() async {
    h.backend.script(P.aiReports, [reportStored()]);
    await tester.runAsync(h.session.restore);
    var reported = false;
    await tester.pumpWidget(
      ProviderScope(
        overrides: appOverrides(h),
        child: MaterialApp(
          locale: testLocale,
          localizationsDelegates: testLocalizationsDelegates,
          supportedLocales: testSupportedLocales,
          theme: AtlasTheme.light(),
          home: Scaffold(
            body: SafeArea(
              child: StatefulBuilder(
                builder: (context, setState) => Align(
                  alignment: AlignmentDirectional.topStart,
                  child: AiReportAction(
                    target: target,
                    reported: reported,
                    keyPrefix: 'host',
                    onSent: () => setState(() => reported = true),
                    onGone: () => gone++,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 2)));
    }
  }

  Future<void> tap(Finder f) async {
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await settle();
  }

  Future<void> open() async {
    await tap(_key('host.report'));
    expect(_key('aiReport.sheet'), findsOneWidget);
  }

  Future<void> note(String text) async {
    await tester.ensureVisible(_key('aiReport.note'));
    await tester.enterText(_key('aiReport.note'), text);
    await tester.pump();
  }

  String noteText() => tester.widget<TextField>(_key('aiReport.note')).controller!.text;
  String count() => tester.widget<Text>(_key('aiReport.noteCount')).data!;
  bool sendEnabled() => tester.widget<InkWell>(_key('aiReport.send')).onTap != null;
  bool cancelEnabled() => tester.widget<InkWell>(_key('aiReport.cancel')).onTap != null;
  bool picked(AiReportReason r) =>
      tester.getSemantics(_key('aiReport.reason.${r.name}')).getSemanticsData().flagsCollection.isChecked ==
      CheckedState.isTrue;

  List<SentRequest> get sent => h.backend.to(P.aiReports);
}

void main() {
  testWidgets('the button opens the sheet: the four reasons in the owner\'s order, none picked; '
      '"Yuborish" waits for a reason', (tester) async {
    final t = _Host(tester);
    await t.start();
    expect(find.text('Shikoyat qilish'), findsOneWidget);
    await t.open();
    final labels = [
      for (final r in AiReportReason.values) tester.getSemantics(_key('aiReport.reason.${r.name}')).label,
    ];
    expect(labels, ['Haqoratli yoki noo‘rin', 'Xavfli maslahat', 'Noto‘g‘ri yoki ma’nosiz', 'Boshqa']);
    final tops = [for (final r in labels) tester.getTopLeft(find.text(r)).dy];
    expect(tops, [...tops]..sort(), reason: 'top to bottom in that order');
    expect(AiReportReason.values.any(t.picked), isFalse);
    expect(t.sendEnabled(), isFalse);
    await t.tap(_key('aiReport.send'));
    expect(t.sent, isEmpty);
    await t.tap(_key('aiReport.reason.dangerous'));
    expect(t.picked(AiReportReason.dangerous), isTrue);
    await t.tap(_key('aiReport.reason.wrong'));
    expect(t.picked(AiReportReason.wrong), isTrue);
    expect(t.picked(AiReportReason.dangerous), isFalse, reason: 'one reason at a time');
    expect(t.sendEnabled(), isTrue);
  });

  testWidgets('sent: the sheet closes, "Shikoyatingiz yuborildi. Rahmat!", and the mark replaces the button', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    await t.open();
    await t.tap(_key('aiReport.reason.offensive'));
    await t.note('  Qo‘pol gap.  ');
    await t.tap(_key('aiReport.send'));
    expect(jsonDecode(t.sent.single.bodyText), {
      'kind': 'stylist_answer',
      'id': 'm1',
      'reason': 'offensive',
      'note': 'Qo‘pol gap.',
    });
    expect(_key('aiReport.sheet'), findsNothing);
    expect(_key('aiReport.sentNotice'), findsOneWidget);
    expect(find.text(aiReportSentNotice), findsOneWidget);
    expect(_key('host.report'), findsNothing);
    expect(_key('host.reported'), findsOneWidget);
    expect(find.text('Shikoyat yuborildi'), findsOneWidget);
    expect(tester.getSemantics(_key('host.reported')).label, 'Shikoyat yuborildi');
  });

  testWidgets('already reported (200): the same notice and mark as a new report', (tester) async {
    final t = _Host(tester);
    await t.start();
    t.h.backend.script(P.aiReports, [reportAlreadyThere()]);
    await t.open();
    await t.tap(_key('aiReport.reason.wrong'));
    await t.tap(_key('aiReport.send'));
    expect(_key('aiReport.sheet'), findsNothing);
    expect(find.text(aiReportSentNotice), findsOneWidget);
    expect(_key('host.reported'), findsOneWidget);
  });

  testWidgets('"Bekor qilish": nothing is sent, no notice, the button stays', (tester) async {
    final t = _Host(tester);
    await t.start();
    await t.open();
    await t.tap(_key('aiReport.reason.other'));
    await t.note('izoh');
    await t.tap(_key('aiReport.cancel'));
    expect(_key('aiReport.sheet'), findsNothing);
    expect(t.sent, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(_key('host.report'), findsOneWidget);
    // Opened again: a fresh start (the choice was not kept).
    await t.open();
    expect(AiReportReason.values.any(t.picked), isFalse);
    expect(t.noteText(), isEmpty);
  });

  testWidgets('the note stops at 500 as the server counts (the trimmed text\'s UTF-16 units); the counter follows', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    await t.open();
    expect(t.count(), '0/500');
    await t.note('a' * 600);
    expect(t.noteText().length, 500);
    expect(t.count(), '500/500');
    // Spaces around the note are not counted (the server trims them).
    await t.note('');
    await t.note('   ${'a' * 500}  ');
    expect(t.noteText(), '   ${'a' * 500}  ');
    expect(t.count(), '500/500');
    // An emoji is two units: 250 are the whole note; one more is refused.
    final emoji = '😀' * 250;
    expect(emoji.length, 500);
    await t.note('');
    await t.note(emoji);
    expect(t.noteText(), emoji);
    expect(t.count(), '500/500');
    await t.note('$emoji😀');
    expect(t.noteText(), emoji, reason: 'the 251st emoji is blocked');
    expect(t.count(), '500/500');
    // A paste over the limit is cut there, never in the middle of an emoji.
    await t.note('');
    await t.note('${'a' * 499}😀');
    expect(t.noteText(), 'a' * 499);
    expect(t.count(), '499/500');
    // The 250 emoji are sent whole.
    await t.note(emoji);
    await t.tap(_key('aiReport.reason.other'));
    await t.tap(_key('aiReport.send'));
    expect((jsonDecode(t.sent.single.bodyText) as Map)['note'], emoji);
  });

  testWidgets('a screen reader hears the note\'s limit, not a count changing on every keystroke', (tester) async {
    final semantics = tester.ensureSemantics();
    final t = _Host(tester);
    await t.start();
    await t.open();
    await t.note('izoh');
    expect(tester.getSemantics(_key('aiReport.noteCount')).label, 'Ko‘pi bilan 500 ta belgi');
    expect(find.bySemanticsLabel(RegExp(r'^\d+/500$')), findsNothing);
    semantics.dispose();
  });

  testWidgets('a failure keeps the sheet, the reason and the note; the words say why; sending again works', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    t.h.backend.script(P.aiReports, [reportLimited(retryAfter: 120), reportStored()]);
    await t.open();
    await t.tap(_key('aiReport.reason.dangerous'));
    await t.note('Qishda yupqa kiyim.');
    await t.tap(_key('aiReport.send'));
    expect(_key('aiReport.sheet'), findsOneWidget);
    expect(
      find.descendant(
        of: _key('aiReport.error'),
        matching: find.text('Shikoyatlar juda ko‘p yuborildi. 2 daqiqadan so‘ng qayta urinib ko‘ring.'),
      ),
      findsOneWidget,
    );
    expect(t.picked(AiReportReason.dangerous), isTrue);
    expect(t.noteText(), 'Qishda yupqa kiyim.');
    expect(t.sendEnabled(), isTrue);
    await t.tap(_key('aiReport.send'));
    expect(t.sent, hasLength(2));
    expect(_key('host.reported'), findsOneWidget);
  });

  testWidgets('a refused note: the server\'s words under the field, gone once it is edited', (tester) async {
    final t = _Host(tester);
    await t.start();
    t.h.backend.script(P.aiReports, [reportBadNote()]);
    await t.open();
    await t.tap(_key('aiReport.reason.offensive'));
    await t.note('izoh');
    await t.tap(_key('aiReport.send'));
    expect(
      find.descendant(of: _key('aiReport.note'), matching: find.text('Izohda ruxsat etilmagan belgi bor.')),
      findsOneWidget,
    );
    expect(_key('aiReport.error'), findsNothing, reason: 'under the field, not above the reasons');
    await t.note('izoh!');
    expect(find.text('Izohda ruxsat etilmagan belgi bor.'), findsNothing);
  });

  testWidgets('while it is sent: a spinner, the choices, the note and "Bekor qilish" locked; one request', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    final gate = t.h.backend.gates[P.aiReports] = Gate();
    await t.open();
    await t.tap(_key('aiReport.reason.wrong'));
    await tester.ensureVisible(_key('aiReport.send'));
    await tester.pump();
    await tester.tap(_key('aiReport.send'));
    await tester.pump();
    await tester.tap(_key('aiReport.send'), warnIfMissed: false);
    await tester.pump();
    expect(
      find.descendant(of: _key('aiReport.sheet'), matching: find.byType(CircularProgressIndicator)),
      findsOneWidget,
    );
    expect(t.cancelEnabled(), isFalse);
    expect(tester.widget<TextField>(_key('aiReport.note')).enabled, isFalse);
    await tester.tap(_key('aiReport.reason.other'), warnIfMissed: false);
    await tester.pump();
    expect(t.picked(AiReportReason.wrong), isTrue);
    gate.open();
    await t.settle();
    expect(t.sent, hasLength(1));
    expect(_key('host.reported'), findsOneWidget);
  });

  testWidgets('the text is gone (NOT_FOUND): the sheet closes, the user is told, the surface reads again', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    t.h.backend.script(P.aiReports, [reportGone()]);
    await t.open();
    await t.tap(_key('aiReport.reason.wrong'));
    await t.tap(_key('aiReport.send'));
    expect(_key('aiReport.sheet'), findsNothing);
    expect(find.text(aiReportGoneNotice), findsOneWidget);
    expect(t.gone, 1);
    expect(_key('host.reported'), findsNothing);
  });

  testWidgets('a screen reader: the button says what it does; reasons are a one-choice group; '
      'every target is at least 48 dp and labelled', (tester) async {
    final semantics = tester.ensureSemantics();
    final t = _Host(tester);
    await t.start();
    final button = tester.getSemantics(_key('host.report'));
    expect(button.label, 'Bu javob haqida shikoyat qilish');
    expect(button.getSemanticsData().flagsCollection.isButton, isTrue);
    expect(tester.getSize(_key('host.report')).height, greaterThanOrEqualTo(kAtlasMinTouchTarget));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await t.open();
    final reason = tester.getSemantics(_key('aiReport.reason.offensive'));
    expect(reason.getSemanticsData().flagsCollection.isInMutuallyExclusiveGroup, isTrue);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    semantics.dispose();
  });

  testWidgets('while it is sent the sheet cannot be closed: not by the scrim, the back button or a drag', (
    tester,
  ) async {
    _tall(tester);
    final t = _Host(tester);
    await t.start();
    final gate = t.h.backend.gates[P.aiReports] = Gate();
    await t.open();
    await t.tap(_key('aiReport.reason.dangerous'));
    await tester.ensureVisible(_key('aiReport.send'));
    await tester.pump();
    await tester.tap(_key('aiReport.send'));
    await tester.pump();
    // The scrim above the sheet.
    await _tapScrim(tester);
    await _closeTime(tester);
    expect(_key('aiReport.sheet'), findsOneWidget, reason: 'the scrim');
    // The phone's back button.
    await tester.binding.handlePopRoute();
    await _closeTime(tester);
    expect(_key('aiReport.sheet'), findsOneWidget, reason: 'the back button');
    // A drag down.
    await tester.drag(find.text('Shikoyat qilish').last, const Offset(0, 500));
    await _closeTime(tester);
    expect(_key('aiReport.sheet'), findsOneWidget, reason: 'a drag');
    gate.open();
    await t.settle();
    expect(_key('aiReport.sheet'), findsNothing);
    expect(find.text(aiReportSentNotice), findsOneWidget);
    expect(_key('host.reported'), findsOneWidget);
    expect(t.sent, hasLength(1));
  });

  testWidgets('not sending: the scrim and the back button close it like "Bekor qilish"; a drag does not', (
    tester,
  ) async {
    _tall(tester);
    final t = _Host(tester);
    await t.start();
    await t.open();
    await tester.drag(find.text('Shikoyat qilish').last, const Offset(0, 500));
    await t.settle();
    expect(_key('aiReport.sheet'), findsOneWidget, reason: 'no drag: "Bekor qilish" is the way out');
    await _tapScrim(tester);
    await t.settle();
    expect(_key('aiReport.sheet'), findsNothing);
    await t.open();
    await tester.binding.handlePopRoute();
    await t.settle();
    expect(_key('aiReport.sheet'), findsNothing);
    expect(t.sent, isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a paste in the middle of the note: only the paste is cut, the rest stays, the cursor after it', (
    tester,
  ) async {
    final t = _Host(tester);
    await t.start();
    await t.open();
    final old = '${'b' * 10}${'a' * 390}';
    await t.note(old);
    await tester.showKeyboard(_key('aiReport.note'));
    await tester.pump();
    // A paste of 200 at offset 10: 100 fit.
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '${old.substring(0, 10)}${'X' * 200}${old.substring(10)}',
        selection: const TextSelection.collapsed(offset: 210),
        composing: const TextRange(start: 10, end: 210),
      ),
    );
    await tester.pump();
    final field = tester.widget<TextField>(_key('aiReport.note')).controller!;
    expect(field.text, '${'b' * 10}${'X' * 100}${'a' * 390}', reason: 'the old tail survives');
    expect(field.selection, const TextSelection.collapsed(offset: 110));
    expect(field.value.composing, const TextRange(start: 10, end: 110));
    expect(t.count(), '500/500');
    // Full: a further paste anywhere changes nothing.
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '${field.text.substring(0, 3)}YY${field.text.substring(3)}',
        selection: const TextSelection.collapsed(offset: 5),
      ),
    );
    await tester.pump();
    expect(field.text, '${'b' * 10}${'X' * 100}${'a' * 390}');
  });

  testWidgets('an emoji paste in the middle: cut between emoji, never inside one', (tester) async {
    final t = _Host(tester);
    await t.start();
    await t.open();
    final old = 'a' * 401;
    await t.note(old);
    await tester.showKeyboard(_key('aiReport.note'));
    await tester.pump();
    // 99 units of room: 49 emoji (98 units), not half of the 50th.
    tester.testTextInput.updateEditingValue(
      TextEditingValue(
        text: '${old.substring(0, 10)}${'😀' * 60}${old.substring(10)}',
        selection: const TextSelection.collapsed(offset: 130),
      ),
    );
    await tester.pump();
    final field = tester.widget<TextField>(_key('aiReport.note')).controller!;
    expect(field.text, '${'a' * 10}${'😀' * 49}${'a' * 391}');
    expect(field.selection, const TextSelection.collapsed(offset: 108));
    expect(t.count(), '499/500');
  });

  group('a small phone (320×568)', () {
    setUpAll(loadAppFonts);

    for (final scale in [1.0, 1.6]) {
      testWidgets('text ×$scale: everything reachable, nothing overflows, no word split', (tester) async {
        tester.view.physicalSize = const Size(320 * 3, 568 * 3);
        tester.view.devicePixelRatio = 3;
        tester.view.padding = const FakeViewPadding(top: 60, bottom: 0);
        tester.view.viewPadding = const FakeViewPadding(top: 60, bottom: 0);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final t = _Host(tester);
        await t.start();
        t.h.backend.script(P.aiReports, [reportLimited(retryAfter: 7200)]);
        await t.open();
        await t.tap(_key('aiReport.reason.dangerous'));
        await t.tap(_key('aiReport.send'));
        expect(tester.takeException(), isNull);
        final sheet = _key('aiReport.sheet');
        for (final k in [
          'aiReport.error',
          for (final r in AiReportReason.values) 'aiReport.reason.${r.name}',
          'aiReport.note',
          'aiReport.noteCount',
          'aiReport.send',
          'aiReport.cancel',
        ]) {
          await tester.ensureVisible(_key(k));
          await tester.pump();
          final box = tester.getRect(_key(k));
          expect(box.left, greaterThanOrEqualTo(0), reason: k);
          expect(box.right, lessThanOrEqualTo(320.5), reason: k);
          expect(box.bottom, lessThanOrEqualTo(568.5), reason: '$k can be scrolled into view');
        }
        for (final r in AiReportReason.values) {
          expect(tester.getSize(_key('aiReport.reason.${r.name}')).height, greaterThanOrEqualTo(kAtlasMinTouchTarget));
        }
        for (final e in find.descendant(of: sheet, matching: find.byType(RichText)).evaluate()) {
          final p = e.renderObject! as RenderParagraph;
          expect(
            p.size.width,
            greaterThanOrEqualTo(p.getMinIntrinsicWidth(double.infinity) - 0.5),
            reason: '"${p.text.toPlainText()}": no word split',
          );
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('text ×$scale with the keyboard up: the note, "Yuborish" and "Bekor qilish" are above it', (
        tester,
      ) async {
        _small(tester, scale);
        final t = _Host(tester);
        await t.start();
        await t.open();
        await tester.showKeyboard(_key('aiReport.note'));
        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard * 3);
        await t.settle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getTopLeft(find.byType(BottomSheet)).dy,
          greaterThanOrEqualTo(20),
          reason: 'never under the status bar, even when the keyboard leaves little room',
        );
        for (final k in ['aiReport.note', 'aiReport.noteCount', 'aiReport.send', 'aiReport.cancel']) {
          await tester.ensureVisible(_key(k));
          await tester.pump();
          final box = tester.getRect(_key(k));
          expect(box.top, greaterThanOrEqualTo(20), reason: '$k below the status bar');
          expect(box.bottom, lessThanOrEqualTo(568 - _keyboard + 0.5), reason: '$k above the keyboard');
        }
      });

      testWidgets('text ×$scale: an error appears in view when "Yuborish" was pressed at the bottom', (tester) async {
        _small(tester, scale);
        final t = _Host(tester);
        await t.start();
        t.h.backend.script(P.aiReports, [reportLimited(retryAfter: 120)]);
        await t.open();
        await tester.showKeyboard(_key('aiReport.note'));
        tester.view.viewInsets = const FakeViewPadding(bottom: _keyboard * 3);
        await t.settle();
        await t.tap(_key('aiReport.reason.other'));
        await t.tap(_key('aiReport.send'));
        await tester.pump(const Duration(milliseconds: 600));
        await t.settle();
        final notice = tester.getRect(_key('aiReport.error'));
        expect(notice.top, greaterThanOrEqualTo(20), reason: 'not under the status bar');
        expect(notice.bottom, lessThanOrEqualTo(568 - _keyboard + 0.5), reason: 'not under the keyboard');
      });
    }
  });
}

/// A keyboard's height on a small phone.
const _keyboard = 300.0;

/// A 320×568 phone at text [scale].
void _small(WidgetTester tester, double scale) {
  tester.view.physicalSize = const Size(320 * 3, 568 * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.padding = const FakeViewPadding(top: 60, bottom: 0);
  tester.view.viewPadding = const FakeViewPadding(top: 60, bottom: 0);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

/// Taps the scrim above the open sheet.
Future<void> _tapScrim(WidgetTester tester) async {
  final top = tester.getTopLeft(find.byType(BottomSheet)).dy;
  expect(top, greaterThan(16), reason: 'the scrim shows above the sheet');
  await tester.tapAt(Offset(40, top / 2));
}

/// A tall phone, where the sheet leaves room for the scrim above it.
void _tall(WidgetTester tester) {
  tester.view.physicalSize = const Size(400 * 3, 900 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

/// Long enough for a closing sheet to be gone (the spinner keeps
/// `pumpAndSettle` from ending while the report is sent).
Future<void> _closeTime(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
