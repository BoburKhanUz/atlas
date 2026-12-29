# 0015. The cut-out's studio look is composed in Dart and baked into the photo

- Status: accepted
- Date: 2026-12-10
- Decided by: the engineer (within the owner-approved G4 plan, `docs/plan/G4.md`)

## Context

G4 adds background removal on iPhone (Apple Vision, iOS 17+) next to Android's ML Kit,
and a studio look for cut-out clothes: the garment on the light cut-out colour with a
soft shadow that follows its outline.

Before G4 the Android code did everything natively: recognise the garment, crop it,
put it on the cut-out colour and encode a JPEG. Doing the same in Swift would give two
copies of the crop, coverage and colour rules, one of them never run in this
repository's Linux tests. The upload is one opaque JPEG; the server stores no flag
saying a photo is a cut-out, and the app's tiles cannot draw a shadow that follows a
garment's outline on an opaque photo.

## Decision

- **The phone only recognises.** Both native sides answer one method,
  `foreground` on `uz.lookly.app/subject_cutout`: the garment on a transparent
  background as a PNG, at most 2048 px, or null. Android keeps ML Kit subject
  segmentation; iOS uses `VNGenerateForegroundInstanceMaskRequest` (iOS 17+, nil
  below).
- **Dart composes.** `StudioCutout` finds the garment's bounds, refuses too little of
  one, crops with a margin, puts it on `AtlasColors.cutout`, draws the shadow (the
  garment's own outline in a light ink shade, blurred, a little below it) and hands a
  PNG to the image preparer, which makes the JPEG upload as for any photo. One rule
  set, one colour constant, tested on any computer.
- **The shadow is part of the stored photo.** Every screen that shows the item, and
  the admin panel, shows the same picture; the tiles keep the cut-out colour around
  it. No contract or server change.
- **A macOS CI job** builds the iPhone app for the simulator and runs its XCTest, so
  the Swift code is compiled and tested on every pull request that changes the app; the repository is public, so the
  runners are free. Vision's recognition itself is checked on a real iPhone through
  TestFlight.

## Consequences

- The canvas reaches past the photo's own edges, so a garment cut off by the
  frame shows its straight cut edge with backdrop and shadow around it, instead of
  ending flush with the picture as before.
- Cut-outs made before G4 have no shadow and cannot be redone (their originals are
  not kept).
- A cut-out's look can only change for new photos; changing the shadow later means
  old and new cut-outs differ.
- The PNG through the channel is larger than the old JPEG (a few MB for 2048 px); it
  stays on the phone.
- The AI garment analysis sees the shadow; it is light and neutral, below the
  garment, and does not change the garment's colours.

## Alternatives considered

- **The same composition in Kotlin and Swift:** two copies of every rule, the Swift
  one tested only on a Mac.
- **A transparent upload and a shadow drawn by each screen:** PNG uploads, a server
  pipeline that keeps alpha in every variant, and every screen that shows an item
  changed; much larger for the same look.
- **A "cut-out" flag on the item and a studio drawn by the grid:** a contract change
  and a migration, and an opaque photo still cannot get a shadow that follows the
  garment.
