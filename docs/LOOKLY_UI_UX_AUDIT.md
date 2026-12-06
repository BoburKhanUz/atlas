# Lookly mobile app — visual UI/UX audit

Date: 2026-12-06. Scope: every screen and main state of `apps/mobile` as it stands
on commit `996290f`. Report only: no application code, screen, dependency or test in
the repository was changed for this audit.

Legend for every finding:

- **V** — verified: seen in a screenshot from this audit, or read in the code.
- **A** — assumption: likely, but not proven by this audit.
- Priority: **Critical** (blocks use or release), **High** (a main action or text is
  hidden or broken for some users), **Medium** (visible inconsistency or friction),
  **Low** (polish).

## 1. Install status

- The Mobile App Studio skill is installed for this session (local, not committed).
- Flutter at `/opt/flutter/bin`, the project's own packages (`.dart_tool`); nothing was
  installed or updated.
- The screenshots were taken from a **scratch copy** of `apps/mobile` outside the
  repository. Only the copy's test folder received the audit harness (fake backend
  data, phone sizes, a screenshot helper). The project itself is untouched
  (`git status` clean apart from this report).

## 2. Compatibility and capabilities

| What | Status |
|---|---|
| Real Android phone | **Not available** in this cloud session |
| Real iPhone / iOS simulator | **Not available** (Linux; iOS needs macOS) |
| Android emulator | **Not available** (no KVM / no Android SDK system image) |
| Method used | The real Flutter app (`AtlasApp`, real router, real screens, real theme, Manrope font, Lucide icons) rendered by Flutter's test renderer at phone sizes, with a fake backend serving realistic data |
| Phones simulated | **A:** iPhone-class 390×844, safe areas 47/34, text scale 1.0. **B:** small Android 360×740, safe areas 24/16, text scale **1.6** (the app's current maximum) |
| Live AI, real server, production | Not used. No paid call was made |
| Test account | **Not needed**: the fake backend signs in a test user ("Aziza Karimova") and serves a wardrobe of 6 items, 2 saved outfits, 2 conversations and a colour profile |

What this method cannot show: native status bar and keyboard, real camera and gallery
pickers, haptics, animation smoothness, real network timing, screen readers
(TalkBack/VoiceOver), platform font rendering differences. The garment photos are
crops of the approved mockup `design/m5-wardrobe.png`, not real cut-outs.

## 3. Screens discovered and inspected

31 screen groups, 52 states, 104 screenshots (each state on both phones). Source:
`lib/app/router.dart`.

| # | Screen / state | Route |
|---|---|---|
| 01 | Intro slides 1–3 | first launch |
| 02 | Sign in | `/login` |
| 03 | Register (top, bottom with password rules) | `/register` |
| 04 | Forgot password (form, sent) | `/forgot-password` |
| 05 | Legal document | `/privacy` |
| 06 | Update required | version gate |
| 07 | Page not found | any unknown path |
| 08 | Consent | consent gate |
| 09 | Onboarding steps 1–5 | onboarding gate |
| 10 | Home (top, end), home without a city | `/` |
| 11 | Home, empty wardrobe | `/` |
| 12 | Home, offline | `/` |
| 13–15 | Wardrobe (list, empty, error) | `/wardrobe` |
| 16 | Add item (source, preview, result) | `/wardrobe/add` |
| 17 | Item detail (top, end, delete dialog) | `/wardrobe/:id` |
| 18 | Edit item (top, scrolled) | `/wardrobe/:id/edit` |
| 19–20 | Outfits (candidates, saved, saved empty) | `/outfits` |
| 21 | Outfit detail (top, end) | `/outfits/:id` |
| 22–23 | Stylist (list, empty) | `/stylist` |
| 24 | Chat (new, a conversation) | `/stylist/new`, `/stylist/:id` |
| 25 | Profile (top, end) | `/profile` |
| 26 | Profile edit (top, scrolled) | `/profile/edit` |
| 27–28 | Colour profile (analysed, empty) | `/profile/color` |
| 29 | Selfie consent | `/profile/color/analyze` |
| 30 | Delete account | `/profile/delete` |
| 31 | About | `/profile/about` |

Not captured: the camera and gallery system pickers (native), the selfie camera
itself, the logout confirmation, the outfit rename sheet, the city picker sheet and
loading skeletons mid-animation.

## 4. Overall assessment

**Rating: 7.5 / 10 at normal text size; 6 / 10 on a small phone with large text.**

The app is visually coherent and recognisably premium: one lavender-to-violet
palette, one font, rounded white cards on a soft gradient, gradient pill buttons and
3D illustrations, applied consistently across about 30 screens. Most screens match
their approved mockups closely. The weak area is **large text on small phones**:
several screens were designed for one line and break, overlap the floating tab bar
or push the main action out of view. There is **no Critical** defect.

| Area | Score | Comment |
|---|---|---|
| Brand identity (lavender/violet) | 9 | Consistent everywhere |
| Visual consistency | 7.5 | A few off-system buttons and headers |
| Typography | 7.5 | Good scale; mid-word breaks and the "AI" glyph |
| Spacing and alignment | 8 | Even; large text squeezes headers |
| Responsive (360 / 1.6) | 5.5 | The main gap |
| Accessibility (visual) | 6.5 | Targets fine; overlap and hidden actions at large text |
| Clarity of copy and terms | 7 | One term has three names |

## 5. Screen-by-screen findings

Screenshot pairs: left = phone A (390, text 1.0), right = phone B (360, text 1.6).

### 01 Intro slides
- **High (V)** — at 1.6 the title breaks inside a word: "Kiyimlaringiz / ni suratga
  oling" (slide 1). Shot `01_intro_1`.
- **Medium (V)** — at 1.6 the body text runs under the dots and is cut mid-line
  ("va garderobingizga" on slide 1, "javob beradi." on slide 3). The area scrolls
  (`intro_screen.dart`, `SingleChildScrollView`), but nothing tells the user that it
  does. Shots `01_intro_1`, `01_intro_3`.
- **Medium (V)** — "Keyingisi" / "Boshlash" is a flat rectangular button (radius
  ~16, no gradient), while the rest of the app uses the gradient pill. Same on the
  Update screen.

### 02–04 Sign in, Register, Forgot password
- Clean, consistent and matching the mockups at both sizes. No defect.

### 05 Legal document
- **Low (V)** — at 1.6 the title moves to the left and nearly touches the back
  button. The same pattern appears on Profile edit, Add item and Delete account.

### 06 Update required
- **Medium (V)** — the same flat rectangular "Yangilash" button as the intro slides.
- **Low (V)** — at 1.6 "Versiya 0.1.0" is cut at the bottom (the page scrolls).

### 07 Page not found, 08 Consent
- Consistent with the system. No defect.

### 09 Onboarding
- **Medium (V, code)** — step 1 shows the outfit illustration with an **empty
  weather pill**: the picture is drawn for a "+18°" label on top, which the intro
  slide adds (`IllustrationLabel('+18°', …)`), but onboarding shows the same asset
  without the label (`onboarding_screen.dart`, `Illustration(asset: …)`).
  Shot `09_onboarding_1_welcome`.
- **Low (V)** — at 1.6 "Qadam 1 / 5" and "O‘tkazib yuborish" each wrap to two
  lines, and the header gets crowded.
- **Low (V)** — at 1.6 on step 1 the last sentence ("Har bir qadamni o‘tkazib
  yuborish mumkin.") is out of view.
- **Low (V)** — step 4 at 1.6: the description ends with an orphan "ta)." line.
- **Low (V)** — step 5 still shows "O‘tkazib yuborish" greyed out, although there
  is nothing left to skip.
- Note: two skip actions ("O‘tkazib yuborish" for everything, "Bu qadamni
  o‘tkazish" for one step) are in the approved mockup; keep them, but see §9.

### 10–12 Home
- **Medium (V)** — the floating tab bar is translucent: card text shows through it
  while scrolling, and at the top of Home (phone A) the "Qayerga borasiz?" tiles sit
  half under it. At 1.6 the bar covers about 15% of the screen.
- **Medium (V, frequency A)** — the "Bugungi obraz" stage is built for cut-out
  photos (`_Platform`, garments standing on a podium). With ordinary photos the
  garments appear as small boxed thumbnails in the lower half with an empty band
  above, far from the mockup's large garments. How often items lack a cut-out in
  real use was not measured.
- **Medium (V)** — offline: the offline banner sits on top of card content just
  above the tab bar. Shot `12_home_offline`.
- Home without a city (`10b_home_no_city`): the weather card with two actions is
  clear; at 1.6 it pushes the rest of Home far down (acceptable for a one-time state).
- Home empty (`11_home_empty`): clear and friendly.

### 13–15 Wardrobe
- **Medium (V)** — at 1.6 item names are cut ("To‘q ko‘k klassik s…") and card
  heights differ.
- **Medium (V)** — the "Qo‘shish" floating button covers item cards at 1.6, and
  in the empty state it duplicates the "Kiyim qo‘shish" button in the card (two
  identical actions on one screen).
- Error state: correct layout. (The "Xato" subtitle seen in the shot is the test
  fixture's text; the real server sends "Serverda xatolik yuz berdi. Keyinroq qayta
  urinib ko‘ring." — not a defect.)

### 16 Add item, 17 Item detail, 18 Edit item
- **Medium (V)** — the result and detail screens repeat a "To‘g‘ri | Tuzatish"
  pair for each of eight attributes. It reads as noise, and at 1.6 the pairs stack
  and the screen becomes very long.
- **Low–Medium (V)** — delete dialog: side by side the buttons read "Bekor qilish |
  O‘chirish"; when stacked at 1.6, "O‘chirish" is on top. The destructive action
  changes place between sizes.
- **Low (V)** — "Saqlash" has a check icon on Profile edit but none on Edit item.
- Edit item chips and fields are consistent and readable at both sizes.

### 19–21 Outfits, Outfit detail
- **Medium (V, code)** — one category has three names: "Ustki kiyim"
  (`wardrobe_labels.dart`), "Tashqi kiyim" (`outfit_labels.dart:26`), and the outfit
  role "Ustki qism" for tops. On Outfit detail "Palto — Tashqi kiyim" sits right above
  "Trikotaj — Ustki qism". Shot `21_outfit_detail_top`.
- **Low (V)** — the horizontal "Qayerga?" chip row is cut at the edge with no fade,
  so it is not obvious that it scrolls.
- Saved list, saved empty and outfit detail otherwise match the mockups.

### 22–24 Stylist, Chat
- **High (V)** — empty state at 1.6: "Suhbat boshlash" wraps, the "+" icon drops
  below the text, and the button sits **behind the tab bar** — the only action on
  the screen is half hidden. Shot `23_stylist_empty`.
- **Medium (V)** — chat at 1.6: the composer (example-question chips, input, 3-line
  disclaimer) takes about 40% of the screen, and the placeholder is cut.
- **Low (V)** — conversation list at 1.6: the intro card takes about two-thirds of
  the screen; the floating button overlaps list text.

### 25–26 Profile, Profile edit
- **Low (V)** — the email wraps after "gmail." on phone A.
- **Low (V)** — at 1.6 the profile card is very tall; rows remain readable.

### 27–29 Colour profile, Selfie consent
- Matches the mockup; the best-finished screens in the app.
- **Low (V)** — at 1.6 the empty-state button wraps to two lines.
- **Low (V)** — selfie consent at 1.6: both start buttons are far below the
  bullets (the page scrolls; nothing is lost).

### 30 Delete account
- **Medium (V)** — at 1.6 the pinned destructive button wraps to two lines and,
  with the list, pushes the "O‘CHIRISH" confirmation field out of view; the user sees
  a (disabled) delete button but not the field that enables it.
- **Low (V)** — title close to the back button at 1.6 (see Legal).

### 31 About
- **Medium (V)** — the header is a white capsule with a left-aligned title, unlike
  the approved mockup `design/m5-about.jpg` (plain header, centred title) and unlike
  every other pushed screen (round back button, centred title).
- **Low (V)** — at 1.6 "Shaxsiy AI stilist · Versiya 0.1.0" wraps with the "·" at
  the start of the second line.

## 6. Visual consistency

Consistent (keep): palette and gradient background, white rounded cards and their
shadow, gradient pill primary button, white pill secondary button, Lucide line icons,
3D illustrations, chips, list rows with tinted icon squares, amber notices.

Inconsistent:

| Item | Where it differs | Priority |
|---|---|---|
| Primary button shape | Intro, Update: flat rectangle; everywhere else: gradient pill | Medium |
| Pushed-screen header | About: capsule; others: round back button + centred title | Medium |
| Outerwear term | "Ustki kiyim" / "Tashqi kiyim" / role "Ustki qism" | Medium |
| "Saqlash" icon | Check icon on Profile edit, none on Edit item | Low |
| Destructive button position | Changes between side-by-side and stacked dialogs | Low |

Checked and **not** a defect: apostrophes. All Uzbek strings in `lib/` use one
character, U+2018 (239 occurrences, no straight `'`, `’` or `ʻ` in words). It looks
straighter in regular weight and more curved in bold — that is Manrope's drawing, not
mixed characters.

## 7. Design system problems

1. **The intro/update button is outside the system.** It should be the shared
   gradient pill (`LooklyPillButton`), not its own shape.
2. **Headers have two patterns for pushed screens.** The tab-root capsule header
   (Obrazlar, Stilist) leaked into About.
3. **Fixed one-line assumptions.** Header rows (back button + title + actions,
   onboarding progress + skip) have no rule for wrapping; at 1.6 they squeeze or move
   the title.
4. **The floating tab bar has no "content under bar" rule.** It is translucent with
   no blur or fade, and empty states don't reserve its height.
5. **"AI" in Manrope reads as "Al"** (capital I looks like lower-case l) in
   "Al xizmatiga", "Shaxsiy Al stilist" and the AI notices. A known sans-serif issue;
   needs a typographic rule, not a new font.
6. **Category names live in two tables** (wardrobe and outfits), which is how the outerwear
   term drifted.

## 8. Responsive and accessibility issues

At 360 wide with text 1.6 (verified):

- Words broken mid-word in large titles (Intro 1).
- Main action hidden behind the tab bar (Stylist empty).
- Header titles squeezed next to the back button (Legal, Profile edit, Add item,
  Delete account).
- Composer and intro cards take 40–65% of the screen (Chat, Stylist list).
- Floating buttons cover content (Wardrobe, Stylist).
- Cut text without a scroll hint (Intro body, Update version).

Not verified (needs a device or a screen reader): TalkBack/VoiceOver order and labels,
contrast of the disabled delete button (white on light pink; disabled controls are
exempt from WCAG contrast, but it may still read as "enabled"), touch-target sizes
under real fingers, keyboard covering inputs, the 2.0 text scale (the app caps at 1.6
until stage M4).

## 9. Improvements by priority

Each: screen/component — problem — why it matters — correction.

### Critical
None.

### High
1. **Intro slide 1** — title breaks mid-word at 1.6 — the first screen a new user
   sees looks broken — let titles shrink one step when a word does not fit
   (`FittedBox` scale-down or a smaller title style at large text), never break
   inside a word.
2. **Stylist empty state** — "Suhbat boshlash" wraps and sits behind the tab bar at
   1.6 — the only action is hidden — reserve the tab-bar height at the bottom of the
   empty state and keep the icon inline (icon + text in one `Row` that can shrink, or
   a shorter label at large text).

### Medium
3. **Intro, Update** — flat rectangular button; on Intro at 1.6 the body text is also
   cut mid-line with no sign that it scrolls — off-system, and text that looks lost —
   use the gradient pill; add a fade at the text's cut edge.
4. **Onboarding step 1** — empty weather pill — looks unfinished — pass the same
   "+18°" label the intro uses, or use an illustration without the pill.
5. **Tab bar (Home, Outfits, Stylist)** — text shows through and tiles hide under
   it — reduced legibility — add a blur or a solid fade behind the bar, and bottom
   padding equal to its height on every tab screen.
6. **Home offline** — banner covers card content — information hidden — place the
   banner in the layout flow (top of the page) or add matching bottom padding.
7. **Home "Bugungi obraz"** — with plain photos the stage shows small boxed
   thumbnails — the hero looks unlike the mockup — when a cut-out is missing, show
   the photo as a full-height rounded tile (no podium) instead of a small box at the
   bottom.
8. **Wardrobe** — FAB covers cards at 1.6; double "add" in empty state — clutter and
   hidden content — add bottom padding for the FAB; hide the FAB when the empty-state
   button is shown.
9. **Wardrobe** — names cut at 1.6 — users can't tell items apart — allow two lines
   for the name at large text.
10. **Add item result / Item detail** — eight "To‘g‘ri | Tuzatish" pairs — noise and
    length — show the pair only for low-confidence attributes (the rest as plain
    values with an "edit" row). A single "all correct" button would be a new feature
    and needs your decision.
11. **Outerwear term** — three names — confusing — pick one term with the owner
    (recommendation: "Ustki kiyim" for the category; the top role stays "Ustki qism")
    and use one name table.
12. **Chat composer at 1.6** — 40% of the screen — little room for the conversation —
    collapse the disclaimer to one line (full text on tap) and hide the example-question
    chips once the user types.
13. **Delete account at 1.6** — confirmation field out of view — the user doesn't
    see how to enable deletion — let the button scroll with the page at large text,
    or place the field above the list.
14. **About** — header differs from the mockup and other screens — inconsistency —
    use the standard pushed-screen header.

### Low
15. "AI" reads as "Al" — write it with a little letter-spacing or as "A.I." only if
    the owner agrees; the simplest fix is a font feature/kerning tweak on that word.
16. Header titles near the back button at 1.6 — keep the title centred with equal
    side space, or wrap it under the back button.
17. Delete dialog — keep "O‘chirish" in the same place (bottom when stacked, right when
    side by side).
18. "Saqlash" icon — same icon on both edit screens.
19. Profile email — break after "@", or shrink to fit.
20. Onboarding header at 1.6 — "1 / 5" alone, skip label shorter.
21. Onboarding step 5 — hide "O‘tkazib yuborish" on the last step.
22. Onboarding step 4 — avoid the orphan "ta)." (non-breaking space before "ta").
23. About subtitle — keep "·" with the preceding word (non-breaking space).
24. Outfits chip row — add a fade at the right edge.
25. Update screen — a fade at the cut edge of "Versiya 0.1.0" so scrolling is obvious.
26. Stylist list at 1.6 — smaller intro card when conversations exist.

## 10. Per-screen recommendations

| Screen | Recommendation |
|---|---|
| Intro | Pill button; title never breaks mid-word; fade at the text's cut edge |
| Sign in / Register / Forgot | Keep |
| Legal | Title spacing at 1.6 |
| Update | Pill button |
| Not found / Consent | Keep |
| Onboarding | "+18°" label; header wrap at 1.6; no skip on step 5 |
| Home | Tab-bar blur and padding; hero fallback for plain photos; offline banner in flow |
| Wardrobe | FAB padding; one add action in empty state; two-line names at 1.6 |
| Add item / Item detail | Confirm links only for uncertain attributes; stable delete button order |
| Edit item | Same "Saqlash" as Profile edit |
| Outfits / Outfit detail | One outerwear term; fade on the chip row |
| Stylist | Empty-state button clear of the tab bar; smaller intro card |
| Chat | Compact composer at large text |
| Profile / Profile edit | Email wrapping; title spacing |
| Colour profile / Selfie | Keep |
| Delete account | Confirmation field visible at 1.6 |
| About | Standard header; subtitle "·" binding |

## 11. Reusable components to improve

Changing these once fixes several screens:

1. **The pushed-screen header** (back button + title + actions): one widget with a
   rule for large text — fixes Legal, Profile edit, Add item, Delete account, About.
2. **The floating tab bar**: blur/fade background and a shared bottom inset that every
   tab screen and empty state uses — fixes Home, Outfits, Stylist, Wardrobe FAB.
3. **`LooklyPillButton`**: icon and label that shrink instead of wrapping apart; use
   it on Intro and Update — fixes 3 screens.
4. **`IllustrationBlock` / `Illustration`**: carry an illustration's labels with the
   asset, so no screen can show it without them — fixes Onboarding.
5. **Uzbek name tables**: one source for category names — fixes the outerwear term.
6. **Attribute row with confirm/correct**: a compact variant for confident values —
   fixes Add item result and Item detail.

## 12. Screens not to change

These match their mockups and work at both sizes; leave them as they are: Sign in,
Register, Forgot password (both states), Page not found, Consent, Colour profile
(analysed and empty), Selfie consent (layout), Saved outfits and its empty state,
Outfit detail (apart from the term), Edit item chips, Profile rows, the
Home weather + wardrobe tiles at 1.0.

## 13. Production readiness

- **Visual quality at normal text size: ready.** No Critical defect; the brand is
  consistent.
- **Large text on small phones: not yet.** The two High items (Intro title, Stylist
  empty button) should be fixed before the store release; the Medium items are
  advisable for the first release.
- **Still required before calling M5 done** (owner's standing decision): a visual
  check on a real Android phone and a real iPhone. This audit does not replace it.
- Not covered here: motion and animation smoothness, haptics, keyboard behaviour,
  screen readers, dark theme (the app is light-only until M4).

## 14. Implementation order

Each step is small and leaves the app working; every step needs the owner's
approval first (no change was made by this audit).

1. High: Stylist empty-state button clear of the tab bar (with the shared tab-bar
   inset, item 5) and the Intro title rule (item 1).
2. Shared components: pushed-screen header, tab-bar background, pill button with
   shrinking content, illustration labels (§11 items 1–4). This clears most Medium
   and several Low items at once.
3. Content fixes needing an owner decision: the outerwear term; the confirm-pair
   simplification on Add item / Item detail.
4. Remaining Medium: Home hero fallback, offline banner, wardrobe FAB and names,
   chat composer, delete-account field.
5. Low polish items 15–26.
6. Re-run this screenshot audit at both sizes, then the real-device check on Android
   and iPhone that M5 is waiting for.
