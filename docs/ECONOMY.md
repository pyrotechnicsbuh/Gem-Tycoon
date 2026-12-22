# Economy reference

## Friend invites

Rewards → Invite Friends opens Roblox's invite picker. A join counts when Roblox supplies a referring player ID and the joining player is a Roblox friend of the inviter. Sending invitations alone gives no credit. Each inviter can earn credit for up to ten distinct friends across servers. Friends can be returning players. Progress is stored separately from the profile, with separate Studio and live counters. Other servers refresh on the autosave cycle. Offline inviters can claim after rejoining.

Claim milestones in sequence, once each. Three joins grant 15 minutes of 2× base cash. Five grant one Legendary Crate. Ten grant the Trendsetter title, one Mythic Crate and 30 minutes of 2× base cash. The timer starts on claim, uses real time and extends an existing invite boost. Shop prices, offline earnings and wallet rewards are unaffected.

Run tests/invite-friends.luau in Edit for mock checks. Verify actual referral attribution with two Roblox friends joining through an invite in a published test experience.

## Titles and gear

The Mutation Totem costs 2,000 Gems and still gives 1.5× mutation chance for ten minutes. The equipped title can add a small server-side bonus. Only one owned title can apply. Cash perks affect plot earnings, including offline earnings, and are excluded from shop pricing and reward purchase calculations. Mutation perks multiply eligible roll rates, including the totem. The odds display uses the same multiplier. WalkSpeed applies after coils and yields to carry, trap and stun speeds.

Donator, admin-only titles and new direct admin grants are cosmetic. Older profiles have no grant history for otherwise earnable titles. The title menu omits perk descriptions. Run tests/title-perks.luau in Edit for isolated checks.

## Base Shop

All ten additions are permanent cosmetics with no prestige requirement. Buying still requires a market visit. Equipping owned items is free.

| Category | Finish | Price |
|---|---|---:|
| Wall Paint | Dusk Horizon | $8.5M |
| Wall Material | Shipyard Steel | 450 Gems |
| Floor | Caldera | $18M |
| Trim | Ink & Gold | $65M |
| Carpet | Star Atlas | 950 Gems |
| Light Color | Twin Flames | $120M |
| Path Lamps | Pocket Planet | 1,850 Gems |
| Stairs | Piano Keys | $36M |
| Towers | Harbor Beacon | $420M |
| Path | Meteor Shower | $260M |

Cash and Gems filters show priced items in ascending price order. Owned includes free defaults. Unlocked includes owned items and anything without an active event or prestige restriction, regardless of balance. Unowned Collector and reward-only items stay hidden.

## Christmas 2026

The first successful gift of a Rare, Epic, Legendary, Exotic or Secret gem to another player during the event queues one Christmas Present for the sender. All Secret ranks count. The gem's own tier determines eligibility. Mutations and crate rarity have no effect. The saved Nice List flag is independent of the elf and code resets. Admin → Gifts → Nice List? checks the selected local player.

Auto runs from midnight December 24, 2026 until midnight January 4, 2027 in Riga. Admin → Events → Christmas changes the current server or broadcasts to running servers. Auto restores the schedule. Overrides end on restart. Rewards are real even when forced on. Use isolated saves for testing.

- XMAS2026 gives exactly 500 Gems, one Christmas Present, 15 minutes of personal 2× Luck and the XMAS 2026 title. The timer stacks with other boost types and respects the player's luck cap. Admin → Gifts can issue the same bundle, reset its claim or reset Holly’s timer for a selected local player. Resets do not take back earned items.
- Holly stands between spawn and Codes. Every 12 hours she gives one queued crate. Christmas gets 55%. The other 45% follows the ordinary world pool, excluding weather crates and both Collector caches. No pity, dig conversion or payment applies to this gift.
- World drops check overdue tiers and existing weather overrides first. Christmas takes 25% of remaining rolls within the usual cap. Scheduled weather weights become 44 Snowstorm, 28 Rain, 16 Blood Moon and 12 High Noon. Existing cooldowns and admin events stay unchanged.
- Festive doubles income and stacks once alongside other mutations. Base chance is 1% on event-eligible openings and 0.15% per displayed gem each minute, including clear weather. Normal mutation boosts apply. Limited mutations are excluded from Rare Hunter.
- Christmas Present uses saved tier 15 and a 240-second bench timer. Its five ordinary finds unlock Candy Cane Lights. North Star grants Christmas Miracle on unboxing. The Christmas Index page follows the active event, including admin overrides. Saved crates and earned items remain available after the event.

At base luck, North Star rolls first at 0.1%. The five remaining weights are 40, 30, 18, 9 and 2.9. Exact mean income is $232.60/s versus Blood Moon’s $249.525245/s. This compares one unmodified pull from each loot table, excluding mutations, luck, Index bonuses, prestige, multiplayer effects and acquisition times. No sampling is involved.

Run tests/christmas.luau in Studio Edit for isolated rules checks. Playtest the elf on touch and desktop, rejoin during cooldown, open tier 15 and the Golden Cache, then toggle Auto after a weather event. Confirm that the island returns to the scheduled appearance.

