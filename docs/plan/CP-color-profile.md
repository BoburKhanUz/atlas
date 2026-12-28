# CP: the colour profile, made on the phone

Owner request and decisions of 2026-12-28. Today a selfie goes to the server, is analysed
in memory and dropped, and the result (season, undertone, contrast, hair and eye colour)
is stored and used, also in the AI requests. The new profile holds only what clothing
colours need, is made on the phone, and never reaches an AI provider.

## Decisions (owner, 2026-12-28)

1. iOS finds the face with Apple Vision.
2. Android finds it with ML Kit, only once its local processing and its telemetry have
   passed a legal check.
3. The selfie is taken only with Lookly's own camera screen; no gallery.
4. The colour-profile instructions leave the AI prompts (both `v2` → `v3`).
5. The old colour profiles and every copy of them are deleted.
6. The stylist's old answers stay visible to the user and are not sent in new AI requests.

Also required: the AI request does not depend on whether a profile exists; ranking by
colour happens only inside the backend; the final colour explanations do not go to the AI
either; the feature needs a server flag, the admin's switch and the user's separate
consent together; old backups and the restore process are checked; skin tone and
undertone accuracy is tested on real devices in different light.

No merge, deployment or production switch-on without the owner's go-ahead. Technical
measures are not a claim of legal compliance.

## Stages, one pull request each

| Stage | What | Status |
|---|---|---|
| A | The feature off behind a server flag; the AI requests independent of it; no old profile read | This pull request, from 42bb056 |
| B | Server: the new small profile (`light`/`medium`/`deep`, `warm`/`cool`/`neutral`, confidence), JSON only, no picture endpoint; the separate consent; deletion of the old profiles and copies; backups without the profile and a check of old backups and restores. After the consents work | Not started |
| C | App: camera, face region on the phone (Vision, ML Kit), Lab analysis, light checks, confirmation, deletion of the temporary picture | Not started |
| D | Documents (ADR, privacy, store forms), accuracy on real devices | Not started |

## Stage A: behaviour

- `LOOKLY_COLOR_PROFILE_ENABLED` (default 0) allows the feature; a `production` or
  `staging` server does not start with 1, because the third condition (the user's own
  consent) does not exist before stage B.
- The admin's switch counts only when stored as on; unknown is off, and so is a policy
  that cannot be read (an earlier good read does not keep it on). Where the flag is 0 it
  is stored and shown as off, whatever is sent, and the panel says why. A stored "on" from
  before stage A stays in the database until the switches are next saved, so it would count
  again if the flag were set first; stage B deletes it before any deployed server can set
  the flag.
- Off means: the analysis and the read answer `FEATURE_DISABLED` before the body is read;
  the profile's colour fields read as null and cannot be set; outfits, the buying advisor
  and new reports do not use a saved profile. Deleting always works.
- The stylist's and the outfit choice's requests are byte for byte the same with and
  without a saved profile, in either position of the switch. Answers of earlier prompts,
  with their questions, are left out of the history sent; a choice still waiting from an
  earlier version is ended without a call and its unit given back.
- App: off until the server says on. The section shows "Bu bo‘lim vaqtincha
  ishlamayapti." and the trash that deletes an earlier profile; nothing else of it is
  read. A selfie that Android kept after the app was killed is deleted unread, at the
  app's next start or before the next photo.
- The website and the store texts no longer promise the feature.

### Out of scope for stage A

The deletion of stored profiles and their copies, the backups, the new endpoints, the
consent, the camera and the analysis on the phone.

### What stage A does not solve

- Old profiles are still in the database, in reports made earlier and in backups until
  stage B. Meanwhile their content is read only by deletion, account deletion and the
  admin's view of an existing report; the admin's user card still says whether one exists.
- An outfit saved earlier keeps the explanation it was saved with, and that may say that
  it suits the colour profile. Stage B deletes these copies too.
- What a user liked or saved while a profile ordered their outfits stays in their
  feedback, which the engine uses; the AI requests are the same for the same feedback.
- An app version from before this change shows an error with a retry on the colour
  profile page instead of the notice, and no delete button; deleting the account works
  there. The app is not in a store yet; only test phones have such a version.
- A selfie lost by such an older version has no mark, so it cannot be told from a garment
  photo.
- The legal texts in force on the server still describe the selfie analysis and a
  colour-profile summary sent to OpenAI. They are changed with the lawyer's text.
- A user can type about their own skin or hair in the chat; that text goes to the AI
  unchanged (`docs/ai/privacy.md`).
- The legal class of a skin tone derived from a face picture is open, and so is ML Kit's
  telemetry.

## Tests

Go: `TestTheColourProfileStaysOffWithoutTheServersFlag`,
`TestTheModelIsAskedTheSameWithAndWithoutAColourProfile`,
`TestAChoiceAskedByAnEarlierVersionIsNeverSent`,
`TestTheEarlierPromptsAnswersStayWithTheUserAndAreNotSent`. App:
`color_profile_switch_test.dart`, `photo_picker_test.dart`, goldens
`profile_color_off`, `color_profile_off`. Web: `api-e2e/color-profile.spec.ts`,
`e2e/admin-features.spec.ts`, `e2e/landing.spec.ts`.
