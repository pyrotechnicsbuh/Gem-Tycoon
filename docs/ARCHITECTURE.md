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

The two OLD_* files are historical by name. Their Studio Enabled state is unverified. Neither ReplicatedStorage module is in this checkout. Check those and client listeners in Studio before changing shared contracts.

## Studio checks still needed

1. In a separate test place with isolated data, verify which scripts run and check Output on join.
2. Collect a crate, unbox it, place the gem, compare stand income and pick it back up.
3. Exercise Collector spawning and check the stall model. Rejoin to check inventory persistence.
4. Test prestige with one missing requirement, then with all requirements. Verify the resulting wallet, stored cash and inventory.
5. For purchase changes, follow the receipt checklist in MONETIZATION.md.

Local checks parse selected source declarations. They do not execute Luau, inspect instance properties, or prove that Studio sync is connected.
