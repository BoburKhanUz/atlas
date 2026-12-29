# Google Play listing (Uzbek) and screenshot plan

> Draft by Claude for the owner; not legal advice; the owner submits.
> Written 2026-12-22 from the code and docs of this repository. Every point marked
> **egasi tekshirsin** could not be confirmed from the repository (or from Google's pages,
> which this session could not open) and must be checked by the owner before submitting.

Only features that exist in the app today are described. Not mentioned on purpose:
subscriptions (B11), the buying advisor, iOS, Russian and English (M3/B10). Signing in is by a
code sent to a phone number or an e-mail address, with no password and no registration page
(`docs/plan/AU-one-sign-in.md`): no text here may promise either.

## 1. Store texts

### App name (≤ 30 characters)

```
Lookly
```

Option, if the owner wants a keyword in the name:
`Lookly — AI stilist` (19 characters) — **egasi tekshirsin** (Play's metadata rules on keywords in the
title).

### Short description (≤ 80 characters; 71 used)

```
Kiyimlaringizni suratga oling — AI stilist har kuni obraz tanlab beradi
```

### Full description (≤ 4000 characters; about 2400 used)

```
Lookly — shaxsiy AI stilistingiz. U o‘z garderobingizdagi kiyimlardan ob-havo va tadbirga mos obrazlar tuzib beradi. Ilova o‘zbek tilida.

GARDEROBINGIZ BIR JOYDA
• Kiyimni kamerada suratga oling yoki galereyadan tanlang — bir yo‘la 10 tagacha rasm.
• Orqa fon telefonning o‘zida olib tashlanadi, kiyim toza fonda ko‘rinadi.
• AI kiyimning turi, rangi, mavsumi, materiali va uslubini aniqlaydi. Xato bo‘lsa, o‘zingiz tuzatasiz.

HAR KUNGA OBRAZ
• Bosh sahifada bugungi ob-havo va shunga mos obraz.
• Qayerga borasiz: ish, uchrashuv, to‘y, sayohat yoki kundalik — tanlang, garderobingizdan obraz variantlari tuziladi.
• Stilist variantlardan birini tanlab, nega mosligini tushuntiradi.
• Yoqqan obrazni saqlang va unga nom bering.

AI STILIST BILAN SUHBAT
• “Bugun ishga nima kiyay?” yoki “Qora shimga qaysi rang mos keladi?” deb so‘rang. Stilist javobni sizning kiyimlaringizga qarab beradi.
• Javobda tilga olingan kiyimlar rasmi bilan ko‘rinadi, obrazni bir bosishda saqlaysiz.
• Tezkor javoblar: “Boshqa variant”, “Rasmiyroq”, “Aksessuar qo‘sh”.

RANG PROFILI
• Selfi asosida faslingiz, toningiz, kontrastingiz va sizga mos ranglar palitrasi aniqlanadi.
• Selfi faqat tahlil uchun ishlatiladi va saqlanmaydi.

KALENDAR VA ERTALABKI ESLATMA
• Saqlangan obrazni kalendarda kerakli kunga qo‘ying va kiyganingizni “Kiydim” deb belgilang.
• Har kuni ertalab telefoningiz bugungi obraz haqida eslatadi. Vaqtini o‘zgartirish yoki eslatmani o‘chirish mumkin.

GARDEROB STATISTIKASI
• Kiyimlaringiz turi va rangi bo‘yicha hisob, garderob balansi bahosi (0–100) va uni yaxshilash uchun maslahatlar.

OBRAZNI ULASHING
• Obrazni bitta rasm qilib, telefoningizdagi istalgan ilova orqali yuboring.

MAXFIYLIK
• Ma’lumotlaringiz sotilmaydi va reklama uchun ishlatilmaydi. Ilovada reklama yo‘q.
• Kiyim rasmlaridan joylashuv (GPS) kabi metama’lumotlar olib tashlanadi.
• Ob-havo uchun faqat taxminiy joylashuv ishlatiladi yoki shaharni o‘zingiz tanlaysiz.
• Hisobingizni istalgan vaqtda ilovaning o‘zida o‘chirishingiz mumkin.

BILISH MUHIM
• Lookly bepul. AI funksiyalarida kunlik foydalanish limitlari bor.
• AI tavsiyalari maslahat xarakterida va xato bo‘lishi mumkin. Rang profili taxminiy styling tavsiyasi, tibbiy xulosa emas.
• Lookly 18 yoshga to‘lgan foydalanuvchilar uchun.

Savol va takliflar: support@lookly.uz
```