## World rolls

The simulator reads the synced main script on each run. It excludes merchant and event entries, takes the last three eligible tiers at their explicit rates and distributes the remaining mass by weight. At c40a065 the base chances are Celestial 0.3%, Ancient 0.08% and Divine 0.015%. Common gets 49.8025%.

Run .\run.cmd simulate 100000 20261214 to repeat the baseline. Arguments are draw count and unsigned 32-bit seed. Each draw uses an independent base-pool selection with a Mulberry32 stream. expectedSD is the binomial standard deviation of each count, sqrt(n p (1-p)). Exact configured probabilities need no sampling estimate.

In Studio, overdue tiers take priority with 30, 60 and 120 minute intervals. Event checks precede ordinary random rolls. Ancient can trigger a dig site or become a Common roll while one exists. These rules, spawn capacity, player competition, unboxing, purchases and offline income are excluded. The simulation cannot estimate hours to P10.

## From unboxing to cash

rollGem handles item selection. Check SNOW.TierWeight, luckFor, mutationMultFor and eventMutationChances before changing odds. mutateStandGems handles existing stands. gemIncome multiplies distinct mutation names once each. Social.RunIncome applies prestige to ordinary gems. Prestigium instead uses 125 plus 5 per level above P4, capped at 155 before mutations. plotIncome applies Double Cash and friend bonuses among other modifiers.

## Prestige

Entry cash for level L is 500000 × 6^(L−1). The simulation prints these costs alongside the multiplier after each prestige. P1 costs 500,000 and gives 1.5×. P10 costs 5,038,848,000,000 and gives 50×. Check PRESTIGE_REQUIREMENTS and prestigeRequirements for inventory gates. doPrestige resets stored plot income and uses Social.PrestigeCash for the new wallet.

When changing Luau formulas, review the JS model and baseline assertions together. The parser supports the current table layout only.

## Collector arrivals

Each successful arrival adds one silent world crate outside the normal cap. It expires after 60 seconds if untouched. The usual price and hidden-drop checks apply. The bonus rolls directly from SNOW.WorldPool with weight 1× for Common and 2× for each other tier, normalized to sum to one. It skips event overrides, pity and dig-site conversion. The base simulator excludes this bonus. Cache preview sorting affects display only.

## Prestige requirements

Run node simulations/prestige.cjs for exact independent base-roll odds. Each row assumes no copy in inventory and repeated openings of that specific crate. Secret checks reduce the remaining regular probability. Median and P90 give the minimum openings for 50% and 90% cumulative success. No random sampling, seed or sampling uncertainty applies. These are individual item counts, excluding boosts, crate acquisition, pity, event changes, theft, other requirements, cash and elapsed time.

Prestige 9 Pharaoh's Mask takes 46 Ancient openings at the median and 153 at P90. Compare live time to acquire crates and time waiting on cash before tuning.

## Coin IDs and existing saves

The Uncommon crate rolls Ancient Coin (`AncientCoin`, Secret, $1,200/s) at a base chance of 1 in 10,000 before its regular pool. Collector's Cache retains the three-coin stack as Collector Coin (`CollectorCoin`, Common, weight 25, $3,500/s).

Before the split, only the Cache coin was obtainable under `AncientCoin`. On load, profiles without `CoinIdsV2` move that ID on stands, in backpacks, in pending rewards and in the gem index to `CollectorCoin`. The next save keeps the marker so new Secrets survive future loads. Outstanding admin mail carries its own version check. Publish both scripts together and restart old servers to keep older code from loading the new IDs.

## Shared server milestones

Each completed workbench opening adds one, including Auto Open, Crate Rain and admin-created crates. No credit for spawning or collecting a crate. The server goal is 50 for 3-4 players, 75 for 5 and 100 for 6. Below three the milestone pauses and hides, leaving the ordinary event timer alone. Progress lasts until the server closes. If departures lower the target below the current count, the next successful opening triggers one payout and excess carries forward.

The server picks Luck, Mutation Chance or Unboxing Speed uniformly and adds 600 seconds at 2x. Existing time stacks. Three independent world rolls use the Collector bonus rules (normal prices, standard hidden-drop checks, 60 seconds to pick up, outside the ordinary cap). Each tier above Common has 1.5 times its original weight before normalization. The Collector keeps its 2x weighting. Neither affects pity or prestige. Run tests/server-milestones.luau in the Studio Edit command bar with synced scripts for isolated population and payout checks.

### Admin milestone testing

Use Admin > Events > Milestone test. This server is the default. One left starts a test and sets the counter one below the goal. The next valid opening triggers the real boost and three drops. Local chat equivalents are /milestone on, /milestone 49 and /milestone off. Local testing pauses the previous progress until Test off or the initiating admin leaves. Turning testing off does not remove earned rewards.

The milestone scope switch is independent of the timed boost switch. Global requires confirmation. Each receiving server, including the sender, checks for at least three players and skips active local tests. Global tests start from the current count, or from the requested value capped one below the local goal. One left uses 49, 74 or 99. The original progress returns after one payout, on Test off or if the server falls below three players. Broadcast confirmation does not guarantee delivery to every server.
