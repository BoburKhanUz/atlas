# Design references

Kept here, not under `docs/`: no image may be tracked under `docs/` (a test in
`apps/web/tests/unit/ai/real-data-validation.test.ts` keeps evaluation photos out of Git).
The app does not bundle this folder; its assets are under `assets/`.

Mockups the owner brought or approved, kept as the reference a stage builds to.
A mockup is a picture, not a specification: the app is built with its own design
tokens (`apps/mobile/lib/core/design/tokens.dart`), font (Manrope) and brand mark
(`apps/mobile/assets/brand/mark.png`), so colours, type and spacing follow the app
where the picture differs.

| File | Stage | Status | Notes |
|---|---|---|---|
| `m3-language-screen.jpg` | M3 | brought by the owner 2026-11-27 (made with ChatGPT); direction accepted, details open | The logo in the picture is not the Lookly mark: the app uses its own mark. The illustration is `m3-language-illustration.png`. Owner decision, 2026-11-28: the flags beside the languages stay (not UZ/EN/RU badges). Still open: the line under each language name. The title and the button follow the chosen language as soon as it is tapped. On small screens and at large text the illustration shrinks or is left out, so that the three choices and the button stay visible. |
| `m3-language-illustration.png` | M3 | brought by the owner 2026-11-27 (made with ChatGPT) | The illustration of the language screen, 1448×1086, enough for a phone 3× wide. Its background is near-white (#FDFDFD), not transparent: on the app's background (#FAF9FF) its edge would show, so M3 either cuts the background out or gives the screen a white background. In the app as WebP (about 60 KB). |
| `m3-language-profile.jpg` | M3 | brought by the owner 2026-11-27 | The language setting in the profile: UZ/EN/RU badges, "Telefoningiz tili" under the proposed language. |
| `m5-intro-1-photo.jpg`, `m5-intro-2-outfit.jpg`, `m5-intro-3-stylist.jpg` | M5 | brought by the owner 2026-11-27 | The three intro slides. Text drawn into the illustrations (the chat question, "+18°") cannot be translated: the app draws such text itself over illustrations without text, which have to be supplied at full resolution. |
| `m5-about.jpg` | M5 | brought by the owner 2026-11-27 | "About and help". The Telegram and email contacts and the questions-and-answers content are the owner's to give. |
| `m7-update-required.jpg` | M7 | brought by the owner 2026-11-27 | The update screen. The picture has a typo ("br" for "bir") and a white background; the app uses its own text and background. Its illustration has to be supplied at full resolution. |
| `m8-email-code.jpg`, `m8-phone-sign-in.jpg`, `m8-sms-code-error.jpg`, `m8-password-change.jpg`, `m8-password-reset-code.jpg` | M8 | brought by the owner 2026-11-27 | Codes and passwords. The password checklist shows the server's rules as they are (today: at least 8 characters); "letter and digit" is a new rule only if the owner decides it. The country code selector stays at +998 unless the owner decides to send SMS abroad. |
| `m5-intro-1-illustration.png`, `m5-intro-2-illustration.png`, `m5-intro-3-illustration.png` | M5 | brought by the owner 2026-11-27; in the app since M5.2 (`assets/illustrations/intro_*.webp`) | The slides' illustrations without text, 1448×1086 each; the app draws "+18°" and the question in the chat bubble itself, in the user's language. The sneakers of slide 2 carry a light curved shape on the side; the owner judged it a plain design element, not a brand's mark (2026-11-28), and the picture is used as it is. |
| `m8-register.jpg`, `m8-register-short.jpg` | M8 | brought by the owner 2026-11-28 | Sign-up with the optional birth date and the single consent box ("if I am under 18, my parent or guardian agrees"). Two variants kept by the owner's choice: with a "repeat the password" field and without it (recommended: without); the owner picks one when M8 is built. The password checklist sits under the first password field and shows the rules of 2026-11-28: at least 8 characters, a letter and a digit. |
| `m5-home.png` | M5 | brought by the owner 2026-12-01 (made with ChatGPT, "2027" style: bento cards, frosted-glass floating tab bar) | The Home screen. **In the app and approved by the owner** (M5.3, 2026-12-02). Decided: today's outfit is asked for automatically once per app run; the user's initial instead of a profile photo; the stylist is the sparkle on a violet circle everywhere (owner, 2026-12-01: "yulduzcha"), not the robot. The clothes come from the user's own photos, so they sit on tiles rather than floating. |
| `m5-wardrobe.png`, `m5-wardrobe-empty.png` | M5 | brought by the owner 2026-12-02 (made with ChatGPT from Claude's prompt, in Home's style) | The Wardrobe tab, full and empty. **In the app and approved by the owner** (M5.4, 2026-12-02); the "Obrazlar" tab now has the mockups' layers icon. Kept from the app: the category labels stay on one line ("Ko‘ylak (ayollar)" is not wrapped); the tab bar sits above the home indicator (owner's Home review); the empty state uses the approved intro illustration. |
| `weather/*.png` | M5 | brought by the owner 2026-12-01 | Weather icons in the Home mockup's 3D style, 1024×1024 with real transparency: `clear`, `partly_cloudy`, `cloudy`, `rain`, `thunderstorm`, `snow`, `fog` (the full set). `partly_cloudy` came at 1254 px with faint specks in its transparent background: the specks outside the drawing were removed and it was scaled to fill the same share of the square as the others (about 74%; `tool/design/clean_icon.py` does this for new icons). In the app as 320 px WebP with alpha (`assets/weather`). |
| `occasion/*.png` | M5 | brought by the owner 2026-12-01 | The "Qayerga borasiz?" icons in the Home mockup's style: `work`, `meeting` (Uchrashuv), `wedding`, `travel`, `casual` (Kundalik), `other`. Cleaned of the background specks and centred at 80% of a 1024 px square with `tool/design/clean_icon.py --fill 0.8`. In the app as 256 px WebP with alpha (`assets/occasion`), sized by visual weight (`clean_icon.py --weight 0.52`) so the wide handshake and plane look as large as the square briefcase; "Uchrashuv" is the `date` occasion. |
| `m7-update-illustration.png` | M7 | brought by the owner 2026-11-28 | The update screen's illustration without text, 1448×1086. In the app since M5.1 (`assets/illustrations/update.webp`). |

The app's copies of the illustrations (`apps/mobile/assets/illustrations/*.webp`) are these
pictures resized to 1170 px wide (a phone at 3×) and saved as WebP at quality 82
(Pillow, `Image.LANCZOS`, `method=6`): 19–36 KB each. Their background is near-white
(#FEFEFE), so the screens that show them are white.

The stylist avatar in the app (`assets/brand/stylist_avatar.webp`, 160 px) is the 3D sparkle circle cut from `m5-intro-3-illustration.png` (owner decision 2026-12-01, "yulduzcha"); nothing was drawn anew.
