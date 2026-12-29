# Glossary

Domain terms used across code, API and docs. One meaning per term. The Uzbek column
is the word users see in the app; code and API use the English term.

| Term | Uzbek (UI) | Meaning | Avoid |
|---|---|---|---|
| **Wardrobe** | Garderob | All clothing items one user owns in Lookly. | closet, collection |
| **Item** (wardrobe item) | Kiyim | One physical garment, shoe or accessory, with its photo and attributes. | product, piece, garment record |
| **Upload** | Yuklangan rasm | A photo the server accepted that is not an item yet (B12): analysing, failed ("Qayta urinish") or rejected (no single garment, or a photo the AI refused; removed with a notice). In the Go code an upload is `wardrobe.Accepted` (`wardrobe.Upload` is the photo as sent). When its analysis is done it becomes the item with the same id. | pending item, draft |
| **Attributes** | Xususiyatlar | Catalog values of an item: category, subcategory, colours, pattern, material, sleeve length, fit, style, season, gender, formality. Always catalog ids, never free text. | tags, labels |
| **Catalog** | — | The fixed lists of allowed attribute values and their Uzbek labels (`apps/api/internal/catalog/catalog.json`, the source since B7.6). | taxonomy |
| **Analysis** | Tahlil | Turning an item photo into attributes (AI vision, with a deterministic fallback). | detection, recognition |
| **Correction** | Tuzatish | A user's change to an analysed attribute; kept in the item's correction log. | edit, override |
| **Cut-out** | Fonni olib tashlash | The item photo with its background removed on the device (Android; iOS 17+), on the cut-out colour (since G4 with a soft shadow). | mask, segmentation |
| **Outfit** | Obraz | A set of the user's own items worn together (top, bottom, shoes, optional layers). | look, combo, set |
| **Candidate** | Variant | An outfit the engine proposes in one generate request, before the user saves it. | suggestion, option |
| **Outfit engine** | — | The deterministic rules that build and score candidates from the wardrobe, weather and occasion. | algorithm, recommender |
| **Occasion** | Vaziyat | What the outfit is for: work, wedding, meeting, walk, sport, and so on. | event, context |
| **Stylist** | Stilist | The AI chat that answers using only the user's wardrobe. | assistant, bot, chatbot |
| **Conversation** | Suhbat | One stylist chat thread with its messages. | chat session, thread |
| **Answer state** | Stilist yozmoqda… / Javob olinmadi | Where a user's message stands with its stylist's answer (B12-2): `answering` (the worker is preparing it), `answered`, or `failed` ("Qayta urinish" on the conversation's last message). The message is stored and shown at once; the answer never arrives inside the request. | pending, typing, job status |
| **Stylist's choice** | Stilist tanlovi | The candidate the stylist picks among one generation's outfits, with its explanation (B12-2). The worker makes it after the outfits were answered (`pickId`, `GET /outfits/picks/{id}`: `pending`, `done` or `none`); the app labels that outfit without changing the order. `none` when it fails; no choice at all (`pickId` null) for Home's automatic request, or when the AI is not used for the user, the day's limit is spent or the user already has two choices pending; cleared a day after the generation. | ranking, rerank, recommendation, fallback |
| **Automatic request** | Avtomatik so‘rov | Home's own request for today's outfit, sent without the user asking (`automatic: true` on generate): the engine's outfits only, no stylist's choice, nothing of the day's outfit limit (owner decision 2026-12-19). A request the user makes (an occasion, "Boshqa variant") is not one. | background request, free request |
| **Quick reply** | Tezkor javob | A ready follow-up under the newest stylist answer that shows clothes ("Boshqa variant", "Rasmiyroq", "Aksessuar qo‘sh"); a tap sends its fixed words as an ordinary message. | chip, suggestion |
| **Colour profile** | Rang profili | Undertone and season derived from a selfie by a deterministic analyser; the selfie is never stored. | skin analysis |
| **Consent** | Rozilik | The user's acceptance of the current legal version and confirmation of being 18 or older; required, with an adult's birth date, for every authenticated feature. | agreement, terms acceptance |
| **AI consents** | — (wording with the legal texts) | Two consents, each given and withdrawn on its own and none a condition of having an account (A1, ADR 0024): `ai_processing`, to the AI service processing the user's photos, messages and summary, and `cross_border`, to that data leaving Uzbekistan. Every AI function needs both. | AI agreement, one "AI consent" |
| **Consent step** | — | The screen and the gate that hold an account until it accepts the current texts and has an adult's birth date (`consentRequired`, `ageStatus`). | re-consent only, age gate |
| **Underage block** | "18 yoshga to‘lmagan" | The block reason for an account there is reason to believe is of someone under 18, whatever date it gave (A1). | age ban |
| **Quota** | Kvota; in the admin panel "Kunlik limit" (owner decision, 2026-12-06) | Per-user daily limit of AI calls per feature (Tashkent day). | rate limit (that is a different mechanism) |
| **Phone sign-in** | Telefon raqam bilan kirish | Signing in with an Uzbek mobile number (+998) and an SMS code (B9); a new number makes a phone-only account. Works only while the admin switch "SMS orqali kirish" is on and the server has an SMS provider. | OTP login, passwordless |
| **SMS code** | SMS kod | The six-digit code sent by SMS for phone sign-in or for linking a number: valid 5 minutes, 5 tries, one at a time per number (or per account when linking); only its keyed hash is stored. | OTP, PIN, password |
| **Phone-only account** | — | An account made by phone sign-in: a number, no e-mail and no password. The admin panel names it by its number. | guest, anonymous account |
| **E-mail code** | Emailga yuborilgan kod | The six-digit code e-mailed to confirm the address at registration (while the admin switch "Emailni kod bilan tasdiqlash" is on) or to reset the password inside the app (B9): valid 10 minutes, 5 tries, one at a time per address and purpose; only its keyed hash is stored. | OTP, PIN, password, verification link |
| **Linked number** | Telefon raqami ("Telefon raqami bog‘landi.") | The phone number on an account, verified by an SMS code from the profile or set by phone sign-in; one account per number. | secondary login, alias |
| **Session family** | — | All refresh tokens descended from one login; reuse of an old token revokes the whole family. | token chain |
| **Wardrobe statistics** | Garderob statistikasi | The profile's page of counts of one wardrobe (G1): items by kind and main colour, the current season's readiness and the wardrobe balance. | analytics, report |
| **Wardrobe balance** | Garderob balansi | A 0–100 score of how well a wardrobe makes outfits (G1): key kinds, seasons, base colours, tops to bottoms; only from 5 items. | wardrobe score, health |
| **Key kinds** | Asosiy turlar | The four kinds the balance checks: a top (shirt or dress), a bottom (pants or dress), shoes, outerwear. | essentials |
| **Base colour** | Bazaviy rang | An item main colour from G1's fixed list (white, black, gray, beige, navy, cream, ivory, tan, khaki, brown) that goes with most others; not the outfit engine's narrower "neutral". | basic colour |
| **Season readiness** | The "Hozir: …" card ("Hozir: Qish") | Whether the items that fit the current Tashkent season include a top, a bottom and shoes (in autumn and winter also outerwear), and which of these are missing. | season coverage |
| **Outfit calendar** | Kalendar | The fourth tab in Obrazlar (G3): one saved outfit per day, planned up to 60 days ahead, and the days it was worn. | planner, schedule, diary |
| **Worn** | Kiyildi ("Kiydim", "Bugun kiydim") | The mark that the day's outfit was actually worn; today and the past 30 days only. | done, checked |
| **Morning reminder** | Ertalabki eslatma | A notification the phone shows every morning at the user's time (05:00–12:00, 08:00 by default) with the day's planned outfit, scheduled on the phone 14 days ahead (G3, ADR 0014); nothing is sent by the server. | push, alarm, alert |
| **Premium** | Premium | The paid tier (B11): higher daily AI limits and the features the admin marks Premium-only (by default the colour profile, the wardrobe balance with its tips, an unlimited wardrobe). Sold only to the accounts payments are on for (the payments audience). For everyone else nothing is locked; a paid Premium and a running trial last to their end with Premium's limits, and nobody else is Premium (the server's own limits). | pro, plus, VIP |
| **Free tier** | Bepul | An account without Premium while payments are on: the free limits and up to the free wardrobe limit (10 items by default, owner decision 2026-12-24; items above it stay, only adding is refused with `WARDROBE_LIMIT_REACHED`). | basic plan, trial (that is below) |
| **Trial** | Bepul sinov | 7 days of Premium without payment, once per account, while payments are on. | free plan, demo |
| **Subscription** (grant) | Obuna | One period of Premium given to a user: a trial, a website payment (Click, Payme) or a store subscription (Google Play, App Store). A user is Premium while an active grant's period holds now; its state is shown as active, trial, expired or refunded ("renewed" is an event: the same grant got a later end). | plan, licence |
| **Order** | Buyurtma | What a user chose to pay on the website: the plan, the amount in tiyin and the provider. Paid only when the provider confirms it to the server (never from the return page); expires unpaid after 24 hours (Click) or 12 (Payme). | invoice, cart |
| **Store account token** (`storeAccountToken`) | — | A random id per user the app gives the store with each purchase (Google's `obfuscatedAccountId`, Apple's `appAccountToken`), so the server knows which account a store purchase was made for. | user id (it is not one) |
| **Tiyin** | tiyin | A hundredth of a so‘m; all money is stored and sent as whole tiyin, never as a fraction. | cents, kopeks |
| **Purchase check** | Xarid tekshiruvi ("Do‘kondagi kiyimni tekshirish") | One photo of a garment the user thinks of buying, its analysis and its result (BA2, "Xarid maslahati"); never a wardrobe item until added with "Sotib oldim", and kept 7 days either way (an added check's photo is the item's and stays with it). The result is worked out from the wardrobe as it is on every read. | scan, product check |
| **Checked garment** | Do‘kondagi kiyim | The garment in a purchase check: not owned, so not an item, until "Sotib oldim" makes one of it. | product, candidate, item |
| **Verdict** | Xulosa ("Olsa arziydi", "O‘ylab ko‘ring", "Shart emas") | The level fixed rules give a purchase check (`worth_it`, `think`, `skip`), with its reasons and its text. | score, rating, recommendation |
| **Near-duplicate** | Deyarli bir xil | A wardrobe item of the same kind as the checked garment, with a close main colour and the same pattern. | clone, copy |
| **Contract** | — | `docs/api/openapi.json`: the API every client and server must match exactly. | spec, schema (ambiguous) |

