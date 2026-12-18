# Purchase review

GemTycoonMain.legacy.luau contains VIP_GAMEPASS_ID and VIP_GIFT_PRODUCT_ID separately from GAMEPASSES around line 613. The table contains Lucky, UltraLucky, MutationKing, DoubleCash, DoubleGems and ExtraBench. Pass IDs and gift developer product IDs have different purposes. Verify pricing and ownership against the experience before changing them.

Start at PASS_BY_KEY, GIFT_PRODUCTS and ownsPass for entitlements. Review MarketplaceService.ProcessReceipt around 9378 and ReplicatedStorage.RobuxStore for product delivery. The shared module is in ReplicatedStorage/RobuxStore.luau and is also read by GemIndexUI. AdminGiftMailbox handles targeted administrative gifts separately.

The local suite checks 14 distinct positive pass and gift IDs and one main receipt assignment. It cannot verify the catalog or delivery. In an isolated test environment, check canceled purchases, duplicate receipt retries, absent recipients and rejoin persistence. Confirm that retries cannot award an item twice and failed saves do not lose purchases.

## Starter Pack

The shop requests PromptStarter. A server-owned StarterPending flag prevents overlapping prompts. Only ProcessReceipt and the admin grant path call Social.GrantStarter. Both use StarterBought, including after prestige and admin resets. The receipt must save successfully before acknowledgement. The shop reflects ownership via StarterOwned. Owners retain their Fusion Coil on rejoin.

Use Gifts → Give Starter Pack or /starterpack for a one-time grant. An admin gift consumes the same entitlement as a purchase. The existing developer product can still be purchased outside this flow if other prompts are introduced. Do not expose a second purchase entry point.

Run tests/StarterPack.spec.luau as an Edit-mode chunk for isolated grant and receipt checks. In a separate test place verify prompt cancellation, gift while the shop is open, and rejoin after purchase. Avoid production purchases.

## Gem packs

The Gems tab follows Money. Store.Gems in ReplicatedStorage/RobuxStore defines the amounts and product mappings. ProductId 0 hides an unconfigured item. The price button uses the Roblox price and stays disabled when the product is off sale or unavailable.

| Pack | Gems | Base Robux |
| --- | ---: | ---: |
| Handful | 500 | 29 |
| Bag | 2,500 | 99 |
| Chest | 10,000 | 299 |
| Vault | 25,000 | 649 |
| Mountain | 50,000 | 1,199 |

Social.GemPackReceipt handles fixed payouts before the generic spend counter. Double Gems applies to gameplay only. GemPackReceipts records purchase IDs in the player profile and survives admin resets. Stale saves missing recorded IDs are rejected. Test with tests/GemPacks.spec.luau in Edit mode. The test mocks purchases and never accesses player data. Verify actual delivery, balance persistence and the icon thumbnails in a published test environment before promoting the packs.

All five products were enabled and checked against MarketplaceService on December 14, 2026. The catalog holds the real product IDs. IconId 0 uses a native crystal pile in the game. Custom product thumbnails are managed separately in Roblox.

## Spending counters and gifts

Store items, summons, Cash Shop crates, pass gifts, Instant Unbox, respins, the stash, Robux upgrades and Instant Steals use Profile.StoreReceipts. Social.RecordStorePurchase records the purchase ID and updates RobuxSpent and ProductRobux before saving. Gem packs, Mythic packs and donations retain their separate receipt maps.

The callback rejects missing IDs and simultaneous callbacks for the same ID in this server. A failed save leaves the purchase pending with its reward and totals in memory. A retry saves that state again. A new PurchaseId for the same product is a separate purchase. A saved receipt also prevents repeating the buyer reward after rejoining. This does not reconstruct historical receipt IDs or past totals.

Pass gifts save the recipient in GiftTargets before checkout. A canceled prompt clears that intent. GiftRevision prevents older snapshots from undoing the change. The receipt replaces the intent with the recipient's user ID in StoreReceipts. A numeric value pins the recipient for retries. Other products use true. After the buyer saves, the server writes the recipient's permanent GiftedPasses flag with UpdateAsync before acknowledging the receipt. This works even if the recipient leaves. A retry sets the same flag again. Admin removals use AdminPasses.

Only the buyer's profile is saved as a single transaction. Live server boosts and the other player's plot in an Instant Steal are separate effects. A lost server before the buyer save or overlapping servers with stale profiles can still require reconciliation. Test these cases in an isolated experience. Do not treat the admin purchase log as a delivery ledger.

Events cannot be bought. The SUMMONS table has no Blood Moon entry.

## Purchase diagnostics

In Player tools, select a player or search by username, then choose View purchases. Only the two server-allowlisted user IDs may read the history. Group membership grants no in-game admin rights.

GemPurchaseHistory_v1 uses u_<UserId> for up to 100 recent records per buyer. Studio uses GemPurchaseHistory_Test_v1. New developer receipts record PurchaseId, product, CurrencySpent when available, UTC processing time and the handler outcome. Granted means the callback returned PurchaseGranted. Verify saved inventory separately. Pending and Error can be retried under the same ID. Successful pass prompts use the pass ID without a price. Rewarded ads are excluded.

Writes are asynchronous and best effort. A missing row does not rule out payment. Use the Roblox sales export for actual sales and timestamps. No historical backfill. Test duplicate receipts, successful retry, DataStore failures and unauthorized reads in an isolated experience before release.

### Global purchases

Open Player tools > Global purchases without selecting a player. Reopen to refresh. This is a snapshot of the latest 100 logged records across servers by processing time. Names fall back to user IDs when unavailable. The same receipt updates its row, and separate buyers of the same pass remain distinct.

Within each history store, recent_0 through recent_3 partition activity by buyer ID modulo four. Each holds up to 100 records. Reads merge the four lists and fail if any read fails. Writes run independently of player history, so a failed write may leave the views out of sync. The global list starts with new activity after deployment.

## Store retry tests

Cash, potion and Starter Pack grants share Profile.StoreReceipts, persisted with the reward. A failed save keeps the receipt pending. Retries reuse the grant and spending totals. An older save missing a confirmed receipt is rejected. This applies to newly processed purchases. Existing gem and Mythic receipt keys stay separate.

Run tests/store-retry.luau, tests/product-retry.luau and tests/StarterPack.spec.luau individually in the Studio Edit command bar with Script Sync current. They extract the receipt functions and use isolated mocks. The product test uses the real save callback against a fake store and covers concurrent callbacks, stale snapshots, rejoining, canceled gifts, a crash before the first receipt save and offline recipients. These tests make no real purchases or DataStore calls.
