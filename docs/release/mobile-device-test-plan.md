# ATLAS mobile: device test plan

Manual checks that automated tests can't do: they need real hardware, the real OS, platform pickers, the Keystore/Keychain, or signing. Fill in one copy per release candidate. **Every item starts as NOT TESTED.** Mark an item PASS only after you've run it on the device listed in the header; if it fails, mark it FAIL and link the issue.

Result values: `PASS` · `FAIL` · `NOT TESTED`

The owner follows a short Uzbek version of this plan on their phone,
[`device-checklist-uz.md`](device-checklist-uz.md) (F1.3); each of its steps names the IDs here, and the results
they report are recorded in this file.

## Run header

| Field | Value |
|---|---|
| Release candidate (commit SHA) | |
| Build (flavour, mode, config) | e.g. `release`, `config/staging.json` |
| Signing | release key / `-PallowDebugSigning=true` (local only) |
| Backend (URL, version) | |
| Tester, date | |
| Android devices (model, API level) | API 29+ device: · API 34+ device: |
| iOS devices (model, iOS version) | |

## Preparation

- Use a **staging** backend over https. Use a development (debug) build only for the debug-only items.
- Use a fresh test account per run. **Do not** use personal photos that contain other people or location metadata you don't want shared with the team.
- Test photos to copy to the device's gallery:
  - `apps/mobile/test/fixtures/images/` has a HEIC sample, a rotated reference and plain JPEG/PNG files.
  - Make the rest from a photo with readable text (the automated tests generate them in memory): eight copies with EXIF `Orientation` 1–8 (for example `exiftool -Orientation=6 -n img6.jpg`), one ~8000 px photo, and one with GPS tags (`exiftool -GPSLatitude=41.3 -GPSLatitudeRef=N -GPSLongitude=69.2 -GPSLongitudeRef=E gps.jpg`).
- To read logs, use `adb logcat` (Android) or Console.app (iOS). A **release** build must print nothing from the app.
- A35, A37 and A38 need e-mail on the staging server (`MAIL_TRANSPORT=smtp` and a working SMTP account, [`docs/deploy/staging.md`](../deploy/staging.md) section 2); A39 needs `MAIL_TRANSPORT=disabled`.
- A41–A42 call the real AI providers: every photo analysis, stylist question and outfit explanation is a billed request. Set the spending limit at the provider before the run: the owner's cap for the whole run is $5 (2026-12-19).
- A45 needs `adb`. Its native-crash and ANR steps need a debug build (`run-as` works only for a debuggable app) on Android 11+.

## Android

Run on **two devices or emulators**: API 29–33 (for example API 29 or 30) and API 34+. Items that need both say so.

