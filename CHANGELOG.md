# Changelog

## 2026-12-15

- Show “One left!” with the server crate count when one opening remains.

- Added /milestone and admin Events controls for local tests and one-round global tests on servers with three or more players.

- Added shared server crate milestones at 50 openings for 3-4 players, 75 for 5 and 100 for 6. The progress bar hides and pauses below three. All completed bench openings count, including admin crates and Crate Rain.
- Each completion adds ten minutes of one random 2x server boost and three bonus world crates with 1.5x non-Common weights.

- Cash, potions and Starter Pack receipts now save before acknowledgement. Retried receipts no longer repeat the grant or spending counters.
- Compact HUD controls now open under More. Moved event and boost timers above touch controls. Stabilized menu sizing, enlarged mobile controls and adjusted the cosmetics grid and Store text.
- Limited distant gem animations on the client. No prestige or loot changes.

- Added Global purchases under Player tools for the latest 100 purchase records across servers.

- Added personal records to Stats for rarest bench pull, highest gem income, biggest successful gem steal and most mutations. Existing holdings can seed income and stack records. Earlier pulls and steals cannot be reconstructed.
- Added cross-server chat discoveries for Mega and Ultra Secrets and gems with base per-crate odds of 1 in 100,000 or rarer. Luck and mutations do not affect the threshold. Other qualifying announcements stay local.
- Improved small-screen menu sizing, horizontal tab scrolling, Stats and rewards navigation and starter pack layout.
- Added admin purchase lookup and restricted server admin access to the two explicit user IDs, including after a group transfer.
- Added a prestige requirement odds report. No balance or catalog changes.

## 2026-12-14

- Preserved the original seven-file server checkpoint at c40a065.
- Added project Codex defaults, development guidance, source checks and a seeded base-roll simulator with prestige tables.
- Added the server dependency map and Studio verification checklist. No game behavior changed.
- Verified all 31 sources against Studio, added the shared and client files, and added inventory and direct import checks.
- Sorted Collector odds by tier, added colored tier labels and kept unknown secrets hidden.
- Added a silent 60-second bonus crate on Collector arrival and Pure White (1,000 Gems) and Obsidian (1,500 Gems) lanterns.
- Shared one Starter Pack entitlement between paid purchases and admin gifts. Added prompt locking, receipt save checks, and permanent coil restoration.
- Added Gem packs after Money, with fixed payouts, price checks, and saved purchase IDs.
- Connected the five enabled Gem products to the store. Added native crystal pile icons while product images load or are unavailable.
- Uploaded all five Gem pack thumbnails and linked their Roblox image IDs in the store catalog. Native crystal piles remain as loading placeholders.
- Added store scroll padding so the first column keeps its full rounded outline in every section.
