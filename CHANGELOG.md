# Changelog

## Unreleased

- New players get one guaranteed Legendary-tier gem with the full reveal (unpaid crates only, crate 2 to 5).
- One-time goal: open 3 more crates after the first 2 for a free Epic crate that opens in 10 seconds.
- Crate Rain now covers the whole island instead of the plaza, and never lands on a base.
- Crate, gem and coin sounds go through one shared sound list. Landing crates no longer explode; they thud. The game now has its own 16 effects in one uploaded file (source in assets/audio), with soft built-in sounds as a backup if it fails to load.

- Crates now fall like comets: slower, with a glowing trail and a target on the ground, then a thud, dust and sparks. Rare or better crates keep a beam of light until someone takes them.

- The crate loop now answers the moment you press: grabbing, placing and opening have sounds, sparks, a small camera kick and vibration where supported. Free crates and workbenches need a shorter hold.
- Crates drop onto the workbench, rattle through a 3-2-1 and hop when ready. READY now appears exactly when the timer ends.
- Opened gems fly to their stand, and collected cash pours into your wallet as coins.
- A new player's first run gets big moments: a full-screen "YOUR FIRST GEM!" and "FIRST PAYDAY!".

- Rebuilt crate opening. The camera glides to your crate, it shakes harder and harder, the reel shows real 3D gems, and the gem pops out while its income counts up.
- Legendary, Exotic and Secret gems stop on "???" and get a full-screen reveal with a SKIP button. Secrets also send a beam of light into the sky for the whole server.
- Chat announcements, titles and mutation messages now wait until the opener has seen the gem.
- Reel filler tiles follow each crate's real base odds. The old reel showed Secrets on 4% of tiles.
- A new player's first two crates open in 5 seconds whatever the tier, and the very first gem is at least Shiny.
- The first server event starts after 4 minutes instead of 20. Later events are still hourly.
- Added a first-visit island flyover, steal-chase effects for both sides, and a next-goal bar that ends at the first prestige.

- Styled the Prestige, Music, Friends in, Auto Open, Admin, Rewards and More buttons to match SHOP and MY STUFF, with icons and live ON/OFF or reward-count badges.
- Moved uncollected cash from the HUD to a label above the owner's COLLECT CASH pad. It hides at $0.

- Split the HUD into gold SHOP and purple MY STUFF menus. Base Decor now has Walls, Floors and Lights with one filter dropdown. The shared style adds hand-built tab icons, press feedback, a short opening bounce and slow highlights on rare items.

- Raised normal, crate and theft movement speeds to 20, 16 and 14. The first wall picker now shows four colors while Sand and Charcoal remain free.
- Christmas Presents now open in 2 minutes instead of 4.
- Gem pickups on the ground now use a faceted cut-gem model.
- Added ten ground cash pickups and two Gem pickups. A claimed slot refills after 20 seconds. Ground Gems are limited to 50 per UTC day.
- Moved all three ground-floor workbenches into one row inside the entrance and centered the upgrade pads at the back. Saved bench slots stay the same.

- Added a one-time group invitation after the first gem placement and tutorial completion. Joining through RewardsUI automatically claims 50 Gems and a Rare Crate once membership is confirmed.
- Restored all-time Top Earners and Top Playtime rankings, including progress earned after the reset. Top Donators is unchanged.

- Restored the Uncommon crate's Ancient Coin Secret and separated its model from the Collector Coin stack. Existing Cache coins keep their income and collection credit.
- Fixed the base sign to show “1 like” both on refresh and after a vote.
- Added a server-side onboarding funnel for new players from joining through the first steal attempt. Progress carries across sessions.

## 2026-12-18

- Added Rewards → Invite Friends with cross-server progress, one-time claims at 3, 5 and 10 friends, a base cash timer and the Trendsetter title at 10.

- Added title filters, equipped-first sorting and small equipped title perks. Raised the Mutation Totem price to 2,000 Gems.
- Updated the first-time guide to target free crates, recover after respawn and finish when the owner collects cash at the pad.
- Added green mountain ridges and reserved the snowcaps for Christmas. Crystals stay year-round.

- Added ten Base Shop cosmetics, category and currency filters, Owned and Unlocked views, and an empty-state reset. Removed Luxury badges and borders.
- Added one Christmas Present for the first successful Rare-or-better gem gift during Christmas, a private Nice List message and an admin status check.

- Renamed the Christmas crate to Christmas Present. Saved crates still use tier 15.
- Moved the six crystal clusters 12 studs farther out to clear the Collector's cart.

- Moved the Christmas opening to December 24 at midnight in Riga. The Christmas Index page now closes with the event. Long code messages wrap inside the popup.
- Cleared holiday decorations from all six paths, rounded the candy canes and dressed Holly in an R15 catalog outfit. Added a mosaic plaza, crystal outcrops, lagoon and mountains year-round.

- Added the Christmas 2026 schedule, snow-covered island, trees, candy canes, presents and Holly the Elf. Her free crate has a saved 12-hour cooldown. XMAS2026 grants a one-time bundle.
- Added Christmas crates, six keepsakes, Candy Cane Lights, two titles and the stackable Festive mutation. Christmas increases Snowstorm frequency. Festive also rolls in clear weather.
- Added local and global Christmas overrides and selected-player gift controls to the admin panel. Separated visible Index page numbers from saved crate tiers so the hidden Golden Cache page cannot displace Christmas.

- Cash Shop crates, summons, pass gifts, Instant Unbox, respins, stash slots, upgrades and Instant Steals now record the receipt ID and both spending counters before the buyer save. Failed saves stay pending. Duplicate callbacks in the same server and retries with recorded IDs skip the buyer reward.
- Gift checkout now saves the recipient first. Retries reuse the saved destination and confirm the recipient's permanent pass before acknowledging delivery.
- Added mock receipt tests for interrupted saves, rejoining and gift delivery. Updated the Starter Pack test to call the current Store receipt handler.

## 2026-12-17

- Removed the Blood Moon Robux summon. Events can no longer be bought and still start on the normal event timer.
- Set the group reward to group 70088508.
- Robux spent now counts toward Top Donators and the Donator title only once a purchase is granted. Retried receipts for crates, gifts, unboxes, the stash, upgrades, steals and summons no longer count twice.
- Saves keep gifted passes already in the stored profile. A gift written to an offline save while the receiver plays in another server is no longer overwritten by that server's older copy.
- Added Admin > Events > Leaderboards > Refresh now and /lbrefresh to refresh this server's boards within a second.
- Raised base secret odds per crate: Mini 1 in 2,500 (was 10,000), Secret 1 in 10,000 (was 100,000), Mega 1 in 25,000 (was 1,000,000), Ultra 1 in 50,000 (was 250,000). Luck and Mythic multipliers apply as before. Plain Secrets no longer meet the 1 in 100,000 cross-server announcement threshold; Mega and Ultra still announce everywhere.
- Odds below 0.1% in the Gem Index and Mythic odds show as "1 in N" instead of long decimals.
- Path lamp heads bought from the shop are solid on real plots, so players can stand on them. Shop previews are unchanged.
- The Collector's roof panels and ridge are solid.

## 2026-12-15

- Show “One left!” without numbers when one opening remains.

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
