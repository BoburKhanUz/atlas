# Google Play content rating (IARC) and target audience: draft answers

> Draft by Claude for the owner; not legal advice; the owner submits.
> Written 2026-12-22 from the repository. The questionnaire's exact wording and order
> could not be checked from this session (Google's pages were unreachable): the
> questions below are paraphrased from memory. Answer the real form by its meaning;
> where the form asks something not listed here, **egasi tekshirsin**.

The age rule the answers must agree with (owner decision 2026-12-28,
`docs/plan/A1-adults-and-consents.md`): **18 and older**; younger refused by the required birth
date of the step every new account passes before it can use the app (there is no separate
registration page, `docs/plan/AU-one-sign-in.md`). The terms and the privacy policy
(`apps/api/internal/legal/documents.json`) still say 13 with a guardian's consent: the
lawyer's approved text replaces them before anything is submitted.

## Facts the answers rest on

| Fact | Source |
|---|---|
| The stylist chat is between the user and an AI; there is no user-to-user chat, profile, feed, comments or follow | `lib/features/stylist/`, `docs/ai/privacy.md` |
| Users upload photos of their own clothes; no other user ever sees them (signed links, owner only) | privacy policy "Xavfsizlik", `docs/architecture/media.md` |
| Sharing an outfit makes a picture on the phone and hands it to the OS share sheet; the app has no audience of its own | R2, `lib/features/outfits/data/outfit_share_card.dart` |
| No ads, no ad SDK | `pubspec.yaml`, policy |
| No purchases at launch (subscriptions come in a later update, B11) | `docs/release/mobile-release-readiness.md` |
| Location: approximate, for the weather only, never shown to anyone | `AndroidManifest.xml`, `docs/ai/privacy.md` |
| No web browser in the app; legal texts come from the server; support links open outside the app | `lib/features/legal/`, `lib/core/support/` |
| The AI's answers are styling advice; the stylist prompt keeps it to clothes (prompt `v2`) | `apps/api/internal/stylist` |

## Questionnaire

| Section / question (paraphrased) | Answer | Why |
|---|---|---|
| E-mail address for IARC | The owner's contact (`support@lookly.uz` once it exists) | |
| App category | **"All other app types"** (utility/productivity/other; not a game, not social, not entertainment) | Lookly is a lifestyle tool. **egasi tekshirsin** the exact label in the form |
| Violence (realistic, fantasy, blood) | No | No such content |
| Fear / horror | No | |
| Sexuality, nudity | No | Clothing photos only; the terms forbid other uploads. Note: users can photograph anything, but nobody else sees it |
| Language (profanity, crude humour) | No | The AI is instructed to answer as a stylist; users' own words are visible only to themselves |
| Controlled substances (drugs, alcohol, tobacco) | No | |
| Gambling, simulated gambling | No | |
| Discriminatory content | No | |
| Does the app let users interact or exchange content with **other users** (chat, voice, images)? | **No** | The only chat is with the AI. The share sheet hands a picture to other apps chosen by the user; the app itself has no user-to-user exchange. **egasi tekshirsin**: if the form counts OS-share as "sharing user content", answer Yes and describe it — the rating may then show "Users interact" |
| Does the app share the user's current location with other users? | No | Location goes only to our weather lookup, rounded |
| Can users buy digital goods? | No (at launch) | Change this answer when subscriptions ship |
| Unrestricted internet / web browser or search engine? | No | |
| Generative AI content (if the form asks) | Yes: the stylist's answers and outfit explanations are AI-written text; no AI images | **egasi tekshirsin** what the current form asks |

Expected outcome: the lowest or a low rating in each region (e.g. PEGI 3 / Everyone),
because the content has nothing age-restricted. That is normal and does **not** conflict
with the 18+ rule: the rating describes content; who may use the app is set in "Target
audience" below and in the terms.

## Target audience and content (separate Play section)

| Question | Answer | Why |
|---|---|---|
| Target age groups | **18 and over** only | The age rule. Do **not** tick any younger group: under 13 also brings the Families policy, which the app is not built for |
| Could the app unintentionally appeal to children? | No | Clothing and style for adults; plain design, no cartoons aimed at children, no games. **egasi tekshirsin** the intro illustrations are not read as child-directed |
| Ads | The app contains no ads | |
| Store presence for minors | None: the listing says "18 yoshga to‘lgan foydalanuvchilar uchun" (`play-store-listing-uz.md`). If the form offers to restrict minors' access, choose it (**egasi tekshirsin**) | The age rule |

## Points for the owner

- **AI content reporting — built in R4 (`docs/plan/R4.md`).** Google Play's policy on
  AI-generated content asks apps that generate content with AI to let users report or flag
  offensive AI output **inside the app**. Every AI text the app shows has a "Shikoyat
  qilish" action: stylist answers, the stylist's outfit choice, a saved outfit with the
  stylist's explanation, and also the colour profile result (an automatic analysis, not
  AI, reportable by owner decision). The user picks one of four reasons and may add a
  note; the admin panel's "Shikoyatlar" page shows the reports. **egasi tekshirsin** the
  current wording of the policy before submission (this note was written from memory).
- **Change the answers when:** subscriptions ship (digital purchases: Yes); any feature
  lets users see each other's content; ads are ever added.
- The demo account for reviewers (`lookly demo-seed`) should show ordinary clothing
  only, so reviewers see what the rating describes. They cannot sign in to it yet: an open
  release blocker (`mobile-release-readiness.md`).