Facts behind the text (where each claim is checked):

| Claim | Source |
|---|---|
| Camera or gallery, up to 10 photos at once | R1 (`docs/plan/README.md`), `lib/features/wardrobe/presentation/batch_add_controller.dart` |
| Background removed on the phone | `docs/ai/privacy.md` (on-device background removal), ADR 0015 |
| AI attributes, user corrects them | `m5-edit-item.png` row in `apps/mobile/design/README.md`, `edit_item_screen.dart` |
| Home with weather and today's outfit | `m5-home.png` row, `lib/app/home/`, `lib/core/weather/` |
| Occasions (work, meeting, wedding, travel, everyday) | `apps/mobile/design/occasion/`, `outfits_screen.dart` |
| Stylist picks one variant and explains | B12 part 2, `outfits_screen.dart` ("Stilist …-variantni tanladi") |
| Stylist items as pictures, save as outfit, quick replies | G2 |
| Colour profile from a selfie, selfie not stored | `docs/ai/color-profile.md`, privacy policy |
| Calendar, "Kiydim", morning reminder (08:00 default, changeable or off) | G3, `lib/app/reminder/`, `calendar_view.dart` |
| Statistics, balance 0–100, tips | G1, `wardrobe_stats_screen.dart` |
| Share an outfit as one picture through the share sheet | R2 (real share sheet on a phone still to be checked: A55) |
| Not sold, no ads; EXIF/GPS removed; delete in the app | privacy policy (`apps/api/internal/legal/documents.json`), `docs/release/mobile-release-readiness.md` |
| Daily AI limits; advice may be wrong; colour profile not medical | terms ("AI cheklovlari") |
| 18 and older | owner decision 2026-12-28 (`docs/plan/A1-adults-and-consents.md`); the terms and the privacy policy follow with the lawyer's text |

Owner's choices in the text:

- **Sign-in.** The text does not say how to sign in. Phone sign-in shows only once the
  owner turns SMS on (R3). If it is on at launch, the line
  `• Email yoki telefon raqami bilan kirasiz.` can be added under "BILISH MUHIM".
- **Feature switches** (P1.4): a section the owner switches off in the admin panel
  disappears from the app. Keep the description in step with what is switched on at
  submission — **egasi tekshirsin**.

### Other listing fields

| Field | Draft | Note |
|---|---|---|
| Category | **Lifestyle** (Turmush tarzi) | Alternative: Beauty. Lifestyle fits "what to wear today" best — **egasi tekshirsin** in the console's list |
| Tags (chosen from Play's list in the console) | e.g. fashion/style, personal stylist, wardrobe/outfit planner, lifestyle | Play offers a fixed list; pick the closest ones — **egasi tekshirsin** |
| Contact e-mail | `support@lookly.uz` | Named in `apps/web/src/lib/contact.ts` and on the deletion page. **The mailbox does not exist yet**: the owner creates it before submission (`mobile-release-readiness.md`) |
| Website | `https://lookly.uz` | Served by `apps/web` (landing page) |
| Privacy policy URL | `https://lookly.uz/privacy` | `apps/web/src/app/(legal)/privacy/page.tsx`. Terms: `https://lookly.uz/terms` |
| Account deletion URL (Data safety, account deletion) | `https://lookly.uz/delete-account` | `apps/web/src/app/(legal)/delete-account/page.tsx` |
| Ads | No ads | No ad SDK in `pubspec.yaml`; policy: "reklama uchun ishlatmaymiz" |
| In-app purchases | None at launch | Subscriptions come in a later update (B11); the listing changes then |
| App access (for reviewers) | Sign-in required: give the demo account. **Open release blocker: reviewers cannot use it yet** | The app signs in only with a code sent to a phone or a mailbox, and the demo account has an e-mail and a password (`docs/plan/AU-one-sign-in.md`, "Open, before release"): how a reviewer gets in is the owner's decision, before the first submission. The account is made by `lookly demo-seed` (B7.8, `apps/api/README.md`); what signs in to it goes only into the console, never into the repository. A demo account made before A1 is seeded again with `--apply --reset`, or the reviewer meets the consent step (`deploy/demo/README.md`) |

Before submitting, **egasi tekshirsin**:

- `lookly.uz` runs **staging** today; production is not set up. The URLs above must serve
  the production website when the app is submitted.
- The privacy policy and terms are drafts (`2026-12-13.1-draft`) with placeholders
  (`[Kompaniya nomi]`, `[aloqa email manzili]`, `[hosting provayderi]`, backup and log
  retention). Google expects the policy to name the developer and a contact; they must
  be filled in (lawyer) before submission.
- The developer name in the console should match the company named in the policy
  (organisation account, owner decision 2026-12-19).

## 2. Screenshot plan (phone)

Format: **1080 × 1920** (9 : 16), PNG without transparency or JPEG. The phone's own
screenshot (often 1080 × 2400, taller than 2 : 1) is placed on a 1080 × 1920 canvas in
the brand lavender (`#F4EEFF`, `lilac` in `apps/mobile/lib/core/design/tokens.dart`) with
the caption above it in Manrope, ink colour `#1F1147`. Play's limits (2–8 screenshots,
320–3840 px per side, long side at most twice the short side, 1080 px or more to be shown
in larger formats) are from memory — **egasi tekshirsin** in the console.

