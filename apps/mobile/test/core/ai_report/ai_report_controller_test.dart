import 'dart:convert';
import 'dart:io';

import 'package:atlas_mobile/core/ai_report/data/ai_report_repository.dart';
import 'package:atlas_mobile/core/ai_report/domain/ai_report.dart';
import 'package:atlas_mobile/core/ai_report/presentation/ai_report_controller.dart';
import 'package:atlas_mobile/core/ai_report/providers.dart';
import 'package:atlas_mobile/core/config/environment_config.dart';
import 'package:atlas_mobile/core/logging/app_log.dart';
import 'package:atlas_mobile/core/network/api_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_http.dart';
import '../../support/fake_session.dart';
import 'ai_report_fixtures.dart';

/// The report controller (docs/plan/R4.md, "Shikoyat qilish"): each kind's
/// request, and every state: editing, sending, sent, already reported, gone
/// and each error, at the seam of the fake backend.
class Reports {
  Reports({List<Override> extra = const []}) {
    c = ProviderContainer(overrides: [...appOverrides(h), ...extra]);
    addTearDown(c.dispose);
    h.backend.script(P.aiReports, [reportStored()]);
  }

  final h = SessionHarness(stored: pair(1));
  late final ProviderContainer c;
  ProviderSubscription<AiReportState>? _sub;

  static const answer = AiReportTarget.stylistAnswer('m1');

  Future<void> start([AiReportTarget target = answer]) async {
    await h.session.restore();
    _sub = c.listen(aiReportControllerProvider(target), (_, _) {});
  }

  AiReportState get state => _sub!.read();
  AiReportController ctl([AiReportTarget target = answer]) => c.read(aiReportControllerProvider(target).notifier);

  List<SentRequest> get sent => h.backend.to(P.aiReports);
  Map<String, Object?> body([int i = 0]) => jsonDecode(sent[i].bodyText) as Map<String, Object?>;

  void close() => _sub?.close();
}

/// A repository that fails with something other than an API failure (a bug).
class _BrokenRepository implements AiReportRepository {
  @override
  Future<void> report(AiReportTarget target, {required AiReportReason reason, String? note}) async =>
      throw StateError('broken');
}

