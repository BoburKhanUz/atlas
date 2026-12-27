# 0019. The app buys Premium through the official `in_app_purchase` plugin

- Status: accepted; amended by 0023 (test purchases are taken from test accounts, on production too)
- Date: 2026-12-24
- Decided by: the engineer (within the owner-approved B11 plan)

## Context

B11 (docs/plan/B11.md) sells Premium in the app through Google Play Billing and Apple's
in-app purchase; store rules allow no other way to pay for a digital feature inside the
app (ADR 0018). The server verifies every purchase with the store and keeps the one
subscription state: the app opens the store's sheet, sends what the store returns, and
shows the entitlement the server answers. Three things the server relies on must hold:

- the purchase carries the user's `storeAccountToken` (Play's `obfuscatedAccountId`,
  StoreKit 2's `appAccountToken`), so a purchase cannot be moved to another account;
- on Android the app never acknowledges a purchase: the server acknowledges after it
  verified it (an unacknowledged purchase is refunded by Play after three days, which is
  the safe failure);
- on the iPhone a transaction is finished only after the server recorded it, so StoreKit
  sends it again at the next start when the server did not get it.

The app is Flutter (Riverpod, go_router; `docs/architecture/mobile-app.md`); no billing
code existed in it.

## Decision

- Use the Flutter team's `in_app_purchase` plugin (3.3, pub.dev publisher flutter.dev) and
  its `in_app_purchase_android` part (0.5, Play Billing Library 9) for the platform
  addition that lists past purchases. On the iPhone it uses StoreKit 2 (its default),
  which needs iOS 15, the app's minimum already.
- The plugin is reached only through `StoreBilling` (`lib/features/premium/data/
  store_billing.dart`), implemented by `PluginStoreBilling`: the purchase flow and every
  screen test use a fake (`test/support/premium_fixtures.dart`), and no platform channel
  runs in tests. The adapter's own tests fake the plugin's platform interface.
- `PluginStoreBilling.finish` does nothing on Android (the plugin's `completePurchase`
  would acknowledge); on the iPhone it finishes a transaction the store still waits for.
  The purchase flow calls it only after the server recorded the purchase or refused it
  for good (`purchaseRefusalIsFinal`).
- The store is not created, asked or listened to while the owner's payments switch is
  off: `PremiumPurchaseController` subscribes to the store's updates only while payments
  are on, and the paywall asks for prices only then.

## Consequences

- One Dart API for both stores; the Android base plans (`monthly`, `yearly` of the
  subscription `premium`) and the two App Store products come from the server's answer,
  so renaming a product needs no app release.
- The plugin decides how Play's offers are listed (one entry per offer): the adapter
  picks each plan's base-plan offer (no offer id) and never a promotion; a test holds it.
- The plugin and Play Billing Library versions must be kept current (Play requires a
  recent Billing Library each year); the Android `BILLING` permission comes from the
  library's manifest.
- The iPhone target needs the In-App Purchase capability in Xcode and the products in App
  Store Connect, and Play needs the subscription in Play Console, before a real purchase
  can be tried (release checklist; not possible in this work).
- Two dev dependencies (`in_app_purchase_platform_interface`, `plugin_platform_interface`)
  exist only for the adapter's tests.

## Alternatives considered

- **RevenueCat (`purchases_flutter`)**: a paid service that keeps its own receipt state
  and would sit between the stores and our server; the server already verifies with the
  stores (B11), and user purchase data would go to one more processor.
- **`flutter_inapp_purchase` (community)**: maintained by one group outside the Flutter
  team, with a different API per release; no gain over the official plugin.
- **Own platform channels (Kotlin and Swift)**: full control, but two native billing
  integrations to write and keep current, with no iOS build or device here to check them.