Rules for the content:

- Real screenshots of the app (release build against staging or production), **not the
  mockups**: the mockups in `apps/mobile/design/` show which screen and state to capture,
  but a store screenshot must show the real app.
- Use the reviewers' demo account (`lookly demo-seed`) with photos of clothes the owner
  has the right to use, without visible brand logos.
- The colour-profile shot shows the result, not a person's selfie (or only someone who
  agreed in writing).
- Status bar clean (full battery, no notifications), large text off, portrait.

| # | Screen and state | Mockup | Caption (Uzbek) |
|---|---|---|---|
| 1 | Home: today's weather card and today's outfit, a sunny day | `m5-home.png` | Har kuni ob-havoga mos obraz |
| 2 | Wardrobe: a full grid of cut-out items on the studio backdrop | `m5-wardrobe.png` | Garderobingiz bir joyda, toza fonda |
| 3 | Item page: the photo and the attributes the AI found | `m5-item-detail.png` (adding: `m5-add-item.png`) | AI kiyim turi, rangi va mavsumini aniqlaydi |
| 4 | Outfits → Tavsiya: occasion "To‘y" chosen, the stylist's choice with "Nega mos?" | `m5-outfits.png`, `m5-outfit-detail.png` | Qayerga borasiz? Obrazni tanlab beramiz |
| 5 | Stylist: a conversation where the answer shows the named items as pictures and the quick replies | `m5-stylist.png` | AI stilistdan so‘rang |
| 6 | Colour profile: season, tone, contrast and the palettes | `m5-color-profile.png` | Selfi orqali sizga mos ranglar |
| 7 | Outfits → Kalendar: a month with planned days, one day marked "Kiydim" | none (G3 screens, approved 2026-12-10) | Obrazni oldindan rejalashtiring |
| 8 | Profile → Garderob statistikasi: the balance score and the tips | none (G1 screen, approved 2026-12-09) | Garderobingiz balansi va maslahatlar |

Spare, if one of the above is weak: the shared outfit picture (R2, picture approved
2026-12-20) with the caption "Obrazni do‘stlaringizga yuboring".

## 3. Feature graphic (1024 × 500)

- Background: the brand lavender (`#F4EEFF`) with a soft violet haze toward the right.
- Left: the Lookly mark (`apps/mobile/assets/brand/mark.png`) and the wordmark "Lookly",
  under it one line: **"Kiyimlaringizdan obraz — har kuni"**.
- Right: three or four cut-out garments forming one outfit on the studio backdrop (as in
  the shared outfit picture, R2) and the stylist's sparkle avatar
  (`apps/mobile/assets/brand/stylist_avatar.webp`).
- Keep the important part away from the edges (Play may crop or overlay a play button).
  No price, "free", "best" or ranking claims, no device frames with other brands —
  **egasi tekshirsin** against Play's graphic guidelines.
