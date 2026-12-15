# Economy reference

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

Prestige 9 Pharaoh's Mask takes 46 Ancient openings at the median and 153 at P90. Compare live time to acquire crates and time waiting on cash before tuning. The server defines AncientCoin twice. Studio uses the later Collector entry, which the report mirrors. Changing that ID could affect saved inventory and needs a separate review.