void main() {
  group('the request names the object, never its text', () {
    test('a stylist answer: kind, id and reason; no note and no analysis time', () async {
      final r = Reports();
      await r.start();
      r.ctl().choose(AiReportReason.offensive);
      await r.ctl().send('');
      expect(r.sent, hasLength(1));
      expect(r.sent.single.method, 'POST');
      expect(r.body(), {'kind': 'stylist_answer', 'id': 'm1', 'reason': 'offensive'});
    });

    test('the stylist\'s choice and a saved outfit, with the note trimmed', () async {
      final r = Reports();
      await r.start(const AiReportTarget.outfitChoice('pick-1'));
      r.ctl(const AiReportTarget.outfitChoice('pick-1')).choose(AiReportReason.dangerous);
      await r.ctl(const AiReportTarget.outfitChoice('pick-1')).send('  Yomg‘irda yupqa ko‘ylak?  \n');
      expect(r.body(), {
        'kind': 'outfit_choice',
        'id': 'pick-1',
        'reason': 'dangerous',
        'note': 'Yomg‘irda yupqa ko‘ylak?',
      });

      const saved = AiReportTarget.savedOutfit('o1');
      r._sub = r.c.listen(aiReportControllerProvider(saved), (_, _) {});
      r.ctl(saved).choose(AiReportReason.other);
      await r.ctl(saved).send('O‘zbekcha ʻ ’ \' belgilar');
      expect(r.body(1), {'kind': 'saved_outfit', 'id': 'o1', 'reason': 'other', 'note': 'O‘zbekcha ʻ ’ \' belgilar'});
    });

    test('the colour profile: its id and the analysis time as the server gave it (UTC)', () async {
      final r = Reports();
      final target = AiReportTarget.colorProfile('cp1', DateTime.utc(2026, 10, 5, 10, 0, 0, 123, 456));
      await r.start(target);
      r.ctl(target).choose(AiReportReason.wrong);
      await r.ctl(target).send('   ');
      expect(r.body(), {
        'kind': 'color_profile',
        'id': 'cp1',
        'reason': 'wrong',
        'analyzedAt': '2026-10-05T10:00:00.123456Z',
      }, reason: 'a note of only spaces is none');
    });
  });

  group('states', () {
    test('editing: no reason at first, so nothing can be sent', () async {
      final r = Reports();
      await r.start();
      expect(r.state, const AiReportState());
      expect(r.state.canSend, isFalse);
      await r.ctl().send('izoh');
      expect(r.sent, isEmpty);
      r.ctl().choose(AiReportReason.wrong);
      expect(r.state.reason, AiReportReason.wrong);
      expect(r.state.canSend, isTrue);
    });

    test('sending, then sent (201): the choices are locked meanwhile and a second press sends nothing', () async {
      final r = Reports();
      await r.start();
      final gate = r.h.backend.gates[P.aiReports] = Gate();
      r.ctl().choose(AiReportReason.offensive);
      final first = r.ctl().send('');
      await pumpEventQueue();
      expect(r.state.status, AiReportStatus.sending);
      expect(r.state.canSend, isFalse);
      // A double tap, and a change of reason while it is sent: ignored.
      final second = r.ctl().send('');
      r.ctl().choose(AiReportReason.other);
      expect(r.state.reason, AiReportReason.offensive);
      gate.open();
      await Future.wait([first, second]);
      expect(r.sent, hasLength(1));
      expect(r.state, const AiReportState(reason: AiReportReason.offensive, status: AiReportStatus.sent));
      // Done: nothing more is sent.
      await r.ctl().send('');
      expect(r.sent, hasLength(1));
    });

    test('already reported (200): sent, the same as a new report', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [reportAlreadyThere()]);
      await r.start();
      r.ctl().choose(AiReportReason.dangerous);
      await r.ctl().send('');
      expect(r.state, const AiReportState(reason: AiReportReason.dangerous, status: AiReportStatus.sent));
    });

    test('NOT_FOUND: gone (the sheet closes, the surface reads again)', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [reportGone()]);
      await r.start();
      r.ctl().choose(AiReportReason.wrong);
      await r.ctl().send('izoh');
      expect(r.state, const AiReportState(reason: AiReportReason.wrong, status: AiReportStatus.gone));
    });
  });

  group('errors keep the reason and say why in the sheet', () {
    test('no network: the app\'s usual words; "Yuborish" tries again and succeeds', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [
        TransportFailure(DioExceptionType.connectionError, const SocketException('no route')),
        reportStored(),
      ]);
      await r.start();
      r.h.network.online = false;
      r.ctl().choose(AiReportReason.offensive);
      await r.ctl().send('izoh');
      expect(
        r.state,
        const AiReportState(
          reason: AiReportReason.offensive,
          error: 'Internet aloqasi yo‘q. Ulanishni tekshirib, qayta urinib ko‘ring.',
        ),
      );
      expect(r.state.canSend, isTrue);
      r.h.network.online = true;
      await r.ctl().send('izoh');
      expect(r.sent, hasLength(2));
      expect(r.state.status, AiReportStatus.sent);
    });

    test('a lost answer (timeout): the usual words; sending again is safe (same report back)', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [TransportFailure(DioExceptionType.receiveTimeout), reportAlreadyThere()]);
      await r.start();
      r.ctl().choose(AiReportReason.offensive);
      await r.ctl().send('');
      expect(r.state.status, AiReportStatus.editing);
      expect(r.state.error, const TimeoutFailure('receive').userMessage);
      await r.ctl().send('');
      expect(r.sent, hasLength(2));
      expect(r.state.status, AiReportStatus.sent);
    });

    test('RATE_LIMITED with Retry-After: how long to wait, rounded up', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [reportLimited(retryAfter: 2400)]);
      await r.start();
      r.ctl().choose(AiReportReason.other);
      await r.ctl().send('');
      expect(
        r.state,
        const AiReportState(
          reason: AiReportReason.other,
          error: 'Shikoyatlar juda ko‘p yuborildi. 40 daqiqadan so‘ng qayta urinib ko‘ring.',
        ),
      );
    });

    test('RATE_LIMITED without a wait: "Birozdan so‘ng"', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [reportLimited()]);
      await r.start();
      r.ctl().choose(AiReportReason.other);
      await r.ctl().send('');
      expect(r.state.error, 'Shikoyatlar juda ko‘p yuborildi. Birozdan so‘ng qayta urinib ko‘ring.');
    });

    test('VALIDATION_ERROR on the note: the server\'s words under it, until the note is edited', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [reportBadNote()]);
      await r.start();
      r.ctl().choose(AiReportReason.offensive);
      await r.ctl().send('izoh\u0007');
      expect(
        r.state,
        const AiReportState(reason: AiReportReason.offensive, noteError: 'Izohda ruxsat etilmagan belgi bor.'),
      );
      r.ctl().noteEdited();
      expect(r.state, const AiReportState(reason: AiReportReason.offensive));
    });

    test('VALIDATION_ERROR on another field: its words in the sheet', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [
        JsonReply(
          400,
          errorBody(
            'VALIDATION_ERROR',
            details: [
              {'path': 'id', 'message': 'Ko‘pi bilan 64 ta belgi.'},
            ],
          ),
        ),
      ]);
      await r.start();
      r.ctl().choose(AiReportReason.offensive);
      await r.ctl().send('');
      expect(r.state.error, 'Ko‘pi bilan 64 ta belgi.');
      expect(r.state.noteError, isNull);
    });

    test('a server error: the usual words, the reason kept', () async {
      final r = Reports();
      r.h.backend.script(P.aiReports, [JsonReply(500, errorBody('INTERNAL'))]);
      await r.start();
      r.ctl().choose(AiReportReason.dangerous);
      await r.ctl().send('');
      expect(r.state.reason, AiReportReason.dangerous);
      expect(r.state.status, AiReportStatus.editing);
      expect(r.state.error, isNotEmpty);
    });

    test('something that is not an API failure (a bug) is caught too: an error with a retry, never stuck', () async {
      final r = Reports(extra: [aiReportRepositoryProvider.overrideWithValue(_BrokenRepository())]);
      await r.start();
      r.ctl().choose(AiReportReason.wrong);
      await r.ctl().send('');
      expect(r.state.status, AiReportStatus.editing);
      expect(r.state.error, const UnexpectedErrorFailure('StateError').userMessage);
      expect(r.state.canSend, isTrue);
    });
  });

  test('the sheet closed while sending: the late answer touches nothing', () async {
    final r = Reports();
    await r.start();
    final gate = r.h.backend.gates[P.aiReports] = Gate();
    r.ctl().choose(AiReportReason.offensive);
    final sending = r.ctl().send('');
    await pumpEventQueue();
    r.close();
    await pumpEventQueue();
    gate.open();
    await expectLater(sending, completes);
    expect(r.sent, hasLength(1));
  });

  test('the logs hold the kind and the outcome, never the note', () async {
    final lines = <String>[];
    final sink = AppLog.sink;
    final policy = AppLog.policy;
    AppLog.sink = lines.add;
    AppLog.policy = LogPolicy.verbose;
    addTearDown(() {
      AppLog.sink = sink;
      AppLog.policy = policy;
    });
    final r = Reports();
    r.h.backend.script(P.aiReports, [reportBadNote(), reportStored()]);
    await r.start();
    r.ctl().choose(AiReportReason.offensive);
    await r.ctl().send('Maxfiy-izoh-Q7');
    await r.ctl().send('Maxfiy-izoh-Q7');
    expect(lines.where((l) => l.contains('ai report (stylistAnswer) not sent')), hasLength(1));
    expect(lines.where((l) => l.contains('Maxfiy-izoh-Q7')), isEmpty);
  });

  test('tooManyReportsText: the wait as people say it', () {
    expect(tooManyReportsText(const Duration(seconds: 45)), contains('45 soniyadan so‘ng'));
    expect(tooManyReportsText(const Duration(minutes: 59, seconds: 1)), contains('1 soatdan so‘ng'));
    expect(tooManyReportsText(null), contains('Birozdan so‘ng'));
  });

  test('the note rules: trimmed, empty is none, counted in UTF-16 units after trimming', () {
    expect(AiReportNote.toSend('  a \n'), 'a');
    expect(AiReportNote.toSend(' \n\t'), isNull);
    expect(AiReportNote.maxLength, 500);
    expect(AiReportNote.lengthOf('  ab \n'), 2, reason: 'trimmed first');
    expect(AiReportNote.lengthOf('😀'), 2, reason: 'UTF-16 code units, as the server counts');
  });
}
