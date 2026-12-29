import 'dart:async';

import 'package:atlas_mobile/app/reminder/domain/reminder.dart';
import 'package:atlas_mobile/app/reminder/reminder_controller.dart';
import 'package:atlas_mobile/core/l10n/l10n.dart';
import 'package:atlas_mobile/core/language/app_language.dart';
import 'package:atlas_mobile/core/language/app_language_controller.dart';
import 'package:atlas_mobile/core/language/providers.dart';
import 'package:atlas_mobile/core/logging/app_log.dart';
import 'package:atlas_mobile/core/session/auth_state.dart';
import 'package:atlas_mobile/core/session/local_user_data.dart';
import 'package:atlas_mobile/features/outfits/domain/calendar.dart';
import 'package:atlas_mobile/features/outfits/providers.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/outfits/outfit_fixtures.dart';
import '../../support/fake_http.dart';
import '../../support/fake_session.dart';

const invite = 'Xayrli tong! Bugun nima kiyamiz? Lookly obraz tanlab beradi.';

class Rem {
  Rem({SessionHarness? harness, DateTime? now}) : h = harness ?? SessionHarness(stored: pair(1)) {
    this.now = now ?? DateTime(2026, 12, 10, 7);
    c = ProviderContainer(
      overrides: [...appOverrides(h, reminderCard: true), reminderClockProvider.overrideWithValue(() => this.now)],
    );
    addTearDown(c.dispose);
    h.backend.handlers[P.calendar] = (_) => calendarReply;
  }

  final SessionHarness h;
  late DateTime now;
  late final ProviderContainer c;
  FakeReply calendarReply = JsonReply(200, calendarJson([]));

  ReminderController get ctl => c.read(reminderControllerProvider.notifier);
  ReminderState get state => c.read(reminderControllerProvider);
  List<List<Object?>> get scheduled => [
    for (final r in h.reminders.scheduled) [r.at, r.text],
  ];
  List<Map<String, String>> get reads => [for (final r in h.backend.to(P.calendar)) r.uri.queryParameters];

  /// Signs in (the stored session) and starts the reminder, as the app does.
  Future<void> start() async {
    await h.session.restore();
    c.listen(reminderControllerProvider, (_, _) {});
    await settle();
  }

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await pumpEventQueue();
    }
  }

  void store(String json) => h.kv.values[LocalUserData.reminderKey('u1')] = json;
  String? get stored => h.kv.values[LocalUserData.reminderKey('u1')];
}

