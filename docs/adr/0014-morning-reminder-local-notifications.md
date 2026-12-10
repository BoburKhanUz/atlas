# 0014. The morning reminder is a local notification scheduled on the phone

- Status: accepted
- Date: 2026-12-10
- Decided by: the engineer (within the owner-approved G3 plan, `docs/plan/G3.md`)

## Context

G3 adds a morning reminder: every day at a time the user picks (05:00 to 12:00, in
30-minute steps, 08:00 by default), the phone shows "Bugungi obrazingiz: <name>" when
the day has a planned outfit, or an invitation to pick one when it has none. The
owner decided that the permission is asked from a Home card shown once, and that the
time and on/off live in Profile (2026-12-10).

The app had no notification code. Lookly has no push service (no Firebase project, no
APNs key, no server-side scheduler for users), and the reminder's text depends only on
the user's own calendar, which the app can read.

## Decision

- **Local notifications through `flutter_local_notifications`** (with `timezone`,
  which its scheduling API needs). Nothing is sent by the server and nothing about the
  reminder leaves the phone. The server keeps only the calendar.
- **A rolling 14-day schedule.** The app schedules one notification per morning for
  the next 14 days, each with that day's text, read from `GET /api/v1/calendar`. It
  schedules them again when the app starts, whenever it comes back to the foreground
  while the reminder is on (so a plan changed on another phone is picked up), after
  every calendar change (also when the screen that made it has closed by the time the
  server answers), and after a change of time or on/off. If the app is not opened for 14 days the reminders
  stop; this is stated in the spec.
- **UTC instants, no time zone database.** The morning is computed on the phone's own
  clock (`DateTime(y, m, d, hh, mm)`) and handed to the plugin as the same instant in
  UTC. This avoids a device-time-zone plugin and the time zone database. A change of
  the phone's time zone takes effect at the next schedule (the next app start or
  return).
- **Inexact on Android** (`AndroidScheduleMode.inexactAllowWhileIdle`): Android may
  deliver a reminder a few minutes late, and the app needs no exact-alarm permission,
  which Google Play restricts. One notification channel, "Ertalabki eslatma".
- **Permission only on the user's request.** iOS is initialised without asking;
  Android 13+ asks only from "Yoqish" on the Home card or the Profile switch. A refused
  permission (from the card or from Profile) leaves the setting on but blocked:
  Profile says so and opens the app's page in the phone's settings (through
  `Geolocator.openAppSettings`, already a dependency). When the permission cannot be
  read at all (a platform error), the phone's schedule is left as it is.
- **When nothing is scheduled:** the reminder is off, the permission is refused, or
  the user signs out or the session expires (all scheduled reminders are cancelled,
  after any schedule still being made, so none of the previous account's mornings is
  left; the sign-out is heard from the session itself, so signing straight back in
  cannot hide it, and a removal that fails is tried again by the next run). A stored
  session that cannot be read counts as signed out here: the next person to sign in may
  be someone else. A token refresh or a profile change keeps the same user and changes nothing.
  The settings are kept per user in secure storage (`LocalUserData.reminderKey`) and
  removed with the account.
- **If the calendar cannot be read,** the mornings are planned from the last read in
  this run (days it does not cover get the plain text), so the 14 days still move on.
  With no read yet in this run, the schedule already on the phone is kept while it is
  this account's and for the current time (each notification carries its time, read
  back from the phone); otherwise the plain morning text is scheduled, so a reminder
  still comes.
- **If the settings cannot be read** (secure storage unavailable), nothing is shown or
  changed until they can: the phone's schedule stays and the Home card does not appear;
  the next return to the app reads them again.
- **Platform setup it requires:**
  - Android: `compileSdk` 37 (above Flutter's 36; `targetSdk` stays Flutter's) and the
    Android Gradle Plugin 9.1.1, both minimums of the plugin; core library desugaring
    (`desugar_jdk_libs`), the plugin's two receivers
    and `RECEIVE_BOOT_COMPLETED` so reminders survive a restart and an app update, a
    white `ic_notification` drawable, and `res/raw/keep.xml` so resource shrinking keeps
    that drawable (it is referenced only by name).
  - iOS: `AppDelegate` sets itself as the `UNUserNotificationCenter` delegate so taps
    and foreground presentation reach the plugin.
- **Code placement:** `lib/app/reminder/` (domain rules, the store, the plugin adapter
  behind an interface, the controller and its two widgets). It is in the app layer
  because it composes the session, the outfits calendar and Profile; the features do
  not import it. Profile receives the setting through a widget slot from the router.

## Consequences

- No push infrastructure, no server cost, no personal data in a third-party push
  service.
- The text shown on the lock screen can contain the user's own outfit name.
- The app checks only whether notifications are allowed for the whole app. If the user
  turns off just the "Ertalabki eslatma" channel in Android's settings, nothing arrives
  and Profile does not say why.
- A reminder can be stale by one change made on another device until the app is opened
  on this phone.
- The reminder stops after 14 days without opening the app; reviving it needs a push
  service, out of scope for G3.
- Unit and widget tests use a fake of the notification interface; a real notification
  on an Android device and on an iPhone is a manual check before release.

## Alternatives considered

- **Server push (FCM/APNs):** would work without opening the app, but needs a Firebase
  project, APNs keys, device tokens stored on the server and a scheduler per user's time
  zone; far more to build and secure for one daily text the phone can compose itself.
- **`zonedSchedule` with `matchDateTimeComponents: time`** (one repeating notification):
  cannot carry a different text per day, which the owner's decision requires.
- **Exact alarms on Android:** need `SCHEDULE_EXACT_ALARM` or `USE_EXACT_ALARM`, which
  Google Play limits to alarm and calendar apps; a few minutes' delay is acceptable.
- **`flutter_timezone` plus the time zone database:** adds a plugin and the database
  only to name the zone, while UTC instants computed from the phone's clock give the
  same result for a 14-day schedule.