| ID | Area | Check (steps → expected) | API 29+ | API 34+ | Notes |
|---|---|---|---|---|---|
| A01 | Install | Install the release APK (`flutter build apk --release` with a staging config) → it installs, launches, shows the sign-in screen | NOT TESTED | NOT TESTED | |
| A02 | Release APK | Release build with `config/development.json` → refuses to start (fail-closed config error), never talks to a local backend | NOT TESTED | NOT TESTED | |
| A03 | Cleartext | Release build pointed at an `http://` staging URL is refused at startup; with a debug build, `http://` to a non-local host is blocked by the network security config | NOT TESTED | NOT TESTED | |
| A04 | Camera | Wardrobe → Add → Camera → permission prompt appears only now → take a photo → preview → upload succeeds | NOT TESTED | NOT TESTED | |
| A05 | Camera denied | Deny camera → clear message; gallery still works; nothing crashes | NOT TESTED | NOT TESTED | |
| A06 | Gallery | Add → Gallery → pick a JPEG → upload succeeds | NOT TESTED | NOT TESTED | |
| A07 | Photo Picker | On API 33+ the system Photo Picker opens (no storage permission prompt); on API 29–32 the document picker/gallery opens | NOT TESTED | NOT TESTED | |
| A08 | HEIC | Pick a HEIC photo → converted to JPEG, uploads, shows correctly (or a clear "format not supported" message if the device can't decode HEIC) | NOT TESTED | NOT TESTED | |
| A09 | EXIF 1–8 | Upload the eight orientation fixtures → every thumbnail and detail image is upright | NOT TESTED | NOT TESTED | |
| A10 | Mirrored 2/4/5/7 | The mirrored fixtures are shown un-mirrored (text in the image reads left-to-right) | NOT TESTED | NOT TESTED | |
| A11 | Large photo | An ~8000 px photo is resized (longest side ≤ 4096) and uploads without running out of memory | NOT TESTED | NOT TESTED | |
| A12 | Metadata removal | Upload a photo with GPS EXIF → download the stored original from the backend storage → no EXIF/GPS left | NOT TESTED | NOT TESTED | |
| A13 | Process death / lost picker data | Developer options → "Don't keep activities" → pick a photo → the app recovers (lost picker data is retrieved or a clear "choose again" state; no crash) | NOT TESTED | NOT TESTED | |
| A14 | Interrupted upload | Start an upload, switch on airplane mode or kill the app mid-upload → reopen → the pending upload is recovered once (same Idempotency-Key), never duplicated | NOT TESTED | NOT TESTED | |
| A15 | Location permission | Home → "Ob-havoni ko‘rish" → prompt appears only after the tap → allow → weather shown | NOT TESTED | NOT TESTED | |
| A16 | Coarse location | The prompt offers approximate location only (no "precise" toggle requested); weather works with approximate | NOT TESTED | NOT TESTED | |
| A17 | Denied | Deny once → manual city offered; weather for the chosen city works | NOT TESTED | NOT TESTED | |
| A18 | Permanently denied | Deny twice ("don't ask again") → no prompt; "Sozlamalar" opens app settings | NOT TESTED | NOT TESTED | |
| A19 | Location service off | Turn location off system-wide → clear message, manual city offered, settings link works | NOT TESTED | NOT TESTED | |
| A20 | Location timeout | Indoors / no fix → times out (bounded) → manual city offered; no endless spinner | NOT TESTED | NOT TESTED | |
| A21 | Secure storage | Sign in → force-stop → reopen → still signed in; `adb backup`/device transfer does not carry tokens (backup disabled) | NOT TESTED | NOT TESTED | |
| A22 | Keystore | Clear app data → signed out; reinstall → signed out (no token survives) | NOT TESTED | NOT TESTED | |
| A23 | App restart | Kill and restart during each main screen → app restores the session and lands on Home | NOT TESTED | NOT TESTED | |
| A24 | Airplane mode | Airplane mode on → offline banner; cached screens stay; no data lost; off → GETs resume; no POST is repeated automatically | NOT TESTED | NOT TESTED | |
| A25 | Expired token | Leave the app idle beyond the access-token lifetime (or use a backend with a short `ACCESS_TOKEN_TTL_SECONDS`) → the next action refreshes silently, once | NOT TESTED | NOT TESTED | |
| A26 | 401 recovery | Revoke the session on the server (log out elsewhere / delete the session) → the app goes to sign-in with the right reason, no loop | NOT TESTED | NOT TESTED | |
| A27 | Signed media | Leave an item open past the signed-URL expiry → images reload with fresh URLs; no broken images | NOT TESTED | NOT TESTED | |
| A28 | Large image memory | Scroll a wardrobe of 50+ items with large photos → no OOM, smooth scrolling | NOT TESTED | NOT TESTED | |
| A29 | Keyboard / chat | Stylist chat: keyboard opens, input stays visible, send works; rotating or resizing keeps the draft | NOT TESTED | NOT TESTED | |
| A30 | 2× text | System font size at maximum (or 200 %) → every screen readable, no clipped buttons, chat input usable | NOT TESTED | NOT TESTED | |
| A31 | TalkBack | Main screens with TalkBack: every button announced; thumbnails not announced separately | NOT TESTED | NOT TESTED | |
| A32 | Release logs | Release build: `adb logcat` shows no app logs (no tokens, URLs, images, profile, location or chat text) | NOT TESTED | NOT TESTED | |
| A33 | Account deletion | Profile → delete account → type the confirmation → signed out with "Hisobingiz o‘chirildi."; signing in with the same number or address starts a new, empty account; another user on the same device is unaffected | NOT TESTED | NOT TESTED | |
| A34 | Colour profile switched off | Profile → colour profile → the notice, no selfie offered, no camera permission asked; the trash deletes an earlier profile | NOT TESTED | NOT TESTED | |
| A35 | A new account | Sign in with a new number or address and the code → "Yana bir qadam"; it can't be passed without a birth date and the required box (texts and 18+); there is no other box; the document links open the texts and back returns to it with the input kept. A birth date under 18: asked once whether it is right, then refused, also with an older date and after restarting the app. The first garment and the first chat message ask for the two AI consents in a sheet, both boxes unticked; "Hozir emas" sends nothing; Profile → "Roziliklar" gives and withdraws each on its own | NOT TESTED | NOT TESTED | |
| A36 | Legal documents | Profile → "Huquqiy hujjatlar" → both documents open and are readable at 2× text; the "Loyiha: …" notice shows while the texts are drafts | NOT TESTED | NOT TESTED | |
| A37 | Sign-in by e-mail code | "Email bilan kirish" → an address → the code arrives within a minute (check spam), in the app's language → it signs in; a wrong code says how many tries are left; the resend waits for its countdown; the phone keeps the code step while the mail app is open | NOT TESTED | NOT TESTED | |
| A38 | Sign-in methods | Profile → "Kirish usullari" → link the missing number or address with its code, then change it → the page shows the new one; sign out, sign in with it → the same account; an address of another account is refused after the right code | NOT TESTED | NOT TESTED | |
| A39 | E-mail codes unavailable | Staging with `MAIL_TRANSPORT=disabled`: no "Email bilan kirish" while SMS is on, no action beside the e-mail in "Kirish usullari"; with SMS off too, "Kirish hozircha yopiq" with "Qayta urinish" and the support contacts | NOT TESTED | NOT TESTED | |
| A40 | Crash reports | After the run, on the server: `deploy/compose.sh logs api \| grep '"client error"'` → one line per distinct error per app run, with platform, app version and route; no e-mail address, token or URL query in any line. Attach the lines to the run | NOT TESTED | NOT TESTED | |
| A41 | Real AI: photos | Real vision provider: a clear photo of one garment → sensible category and colour; a strongly blurred photo → "Rasm aniq emas…", no item created | NOT TESTED | NOT TESTED | |
| A42 | Real AI: stylist, outfits | Stylist question in Uzbek → the answer is in Uzbek and names only items from the wardrobe; outfit generation → explanation in Uzbek; each request has an `ai.call` log line with the provider, model and cost estimate | NOT TESTED | NOT TESTED | |
| A43 | Mobile data | Wi-Fi off, 4G/LTE: sign in, camera upload and a stylist question work; a slow answer shows progress and ends with an answer or a clear error, never an endless spinner | NOT TESTED | NOT TESTED | |
| A44 | Changed legal texts | On staging, make the account's consent older than the server's `legal.MinConsentVersion` (`UPDATE "LegalConsent" SET "version" = '2020-01-01.1' WHERE "userId" = …`) → at the next start, or at the next request of an open app, "Hujjatlar yangilandi" opens and nothing else does; the documents open from it; "Qabul qilaman" with the consent box ticked continues to the app (an account that never finished onboarding: to onboarding); "Chiqish" signs out; "Rozi emasman — hisobni o‘chirish" opens account deletion | NOT TESTED | NOT TESTED | |
| A45 | Crashes outside Dart | `adb shell am crash uz.lookly.app` → the app closes; open it again → within seconds the server log has one `client error` line with `"kind":"android_java"`, `"fatal":true`, the app version and an `errorType` of `android.app.RemoteServiceException…` (message `shell-induced crash`); the start after that sends nothing new. Android 11+ (not the API 29 device), debug build (its id ends in `.debug`): `adb shell run-as uz.lookly.app.debug kill -SEGV $(adb shell pidof uz.lookly.app.debug)` → open again → `"kind":"android_native"` with `SIGSEGV` (on Android 12+ also `#00 pc …` frames); `adb shell run-as uz.lookly.app.debug kill -STOP $(adb shell pidof uz.lookly.app.debug)`, tap the screen until "ATLAS isn't responding" → Close app → open again → `"kind":"android_anr"`. No line holds an e-mail address or a token | NOT TESTED | NOT TESTED | |
| A46 | Background removal | Add a garment from the camera on a plain and on a busy background → after "Rasm tayyorlanmoqda…" the preview shows the garment on a light background with a soft shadow below it (never reaching the picture's edge), cropped to it, with "Fonni olib tashlash" switched on; switching it off shows the original photo; upload either one → the wardrobe tile shows that version. Airplane mode right after a fresh install (model not downloaded yet) → the original photo and no switch, no error. A photo of a wall or the floor → the original photo, no switch | NOT TESTED | NOT TESTED | |
| A47 | Icon and brand | Launcher icon: the light "L" ribbon on the violet tile, named "Lookly" (also round and themed icons on Android 13+); while the app starts, the light screen with the coloured mark, then the splash with the same mark and "Lookly" without a flash between them; sign-in shows the mark and wordmark on the dark violet hero | NOT TESTED | NOT TESTED | |
| A48 | Update screen | On staging, in the admin panel (Tizim sozlamalari → Mobil ilova), set the Android minimum above the build's version with forced update on → open the app → "Yangi versiya chiqdi" from any screen, back does not leave it; the button opens the store link set there (or Lookly in Google Play when none is set); set the minimum back → after a restart the app opens as usual and the user is still signed in | NOT TESTED | NOT TESTED | |
| A49 | Optional update | In the admin panel set the released version above the build's (minimum below it), with notes → open the app → on Home the "Yangi versiya tayyor" sheet with the notes; "Keyinroq" closes it and it does not come back after a restart; "Yangilash" opens the store; raise the released version again → the sheet comes back at once | NOT TESTED | NOT TESTED | |
| A50 | Maintenance | In the admin panel turn on "Texnik tanaffus" with a message and an end time → pull to refresh on Home → "Texnik tanaffus" with the message, the end in Tashkent time and the contacts; "Qayta tekshirish" says it still lasts; turn it off → within a minute (or on "Qayta tekshirish") Home opens with its data, still signed in; the website keeps working throughout | NOT TESTED | NOT TESTED | |
| A51 | Morning reminder (G3) | Profile → "Ertalabki eslatma" on → allow notifications → set the time 2–3 minutes ahead → close the app → a notification about today's outfit arrives near that time (Android may deliver it a few minutes late); tapping it opens the app. Notifications refused in the system settings → the screen says so, no error | NOT TESTED | NOT TESTED | |
| A52 | Calendar (G3) | Kalendar → today → choose a saved outfit → "Kiydim" → the day shows it, after a restart too; "Bugun kiydim" on an outfit's page marks today the same way | NOT TESTED | NOT TESTED | |
| A53 | Wardrobe statistics (G1) | Profile → "Garderob statistikasi" → counts by kind and colour, the season, a balance score 0–100 with its parts and up to three tips, matching the wardrobe; an empty wardrobe → "Kiyim qo‘shing: …" | NOT TESTED | NOT TESTED | |
| A54 | Stylist pictures and quick replies (G2) | A stylist answer that names wardrobe items shows their pictures; "Obraz sifatida saqlash" saves the outfit; "Boshqa variant", "Rasmiyroq", "Aksessuar qo‘sh" each get a new answer | NOT TESTED | NOT TESTED | |
| A55 | Share an outfit (R2) | An outfit with photos → the round share button beside the save pill → it spins briefly, then the phone's share sheet opens with the picture (title, the items with their names, the Lookly mark and lookly.uz) and the caption "Bugungi obrazim: …"; send it to Telegram (picture and caption arrive) and to Instagram Stories; close the sheet without choosing → nothing is said; flight mode → "Internet aloqasi yo‘q…"; an outfit whose items have no photo → no share button | NOT TESTED | NOT TESTED | |
| A56 | Several photos at once (R1) | Wardrobe → Qo‘shish → Galereyadan tanlash → pick 5 photos → they are sent one after another ("Rasm 3 / 5 yuborilmoqda…"), then "5 tadan 5 tasi qo‘shildi"; each appears in the wardrobe as an analysing tile; pick 12 → 10 are sent and "Yana 2 ta rasm tanlangan edi…" says two were left out; with the day's analysis limit reached partway, the rest are not sent and the summary says so | NOT TESTED | NOT TESTED | |
| A57 | Sign-in through Telegram (TG2) | A server with a connected bot and "Telegram orqali kirish" on, a number without an account → the button → Telegram opens on the bot → "Start" → "Raqamni ulashish" → a code arrives; back in the app the steps and the code boxes wait → the code opens "Yana bir qadam". Again after signing out: the bot sends a code without asking for the number. Also on a phone without Telegram: the browser opens | NOT TESTED | NOT TESTED | |
| A58 | Telegram, a number with an account (TG2) | An account made by SMS, a Telegram never used with it → after the bot's code the app says why one SMS is needed → its code signs in to the same account; next time no SMS. With "SMS orqali kirish" off: "SMS hozir ishlamayapti" and the way to the e-mail | NOT TESTED | NOT TESTED | |
| A59 | Telegram, the app ended meanwhile (TG2) | While Telegram is in front, swipe the app away → open it → the same step is there and the code works; the same on the SMS code, with its countdown; after 15 minutes the first sign-in screen instead | NOT TESTED | NOT TESTED | |
| A60 | Linking Telegram in the profile (TG3) | A server with a connected bot and the notifications on → Profile → "Telegram" → "Telegramni ulash" → Telegram opens on the bot → "Start" → a code arrives; swipe the app away and open it: the code step is there → the code links, and the bot says so. A second Lookly account with the same Telegram: "Bu Telegram band" | NOT TESTED | NOT TESTED | |
| A61 | What the bot sends (TG3) | Morning outfit on, the time a few minutes ahead in half hours (05:00–12:00) → an outfit arrives; without shoes in the wardrobe none does. Block the bot, open the page: the notice; "Botni ochish" → "Start" → back: the notice is gone. "Uzish" → one last message, that it is unlinked, then none | NOT TESTED | NOT TESTED | |
| A62 | "Olishga arziydimi?" (BA2.6) | Switch on (Admin → Sozlamalar), at least three clothes in the wardrobe → Home’s tile or "+" → camera, one garment → the photo stays on the waiting page without a jump → a verdict; "Noto‘g‘ri tanidimi?" → another kind → the verdict changes at once and the day’s number does not. The same from the gallery with a screenshot of a shop | NOT TESTED | NOT TESTED | |
| A63 | The check’s bad paths (BA2.6) | Airplane mode → photo → "Qayta yuborish" sends it once the network is back; "Bekor qilish" while it is analysed; a photo of a room → "Bitta kiyim aniq ko‘rinmadi" → "Qayta suratga olish" opens the camera; swipe the app away while it is analysed → the check is in "Oxirgi tekshiruvlar"; Android with "Don’t keep activities" on: the photo just taken waits for "Tekshirishga yuborish" | NOT TESTED | NOT TESTED | |
| A64 | "Sotib oldim" and the switch (BA2.6) | "Sotib oldim, garderobga qo‘sh" → the garment’s page opens, it is in the wardrobe once, and the check says "Garderobda ko‘rish". Switch off in the admin panel, reopen the app: Home has no tile and "+" adds clothes at once | NOT TESTED | NOT TESTED | |

## iOS

**Needs a Mac with Xcode and a physical iPhone.** Nothing below has been run. The Linux environment used to build this release can't build or sign iOS.

| ID | Area | Check (steps → expected) | Result | Notes |
|---|---|---|---|---|
| I01 | Real build | `flutter build ios --release --dart-define-from-file=config/staging.json` succeeds on macOS | NOT TESTED | |
| I02 | Debug build | `flutter run` on a simulator and on a device with `config/development.json` (`http://localhost:3000`) | NOT TESTED | |
| I03 | Release archive | Xcode → Product → Archive succeeds; the archive validates in the Organizer | NOT TESTED | |
| I04 | Signing | Team, bundle id `uz.lookly.app`, provisioning profile and distribution certificate are correct; the archive is signed for App Store / TestFlight | NOT TESTED | |
| I05 | Camera permission | Add item → Camera → `NSCameraUsageDescription` prompt shown only now; deny → clear message | NOT TESTED | |
| I06 | Photo library permission | Add item → Gallery → limited/full library and PHPicker behave; `NSPhotoLibraryUsageDescription` text is correct | NOT TESTED | |
| I07 | HEIC | Pick a HEIC photo (iPhone default) → converted to JPEG, uploads, upright | NOT TESTED | |
| I08 | Image picker | Camera and gallery return images; cancelling returns to the screen without errors | NOT TESTED | |
| I09 | Keychain persistence | Sign in → kill → reopen → signed in. Delete and reinstall → signed out, and the intro slides show again (the app empties the Keychain on the first run after an install) | NOT TESTED | |
| I10 | Location permission | "When in use" prompt only after the tap; approximate location works; denied → manual city | NOT TESTED | |
| I11 | App lifecycle | Background → foreground: stale weather refreshes; session restored; no duplicate requests | NOT TESTED | |
| I12 | Privacy manifest | `PrivacyInfo.xcprivacy` present for the app and required-reason APIs declared (including plugins); Xcode privacy report has no errors | NOT TESTED | |
| I13 | Export compliance | `ITSAppUsesNonExemptEncryption` set correctly (the app uses only standard HTTPS); App Store Connect accepts the build | NOT TESTED | |
| I14 | VoiceOver / Dynamic Type | Main screens with VoiceOver and the largest text size | NOT TESTED | |
| I15 | Release logs | Release build: Console.app shows no app logs | NOT TESTED | |
| I16 | Consent, reset, crash reports | A35–A40 and A44 on the iPhone; the reset link opens in Safari | NOT TESTED | |
| I17 | Background removal (G4) | iOS 17+: add a garment on a plain and on a busy background → the preview shows it on a light background with a soft shadow, "Fonni olib tashlash" switched on; switching it off shows the original; upload either one → the wardrobe tile shows that version; it takes no more than a few seconds. A photo of a wall or a dark photo → the original, no switch, no error. iOS 16 or older (if a device is available) → the original, no switch, no message | NOT TESTED | |
| I18 | Share an outfit (R2) | A55 on the iPhone; in the share sheet "Save Image" asks once with the photo-library text ("Lookly obraz rasmini Rasmlar (Photos) ilovasiga…") and the picture lands in Photos; deny → the sheet closes, no error | NOT TESTED | |
| I19 | Sign-in through Telegram (TG2) | With "iPhone’da ham" on: A57–A59 on the iPhone, with Telegram installed and without it (Safari opens); off: no Telegram button | NOT TESTED | |
| I20 | The profile's Telegram (TG3) | A60 and A61 on the iPhone, with Telegram installed and without it (Safari opens) | NOT TESTED | |
| I21 | "Olishga arziydimi?" (BA2.6) | A62–A64 on the iPhone; the swipe from the left edge closes the waiting and the verdict pages | NOT TESTED | |

## Sign-off

| | Name | Date | Result |
|---|---|---|---|
| Android | | | |
| iOS | | | |