## Admin panel (B8, W2)

The admin panel's words. Its pages are in Uzbek like the app; code and the API use the
English term.

| Term | Uzbek (UI) | Meaning | Avoid |
|---|---|---|---|
| **Admin panel** | Admin panel | The website's pages under `/admin` for running Lookly (B8, W2); its own accounts, apart from users'. | back office, CMS |
| **Admin** (role) | Admin | An admin account that reads the panel, blocks and unblocks users. Never a user account. | moderator, staff |
| **Super Admin** | Super Admin | An admin who also deletes accounts, changes the settings and manages admins. The first one is made on the server (`lookly admin create`). | owner (a person, not a role), root |
| **Invite** | Taklif | The e-mailed link (24 hours, single use) through which a new admin sets a password and an authenticator. | sign-up, registration |
| **Two-factor authentication** | 2FA, autentifikator | The authenticator app's six-digit code (TOTP) asked after the password at every admin sign-in and for a deletion. | OTP, PIN |
| **Block** | Bloklash | An admin's mark on a user (time, admin, reason, note): their sessions end and the API answers `ACCOUNT_BLOCKED`; the data stays. Lifted by unblocking (Blokdan chiqarish). | ban, suspend |
| **Audit log** | Audit jurnali | Every admin action and server command: who, what, when, the target and the address. Kept 2 years. | history, activity log |
| **AI call record** | — | One row per AI provider call (`AiCall`): part, provider, model, outcome, time taken, tokens, cost; no user and no text. Kept 13 months. | AI log |
| **AI part** | Bo‘lim | Which feature an AI call served: clothing analysis, outfit explanation (the stylist's choice; `outfit_explanation`), stylist chat, colour analysis (`feature` in the API). | module |
| **AI budget** | AI byudjeti | The monthly AI cost limit in dollars a Super Admin sets; warnings e-mailed at 70% and 90%. It never stops the AI. | quota (that is per user), cap |
| **Outfit generation record** | — | One row per outfit generation that answered (`OutfitGeneration`): when, whose, the occasion, how many candidates. For a day it also holds the candidates the stylist is asked about and its choice (B12-2); then no text again. | |
| **Active day** | Faollik | A Tashkent day on which a user signed in or refreshed a session (`UserActiveDay`); active users are counted from these. | visit, login count |
| **Feature switch** | Funksiya kaliti | One of the six switches in Tizim sozlamalari (P1.4, B9): Stilist suhbati, Rang profili, Kiyim tahlilida AI, Obraz izohlarida AI, SMS orqali kirish, Emailni kod bilan tasdiqlash. The first four are on until turned off; SMS orqali kirish is off until turned on (every code is a paid SMS) and works only with an SMS provider on the server (`LOOKLY_SMS_PROVIDER`); Emailni kod bilan tasdiqlash is off until turned on (older apps send no code) and works only while the server can send mail. Off refuses new actions in the section (`FEATURE_DISABLED`) or stops only its AI (monitoring reason `admin_disabled`). Not the server's AI switches (`AI_*_ENABLED`, reason `feature_disabled`), which `docs/ai/rollout.md` also calls feature switches. | feature flag (that is a code toggle), kill switch |
| **Retention cohort** | Qaytib kelish | The accounts created in one week and the share of them active exactly 1, 7 and 30 days after their sign-up day (Analitika, P1.1). | churn table |
| **Client error report** | Xato hisoboti | One error the app or a web page sent to `POST /api/v1/client-errors`: scrubbed, logged, and stored without the stack for 90 days (`ClientError`); no user. | crash log, bug report |
| **AI content report** | Shikoyat | A user's report of AI-made content from inside the app (R4): a stylist answer, the stylist's outfit choice, a saved outfit with the stylist's explanation, or the colour profile result. Holds one of four reasons, an optional note and a copy of what was reported; open until an admin marks it reviewed ("Ko‘rib chiqildi"); deleted with the account, or a year after review. Code: `aireports`, `AiReport`. "Shikoyat yuborildi" is the mark the app shows afterwards. | complaint, flag, moderation, "report" alone (that is a client error report) |
| **Payments audience** | To‘lovlar kim uchun | Whom payments are on for, chosen on Obuna va to‘lovlar (ADR 0023): nobody (`off`, the default), the test accounts (`listed`) or everyone (`everyone`, never on staging). For an account payments are off for, nothing is sold or locked, and only a paid Premium or a running trial from before lasts to its end. Not turned on before both prices are saved. Not a feature switch. | payments switch, paywall flag |
| **Test account** | Sinov hisobi | One of up to 20 user accounts a Super Admin lists for payments: the stores' reviewers and the owner's own. Payments can be on for them alone, and only they may make a test purchase. | demo user, beta user |
| **Test purchase** | Sinov xaridi | A store purchase the store itself says cost nothing (Apple's Sandbox, a Google Play licence tester). It gives Premium only while its account is a test account, and never counts among the Premium users. | sandbox grant, fake purchase, trial |
| **System status** | Tizim holati | The panel's page of the database, worker, storage, AI and versions, each with its state. | health page (that is `/api/health`) |
| **Released version** | Joriy versiya | The app version (`x.y.z`) that is out in the stores, one for Android and iOS (P0); its build number (`latestBuild` in the API) is information only. The installed app's own version is its build metadata (`pubspec.yaml`). | current build, newest app |
| **Release status** | Holat | Where the released version is on one platform: Chiqarilmagan, Ko‘rib chiqilmoqda, Bosqichma-bosqich chiqarilmoqda, Chiqarilgan. Only "Chiqarilgan" offers the update and allows force update. | store status |
| **Minimum version** | Minimal versiya | A platform's oldest app version still served while force update is on; kept, and doing nothing, while it is off. | blocked version |
| **Force update** | Majburiy yangilash | A platform's switch: while on, apps older than its minimum version are answered `426` and shown the update screen. Off, nobody is refused. | hard update, kill switch |
| **Optional update** | Yangilash taklifi | The app's dismissable hint that a newer released version exists ("Keyinroq" hides it for 3 days); nobody is blocked. | soft update |
| **Maintenance mode** | Texnik tanaffus | While on (from its optional start to its optional end), the mobile app's requests are answered `503 MAINTENANCE`, except the version check, the support contacts, health, refresh, sign-out, error reports and signed images; the panel and the website keep working. Not the hourly cleanup (`internal/maintenance`). | downtime, cleanup |
| **Telegram bot** | Telegram bot | Lookly's own bot, one per server, connected in Tizim sozlamalari (`docs/plan/TG-telegram-bot.md`). Not the bot that carries the server's alerts (ADR 0021), and not the support's Telegram account (`support.telegram`). | alert bot, support bot |
| **Test chat** | Sinov chati | The one Telegram chat, the admin's own, that the panel's test message goes to. | admin chat |
