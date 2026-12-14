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
