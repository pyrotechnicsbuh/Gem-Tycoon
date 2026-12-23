# Server map

Baseline c40a065. Search GemTycoonMain.legacy.luau by symbol. Line numbers below are starting points for that revision.

| Area | Entry points | Dependencies |
| --- | --- | --- |
| Crates and gems | rollCrateRarity, rollGem, gemIncome around 976 | GEMS, RARITIES, GemModels.Apply and ApplyCrate |
| Player boosts | luckFor, mutationMultFor, Social.RunIncome, plotIncome around 2360 | profile, pass state, ReplicatedStorage.RobuxStore |
| Base appearance | Social.BaseDecor around 2926 | ReplicatedStorage.BaseDecor |
| World spawns | SNOW.WorldPool and SNOW.WorldDrop around 5631 | Event flags, dig site, per-tier deadlines |
| Prestige | prestigeRequirements at 6597 and doPrestige at 7612 | Inventory, stands, wallet, plot storage, theft state |
| Persistence | loadPlayer and savePlayer | GemTycoon_v3, separate bans and admin mail stores |
| Collector | Social.SpawnCollector around 9347 | CollectorService → CollectorStall → GemModels |
| Gifts | Social.Mail around 9848 | AdminGiftMailbox.new, saved delivery sequence |

Both OLD_* scripts were disabled in the Studio baseline. Their source is backed up alongside the five other server files.

## Shared and client code

The three shared modules live in ReplicatedStorage. BaseDecor supplies base visuals and index previews. RobuxStore supplies store configuration for the server and GemIndexUI. MarketRange is used by CashShopUI, GearShopUI and GemIndexUI.

The 24 client files live under StarterPlayerScripts/StarterPlayerScripts on disk. This maps to StarterPlayer → StarterPlayerScripts in Studio. Preserve the doubled directory while sync is active.

- GemIndexUI/init.local.luau represents the parent LocalScript. CollectionView and PrestigeView are child modules.
- MenuStyle is shared by the index, shop, collector, rewards and announcement interfaces.
- HUD, Hotbar, GemTutorial and GemPromptFilter cover player interaction. WeatherFX, GemFX, UnboxReel, Showtime, BackgroundMusic and CrateCarryPose cover presentation. UnboxReel shows the reveal the server already decided; SNOW.queueReveal holds the gem and its messages until the client reports it. Juice adds instant local feedback to grabbing, placing, opening and collecting, and reads the EndsAt and Opening attributes on BenchCrate. CrateDrops draws the trail, landing target and impact of crates that the server drops from the sky with a SoftFall force. ReplicatedStorage/GameSounds plays named effects from one audio sheet (SHEET) and falls back to built-in sounds. Showtime draws the first-visit flyover, steal chases and the next-goal bar, whose values come from ServerScriptService/EarlyGame. Check AdminPanel, TitleTags and WatchGemAd for their respective features.

The inventory and direct import checks use tests/scripts.json. They cover the current literal require patterns. Runtime remotes, instance properties and module execution still need Studio verification.

## Menu navigation

The SHOP and MY STUFF buttons remember separate pages. Both use GemIndexUI.Panel so Rewards, admin, the compact HUD and market range checks can keep observing one visibility signal. The internal Shop and Store keys still route to Base Decor and Robux Store. Prestige remains separate. MenuStyle provides the tab art, palettes, button feedback and shine. The mobile tab strips scroll horizontally.

MenuStyle.hudButton styles the side buttons and reads their state from the original Text, such as "Music: ON" or "Rewards  •  1". Keep those formats when changing labels. HUD.PadEarnings follows the owner's CollectPad and shows the UncollectedCash attribute.

For purchase QA, use an isolated Studio session with mock saves and a character near the market. On a PC and a phone, check both HUD shortcuts, the stall, each decor group, the filter, Cash and Gems purchases, equipping, all personal tabs and the Roblox purchase prompt. Dismiss the test prompt without confirming payment.

## Group offer and rewards

Only a new save starts with `GroupOfferStage` set to `waiting`. The first stand placement, including automatic placement after unboxing, switches it to `placed`. Once the player has also collected cash, the server consumes the offer. RewardsUI waits for the tutorial's closing hint to disappear and checks membership before showing Join and Later. Later dismisses the one-time offer. The regular Rewards panel remains available.

Both Join buttons use the native group prompt. A successful join starts a server-verified claim with two retries for membership delays. Login and manual claims share the same one-time grant of 50 Gems and one Rare Crate. Double Gems still applies. Run `tests/group-boards.luau` in Edit for mocked membership and ranking checks.

## Plaza rankings

Top Earners and Top Playtime rank lifetime `TotalEarned` and `Playtime` from player saves using `LB_TotalEarned_v1` and `LB_Playtime_v1`. The server ignores any old `BoardStartV2` offsets. Top Donators keeps the original `LB_RobuxSpent_v1` store and lifetime score.

## Studio checks still needed

Run `tests/plot-layout.luau` and `tests/pickups.luau` in Edit for slot, prompt, tutorial and pickup tests. Pickups use server touch checks. Ground Gems use a per-user UTC counter in `GroundGems_v1` with a separate Studio test store. The player's `UncollectedCash` attribute mirrors the whole amount on their pad.

1. In a separate test place with isolated data, verify which scripts run and check Output on join.
2. Collect a crate, unbox it, place the gem, compare stand income and pick it back up.
3. Exercise Collector spawning and check the stall model. Rejoin to check inventory persistence.
4. Test prestige with one missing requirement, then with all requirements. Verify the resulting wallet, stored cash and inventory.
5. For purchase changes, follow the receipt checklist in MONETIZATION.md.

Local checks parse selected source declarations. They do not execute Luau, inspect instance properties, or prove that Studio sync is connected.
