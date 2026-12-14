# Purchase review

GemTycoonMain.legacy.luau contains VIP_GAMEPASS_ID and VIP_GIFT_PRODUCT_ID separately from GAMEPASSES around line 613. The table contains Lucky, UltraLucky, MutationKing, DoubleCash, DoubleGems and ExtraBench. Pass IDs and gift developer product IDs have different purposes. Verify pricing and ownership against the experience before changing them.

Start at PASS_BY_KEY, GIFT_PRODUCTS and ownsPass for entitlements. Review MarketplaceService.ProcessReceipt around 9378 and ReplicatedStorage.RobuxStore for product delivery. The shared module is in ReplicatedStorage/RobuxStore.luau and is also read by GemIndexUI. AdminGiftMailbox handles targeted administrative gifts separately.

The local suite checks 14 distinct positive pass and gift IDs and one main receipt assignment. It cannot verify the catalog or delivery. In an isolated test environment, check canceled purchases, duplicate receipt retries, absent recipients and rejoin persistence. Confirm that retries cannot award an item twice and failed saves do not lose purchases.