void main() {
  // The controller listens to the app coming back, as in the app.
  TestWidgetsFlutterBinding.ensureInitialized();

  test('off at first: the card shows, nothing is asked, read or scheduled', () async {
    final r = Rem();
    await r.start();
    expect(r.state.loaded, isTrue);
    expect(r.state.cardVisible, isTrue);
    expect(r.state.settings.enabled, isFalse);
    expect(r.h.reminders.asked, 0);
    expect(r.h.reminders.scheduled, isEmpty);
    expect(r.reads, isEmpty);
  });

  test('"Yoqish" with permission given: 14 mornings at 08:00 with each day’s text', () async {
    final r = Rem()
      ..calendarReply = JsonReply(
        200,
        calendarJson([
          calendarDayJson('2026-12-10', summaryJson('a', name: 'Ofis kuni')),
          calendarDayJson('2026-12-11', summaryJson('b')),
        ]),
      );
    r.h.reminders.promptAnswer = true;
    await r.start();
    expect(await r.ctl.enableFromCard(), ReminderEnableResult.enabled);
    await r.settle();
    expect(r.h.reminders.asked, 1);
    expect(r.state.cardVisible, isFalse);
    expect(r.state.active, isTrue);
    expect(r.reads, [
      {'from': '2026-12-10', 'to': '2026-12-23'},
    ]);
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.take(3).toList(), [
      [DateTime(2026, 12, 10, 8), 'Bugungi obrazingiz: Ofis kuni'],
      [DateTime(2026, 12, 11, 8), 'Bugun uchun obraz tanlab qo‘ygansiz'],
      [DateTime(2026, 12, 12, 8), invite],
    ]);
    expect(
      ReminderSettings.decode(r.stored),
      const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true),
    );
  });

  test(
    '"Yoqish" with permission refused: the card goes, the reminder is wanted but blocked, nothing scheduled',
    () async {
      final r = Rem();
      r.h.reminders.promptAnswer = false;
      await r.start();
      expect(await r.ctl.enableFromCard(), ReminderEnableResult.refused);
      await r.settle();
      expect(r.state.cardVisible, isFalse);
      expect(r.state.blocked, isTrue, reason: 'Profile says why');
      expect(r.state.permission, ReminderPermission.denied);
      expect(r.h.reminders.scheduled, isEmpty);
      expect(r.reads, isEmpty);
      expect(
        ReminderSettings.decode(r.stored),
        const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true),
      );

      // Allowed later in the phone's settings: back in the app, it starts.
      r.h.reminders.permitted = true;
      await r.ctl.resumed();
      await r.settle();
      expect(r.scheduled, hasLength(14));
    },
  );

  test('a token refresh while the permission prompt is open: "Yoqish" still ends as answered', () async {
    final r = Rem();
    final prompt = r.h.reminders.openPrompt = Completer<bool>();
    r.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
    await r.start();
    final result = r.ctl.enableFromCard();
    await r.settle();
    await r.h.session.recover(sentGeneration: r.h.session.generation);
    await r.settle();
    expect(r.h.session.state, isA<Authenticated>());
    expect(r.h.backend.to(P.refresh), hasLength(1));
    prompt.complete(true);
    expect(await result, ReminderEnableResult.enabled);
    await r.settle();
    expect(r.state.active, isTrue);
    expect(r.scheduled, hasLength(14));
    expect(r.reads, hasLength(1));
    expect(ReminderSettings.decode(r.stored).enabled, isTrue);
  });

  test('a token refresh keeps the reminder as it is: not read or scheduled again', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    r.h.backend.script(P.refresh, [JsonReply(200, pairJson(2))]);
    await r.start();
    final replaced = r.h.reminders.replaced;
    final seen = <bool>[];
    r.c.listen(reminderControllerProvider, (_, s) => seen.add(s.loaded));
    await r.h.session.recover(sentGeneration: r.h.session.generation);
    await r.settle();
    expect(r.h.backend.to(P.refresh), hasLength(1));
    expect(seen, isNot(contains(false)), reason: 'the card and the setting never disappear');
    expect(r.reads, hasLength(1));
    expect(r.h.reminders.replaced, replaced);
  });

  test('"Keyinroq": the card never shows again, also after a restart', () async {
    final h = SessionHarness(stored: pair(1));
    final first = Rem(harness: h);
    await first.start();
    await first.ctl.dismissCard();
    expect(first.state.cardVisible, isFalse);
    expect(first.h.reminders.asked, 0);

    final again = Rem(harness: h);
    await again.start();
    expect(again.state.loaded, isTrue);
    expect(again.state.cardVisible, isFalse);
    expect(again.state.settings.enabled, isFalse);
  });

  test('on at start with permission: schedules without asking', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.h.reminders.asked, 0);
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 8), invite]);
  });

  test('on, but permission is gone: nothing is scheduled and the setting says why', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders
      ..permitted = false
      ..scheduled = planReminders(now: DateTime(2026, 12, 9, 7), time: ReminderTime.standard, days: const {});
    await r.start();
    expect(r.state.blocked, isTrue);
    expect(r.h.reminders.scheduled, isEmpty);
    expect(r.reads, isEmpty);
  });

  test('a calendar change schedules again with the new text', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.scheduled.first[1], invite);
    r.calendarReply = JsonReply(
      200,
      calendarJson([calendarDayJson('2026-12-10', summaryJson('a', name: 'Dam olish'))]),
    );
    r.c.read(calendarChangesProvider.notifier).changed();
    await r.settle();
    expect(r.reads, hasLength(2));
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 8), 'Bugungi obrazingiz: Dam olish']);
  });

  test('a language change schedules again in the new language', () async {
    addTearDown(() => AppStrings.use(AppLanguage.uz.locale));
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    // The language controller runs from the start, as in the app.
    final language = r.c.read(appLanguageControllerProvider);
    await r.start();
    expect(language.status, LanguageStatus.chosen);
    expect(r.scheduled.first[1], invite);
    await language.change(AppLanguage.ru);
    await r.settle();
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 8), 'Доброе утро! Что наденем сегодня? Lookly подберёт образ.']);
  });

  test('a signed-in start in Russian whose choice is read late: the reminders end up in Russian', () async {
    addTearDown(() => AppStrings.use(AppLanguage.uz.locale));
    final h = SessionHarness(stored: pair(1));
    h.kv.values[AppLanguageController.storageKey] = 'ru';
    h.kv.values[LocalUserData.languageSyncedKey('u1')] = 'ru';
    final slow = h.kv.readGates[AppLanguageController.storageKey] = Gate();
    final r = Rem(harness: h)
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    final language = r.c.read(appLanguageControllerProvider);
    await r.start();
    expect(r.scheduled.first[1], invite, reason: 'scheduled before the choice was read');
    slow.open();
    await r.settle();
    expect(language.language, AppLanguage.ru);
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 8), 'Доброе утро! Что наденем сегодня? Lookly подберёт образ.']);
  });

  test('a new time takes effect, and is kept', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    await r.ctl.setTime(ReminderTime.fromMinutes(9 * 60 + 30)!);
    await r.settle();
    expect(r.scheduled.first[0], DateTime(2026, 12, 10, 9, 30));
    expect(r.scheduled.last[0], DateTime(2026, 12, 23, 9, 30));
    expect(ReminderSettings.decode(r.stored).time.label, '09:30');
  });

  test('a time already past today starts tomorrow', () async {
    final r = Rem(now: DateTime(2026, 12, 10, 9))
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.reads.single, {'from': '2026-12-11', 'to': '2026-12-24'});
    expect(r.scheduled.first[0], DateTime(2026, 12, 11, 8));
  });

  test('turned off in Profile: the reminders are removed', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.scheduled, hasLength(14));
    await r.ctl.setEnabled(false);
    await r.settle();
    expect(r.h.reminders.scheduled, isEmpty);
    expect(ReminderSettings.decode(r.stored).enabled, isFalse);
  });

  test('turned on in Profile: asks; refused, it stays wanted and blocked until the phone allows it', () async {
    final r = Rem();
    r.h.reminders.promptAnswer = false;
    await r.start();
    await r.ctl.setEnabled(true);
    await r.settle();
    expect(r.h.reminders.asked, 1);
    expect(r.state.blocked, isTrue);
    expect(r.state.cardVisible, isFalse);
    expect(r.h.reminders.scheduled, isEmpty);

    await r.ctl.openSettings();
    expect(r.h.reminders.settingsOpened, 1);
    // Allowed in the phone's settings, then back in the app.
    r.h.reminders.permitted = true;
    await r.ctl.resumed();
    await r.settle();
    expect(r.state.active, isTrue);
    expect(r.scheduled, hasLength(14));
  });

  test('coming back reads the plan again (changed on another phone); the 14 days move on', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.scheduled.first[1], invite);
    r.calendarReply = JsonReply(200, calendarJson([calendarDayJson('2026-12-10', summaryJson('a', name: 'Ofis'))]));
    r.now = DateTime(2026, 12, 10, 7, 10);
    await r.ctl.resumed();
    await r.settle();
    expect(r.reads, hasLength(2));
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 8), 'Bugungi obrazingiz: Ofis']);

    r.now = DateTime(2026, 12, 11, 9);
    await r.ctl.resumed();
    await r.settle();
    expect(r.reads.last, {'from': '2026-12-12', 'to': '2026-12-25'});
    expect(r.scheduled.first[0], DateTime(2026, 12, 12, 8));
  });

  test('off and coming back: nothing is read', () async {
    final r = Rem()
      ..store(const ReminderSettings(enabled: false, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    await r.start();
    await r.ctl.resumed();
    await r.settle();
    expect(r.reads, isEmpty);
    expect(r.h.reminders.scheduled, isEmpty);
  });

  test('the permission cannot be read: the phone’s schedule is left as it is', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    final earlier = planReminders(now: DateTime(2026, 12, 9, 7), time: ReminderTime.standard, days: const {});
    r.h.reminders
      ..permitted = true
      ..scheduled = earlier
      ..permissionError = StateError('platform');
    await r.start();
    expect(r.state.permission, ReminderPermission.unknown);
    expect(r.h.reminders.cancelled, 0);
    expect(r.h.reminders.scheduled, earlier);
    expect(r.reads, isEmpty);
  });

  test('the calendar unreadable on later days: the 14 days still move on, from the last read plan', () async {
    final r = Rem()
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode())
      ..calendarReply = JsonReply(200, calendarJson([calendarDayJson('2026-12-11', summaryJson('a', name: 'Ofis'))]));
    r.h.reminders.permitted = true;
    await r.start();
    r.calendarReply = TransportFailure(DioExceptionType.connectionError);
    r.now = DateTime(2026, 12, 11, 7);
    await r.ctl.resumed();
    await r.settle();
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.first, [DateTime(2026, 12, 11, 8), 'Bugungi obrazingiz: Ofis']);
    expect(r.scheduled.last, [DateTime(2026, 12, 24, 8), invite]);
  });

  test('the calendar unreadable after a new time: plain mornings at the new time, not the old schedule', () async {
    final r = Rem()
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode())
      ..calendarReply = TransportFailure(DioExceptionType.connectionError);
    r.h.reminders
      ..permitted = true
      ..scheduled = planReminders(now: DateTime(2026, 12, 10, 6), time: ReminderTime.standard, days: const {});
    await r.start();
    expect(r.h.reminders.replaced, 0, reason: 'made for the stored time: kept');
    await r.ctl.setTime(ReminderTime.fromMinutes(9 * 60)!);
    await r.settle();
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 9), invite]);
    expect(r.scheduled, hasLength(14));
  });

  test('the calendar unreadable: what was scheduled stays; with nothing scheduled, plain mornings', () async {
    final r = Rem()
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode())
      ..calendarReply = TransportFailure(DioExceptionType.connectionError);
    r.h.reminders.permitted = true;
    await r.start();
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.every((s) => s[1] == invite), isTrue);

    // Planned meanwhile, read once, then the network goes again.
    r.calendarReply = JsonReply(200, calendarJson([calendarDayJson('2026-12-10', summaryJson('a', name: 'Ofis'))]));
    r.c.read(calendarChangesProvider.notifier).changed();
    await r.settle();
    expect(r.scheduled.first[1], 'Bugungi obrazingiz: Ofis');
    r.calendarReply = TransportFailure(DioExceptionType.connectionError);
    r.c.read(calendarChangesProvider.notifier).changed();
    await r.settle();
    expect(r.scheduled.first[1], 'Bugungi obrazingiz: Ofis');
  });

  test('the calendar unreadable at start: a schedule for another time is not kept', () async {
    // 09:00 was saved but its schedule never made it to the phone: the
    // phone still holds 08:00.
    final r = Rem()
      ..store(ReminderSettings(enabled: true, time: ReminderTime.fromMinutes(9 * 60)!, cardDone: true).encode())
      ..calendarReply = TransportFailure(DioExceptionType.connectionError);
    r.h.reminders
      ..permitted = true
      ..scheduled = planReminders(now: DateTime(2026, 12, 10, 6), time: ReminderTime.standard, days: const {});
    await r.start();
    expect(r.scheduled.first, [DateTime(2026, 12, 10, 9), invite]);
    expect(r.scheduled, hasLength(14));
  });

  test(
    "settings unreadable at start: the phone's schedule and the card are left alone until they can be read",
    () async {
      final r = Rem()
        ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
      final before = planReminders(
        now: DateTime(2026, 12, 10, 6),
        time: ReminderTime.standard,
        days: {CalendarDate(2026, 12, 10): 'Ofis'},
      );
      r.h.reminders
        ..permitted = true
        ..scheduled = before;
      await r.h.session.restore();
      r.h.kv.failReads = true;
      r.c.listen(reminderControllerProvider, (_, _) {});
      await r.settle();
      expect(r.state.loaded, isFalse);
      expect(r.state.cardVisible, isFalse);
      expect(r.h.reminders.scheduled, before);
      expect(r.h.reminders.cancelled, 0);

      r.h.kv.failReads = false;
      await r.ctl.resumed();
      await r.settle();
      expect(r.state.loaded, isTrue);
      expect(r.state.active, isTrue);
      expect(r.scheduled, hasLength(14));
    },
  );

  test("a removal that fails at sign-out is tried again: the last account's outfits never stay", () async {
    final r = Rem()
      ..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode())
      ..calendarReply = JsonReply(200, calendarJson([calendarDayJson('2026-12-11', summaryJson('a', name: 'Ofis'))]));
    r.h.reminders.permitted = true;
    r.h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    r.h.backend.script(P.emailVerify, [JsonReply(200, pairJson(2))]);
    await r.start();
    expect(r.scheduled[1], [DateTime(2026, 12, 11, 8), 'Bugungi obrazingiz: Ofis']);

    // The removal at sign-out fails; back in at once, the calendar cannot
    // be read.
    r.h.reminders.cancelFailures = 1;
    r.calendarReply = TransportFailure(DioExceptionType.connectionError);
    await r.h.session.logout();
    await r.h.session.signInWithEmail(email: 'a@test.local', code: '123456');
    await r.settle();
    expect(r.h.session.state, isA<Authenticated>());
    expect(r.scheduled, hasLength(14));
    expect(r.scheduled.every((s) => s[1] == invite), isTrue);
  });

  test('closed app: a later sign-out reaches nothing of the reminder', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    r.h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await r.start();
    final lines = <String>[];
    final sink = AppLog.sink;
    AppLog.sink = lines.add;
    addTearDown(() => AppLog.sink = sink);
    r.c.dispose();
    await r.h.session.logout();
    await r.settle();
    expect(lines.where((l) => l.contains('[E]') || l.contains('reminder')), isEmpty);
  });

  test('signing out removes the reminders', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    r.h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await r.start();
    expect(r.scheduled, hasLength(14));
    await r.h.session.logout();
    await r.settle();
    expect(r.h.reminders.scheduled, isEmpty);
    expect(r.state.loaded, isFalse);
  });

  test('signed out while the mornings are being scheduled: none of them is left', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders
      ..permitted = true
      ..pauseAfter = 3;
    final pause = r.h.reminders.schedulingPause = Completer<void>();
    r.h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    await r.start();
    expect(r.h.reminders.scheduled, hasLength(3), reason: 'half way');
    await r.h.session.logout();
    await r.settle();
    pause.complete();
    await r.settle();
    expect(r.h.reminders.scheduled, isEmpty);
  });

  test('signed out and straight back in while a schedule is being made: nothing from before is left', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders
      ..permitted = true
      ..scheduled = planReminders(now: DateTime(2026, 12, 9, 7), time: ReminderTime.standard, days: const {});
    final gate = Gate();
    r.h.backend.gates[P.calendar] = gate;
    r.h.backend.script(P.logout, [
      JsonReply(200, {'ok': true}),
    ]);
    r.h.backend.script(P.emailVerify, [JsonReply(200, pairJson(2))]);
    await r.start();
    // The calendar read hangs; meanwhile the user signs out and in again,
    // and this time the permission cannot be read (the new run changes
    // nothing on the phone by itself).
    await r.h.session.logout();
    r.h.reminders.permissionError = StateError('platform');
    await r.h.session.signInWithEmail(email: 'a@test.local', code: '123456');
    await r.settle();
    expect(r.h.session.state, isA<Authenticated>());
    gate.open();
    await r.settle();
    expect(r.h.reminders.scheduled, isEmpty);
  });

  test('the session expired: the reminders are removed', () async {
    final r = Rem()..store(const ReminderSettings(enabled: true, time: ReminderTime.standard, cardDone: true).encode());
    r.h.reminders.permitted = true;
    r.h.backend.script(P.refresh, [JsonReply(401, errorBody('SESSION_REVOKED'))]);
    await r.start();
    expect(r.scheduled, hasLength(14));
    await r.h.session.recover(sentGeneration: r.h.session.generation);
    await r.settle();
    expect(r.h.session.state, isA<SessionExpired>());
    expect(r.h.reminders.scheduled, isEmpty);
  });
}
