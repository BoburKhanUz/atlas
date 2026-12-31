# NL: The app's new look

Status: asked for by the owner on 2026-12-30. Variant E of the menu was chosen from the design
canvas and drawn on four screens ("Ha, E variantni to‘rtala ekranga chizib ko‘rsat"); the work
was started with "Ha, menyu va kod oynalaridan boshla", and the measure of done is the owner's
"canvas bilan 100% bir xil boʻlsin". Built on `claude/app-new-look` from `35f5b33c`; merged
to `main` as `fc9c1f12` (PR 26) and deployed on 2026-12-31. The drawings: `apps/mobile/design/nl-screens.png` (nine screens) and
`nl-code-windows.png` (the windows where a code is typed). They replace the `m5-*` mockups for
these screens.

## Problem

Five tabs left no room for adding clothes, the most frequent action; headers, cards and pictures
differed from screen to screen; the 3D drawings competed with the user's own clothes; and the
Telegram code window told what to do in three places.

## Solution

1. **The menu.** Four tabs (Asosiy, Garderob, Obrazlar, Stilist) in one white block; beside it
   the violet "+" that adds clothes, on every tab. The profile is a round button at the top right
   of the four screens and opens a full page over the tabs.
2. **One header** on the four tabs: the title, a grey note under it, round white buttons at its
   end.
3. **The clothes are the picture.** An outfit is one composition of its garments on one backdrop,
   instead of a row of tiles; no 3D drawings beside it.
4. **One code window** for SMS, e-mail and Telegram: what to do in one line, six boxes, "Kodni
   qo‘yish", one row that says how long the code lasts or why it was refused.

## Rules

**Adding clothes.** The "+" opens the same add page as before; Wardrobe has no button of its own
any more.

**The code window.** The sixth digit sends the code. "Kodni qo‘yish" takes the first six digits
that stand together in what was copied, whatever is around them, and sends them; when there are
none it says so. A code that was refused is not sent again by itself.

**Telegram.** Opening Telegram belongs to the page the user is on. When the app takes the page
away while the linking is still being asked for, the linking is discarded and Telegram does not
open.

**Home.** Today's outfit, "Bugun kiydim", "Ko‘rish", the week and the way to the Stylist. Today's
outfit is one for an ordinary day (`casual`), as is the first choice on Obrazlar. "Ko‘rish" stores
the outfit without putting it among the saved ones; "Bugun kiydim" saves it first, because the
calendar holds saved outfits only. What happens to the outfit on its page (saved, taken out,
deleted) shows on Home. A day of the week opens the calendar on that day. Home never shows the
stylist's own words: they are on the outfit's page, where they can be reported.

**An outfit around one garment** ("Shu kiyim bilan obraz tuzish" on the garment's page).
`POST /outfits/generate` takes an optional `itemId`. Every outfit of the answer has that garment,
whatever the weather and the occasion say about it; the rest is chosen by the usual rules. An id
that is not in the user's wardrobe gives no outfits and the usual message, the same answer for a
garment that does not exist and for another user's. It counts as the user's own request.
Shorts or sandals asked for in the cold are worn without an outer layer. When nothing can be made
the page says so of the garment ("Bu kiyim bilan obraz chiqmadi"). It replaces a request still
running.
**The server goes out before the app**: an older server ignores the field. The app shows only
the outfits that have the garment, so with such a server it often finds none.

**The search of the wardrobe** runs on the phone. It finds the garments whose name, category or
season holds every word typed, whatever the case and the apostrophe, and reads the remaining
pages of the list to do so. A page that cannot be read shows the usual "Qayta urinish"; it is
never told as "nothing found".

**The last day worn** on the garment's page is read from the outfit calendar of the past 60 days
(today in Tashkent). When the calendar cannot be read the line is simply absent.

**The Stylist** opens on the latest conversation. The shown one stays until the user picks another
or starts a new one, whatever happens to the list; another user's is never shown.

## Where the app differs from the drawing, and why

| Drawing | App | Why |
|---|---|---|
| Three garments drawn from shapes on the sign-in | the owner's picture of a clothes rack, the language screen's | Owner, 2026-12-31: use the finished picture, not a drawn one |
| A plain icon on a circle on a step without code boxes ("Bu kod endi yaroqsiz") | the owner's 3D pictures: the bubble, the envelope, or the icon on their circle with sparkles | The same words of the owner; so do "Saqlangan" and "So‘nggi" while they are empty |
| The yearly plan's price per month | "har yil" | The store gives the price as ready text only |
| "Kundalik, yengil" as an outfit's title | "Kundalik, 1-variant" | The server gives an outfit no such name |
| A share action on the garment's page | not there | No such function; an outfit can be shared |
| "Eslab qoladi" and the weather note: not drawn | In an empty conversation, where every conversation starts | The user should know before the first message |
| No occasion pills in the chat | none | The user says it in words |
| No "any occasion" pill on Obrazlar | none | An ordinary day is chosen from the start; any occasion remains for the outfits of one garment |
| No refresh button and no message times in the chat | none | Opening the conversation again reads it from the server; a lost answer still offers "Yangilash" |
| No score, like or save on the outfit's card | on the outfit's page (the score is gone) | The card has two actions only |
| Reporting the stylist's choice | in "…" on the outfit's page | Neither card shows the stylist's words |
| "Ko‘rish" under the stylist's answer | saves the outfit, then opens it | An answer's outfit has no page before that |
| The number under the name in Profil | the e-mail address only when there is no number | One line is drawn |
| The liked styles and colours in Profil | behind "Uslub savollari" | Not drawn |
| — | "Email bilan kirish" and "Rang profili", each while it is switched on | They exist and stay |
| — | Deleting the account, signing out, help, notices, the weather permission | They exist and stay, in the new style |

## Out of scope

The website and the admin panel; the look of the store pictures; new functions other than those
named above.

## Tests

- Go: `internal/engine/include_test.go`, `TestTheItemOfAGenerationIsAnID`,
  `TestOutfitsAreMadeAroundAnItemOfTheUsersOwn` (another user's garment included).
- App: the layout tests of every changed screen at 390×844 and 320×568 with large text, the
  golden pictures in both looks, `wardrobe_search_test.dart`, `last_worn_test.dart`,
  `stylist_chat_choice_test.dart`, `cutout_stage_test.dart`, the code windows
  (`contact_views_test.dart`, `telegram_sign_in_test.dart`, `telegram_test.dart`), and the five
  device journeys.
