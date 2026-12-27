--[[
	GEM TYCOON - v4: crates, display stands and STEALING
	------------------------------------------------------------
	- Crates fall in the middle of the island. Hold E to pick one up.
	- Carry it to a Workbench in your base. It unboxes over a timer.
	- Opening it gives Gems (currency) + a collectible gem for a display stand.
	- Gems on stands earn Cash every second. Collect it on the yellow pad.
	- Lock your door (red pad) for 1:30. Then it opens and can't relock for 30s.

	STEALING
	- Free: hold E (2s) on someone's gem or crate. You carry it slower and must
	  run it home. If the owner gets close, it snaps back. Dying returns it.
	- Instant (Robux, hold F): goes straight to your base. Turned off until
	  STEAL_GEM_PRODUCT_ID / STEAL_CRATE_PRODUCT_ID are set below.
	- A locked door blocks stealing from outside the base.

	Needs the LocalScript "GemPromptFilter" in StarterPlayerScripts,
	which hides prompts that aren't meant for you.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local PolicyService = game:GetService("PolicyService")
-- Chunky part-built gem/crate models live in ServerScriptService.GemModels (required where used:
-- this script is at Luau's 200 top-level locals limit, so no new top-level locals here)

------------------------------------------------------------------
-- SETTINGS (safe to change these numbers)
------------------------------------------------------------------
local PLOT_COUNT = 6
local PLOT_RADIUS = 175           -- how far bases are from the island center
local ISLAND_SIZE = 500           -- island diameter

local CRATE_EVERY = 18 -- at most one ordinary drop per interval, 9s at six players
local MAX_CRATES = 8
-- With 5+ players in the server: 8 crates at once (see the crate spawn loop)
local CRATE_SPAWN_RADIUS = 100    -- (old) crates now land anywhere on open ground, see randomCratePosition
local CRATE_DESPAWN = 150         -- seconds before an untouched crate disappears

local LOCK_DURATION = 90          -- seconds a locked door stays locked
local LOCK_COOLDOWN = 30          -- seconds after it unlocks before you can lock again

local START_STANDS = 3
-- Gems for stands #4 to #26 (#9-14 are on Floor 2, #15-20 on Floor 3, #21-26 on Floor 4)
-- Gems for stands #4 to #32: 8 stands on every floor
local STAND_PRICES = {
	50, 150, 400, 1000, 2500,                                 -- ground floor (#4-8)
	3000, 3500, 4000, 5000, 6000, 7000, 8000, 9000,           -- Floor 2 (#9-16)
	10000, 12000, 14000, 16000, 18000, 20000, 23000, 26000,   -- Floor 3 (#17-24)
	30000, 34000, 38000, 42000, 46000, 50000, 55000, 60000,   -- Floor 4 (#25-32)
}
local WORKBENCH2_PRICE = 250      -- Gems
local FAST_UNBOX_PRICE = 2500     -- Gems
local FAST_UNBOX_BONUS = 0.05       -- Faster Unboxing (Gems): 5% faster
local FAST_UNBOX_PLUS_BONUS = 0.10  -- Faster Unboxing+ (Robux): another 10% faster, stacks

-- Robux versions of the upgrades (Developer Product IDs, 0 = button hidden)
local WORKBENCH2_PRODUCT_ID = 0
local FAST_UNBOX_PRODUCT_ID = 0
local WORKBENCH2_ROBUX_PRICE = 99     -- only used for the button text
local FAST_UNBOX_ROBUX_PRICE = 149
local SELL_MULT = 25              -- selling a gem pays this many seconds of its income

-- PRESTIGE: costs Cash, x6 each level. Resets your Cash, the gems on your stands,
-- and stands / Workbench #2 bought with Gems. Gems, cosmetics, Robux purchases
-- and the VIP Gem are kept. Each level gives permanent bonus income.
local PRESTIGE_BASE_COST = 500000         -- Prestige 1 costs this...
local PRESTIGE_COST_MULT = 6              -- ...then x6 for each level after
-- Cash multiplier at each prestige level (P0 = x1). Past the list: +4 per level.
local PRESTIGE_MULTS = { [0] = 1, 1.5, 2.5, 4, 6, 9, 13, 18, 25, 35, 50 }
local function prestigeMult(level)
	level = level or 0
	if PRESTIGE_MULTS[level] then return PRESTIGE_MULTS[level] end
	return PRESTIGE_MULTS[#PRESTIGE_MULTS] + (level - #PRESTIGE_MULTS) * 4
end
local PRESTIGE_GEM_REWARD = 50            -- Gems per prestige level (P1 = 50, P2 = 100, ...)
-- Stand number -> prestige level needed
local STAND_PRESTIGE = { [6] = 1, [7] = 2, [8] = 3 }
for n = 9, 16 do STAND_PRESTIGE[n] = 3 end  -- Floor 2
for n = 17, 24 do STAND_PRESTIGE[n] = 6 end -- Floor 3
for n = 25, 32 do STAND_PRESTIGE[n] = 8 end -- Floor 4

-- Upper floors of your base: floor -> prestige level needed. Each floor has a free
-- workbench and room for 6 more stands. Reached with the lift pad in the back corner.
local FLOOR_PRESTIGE = { [2] = 3, [3] = 6, [4] = 8 }
-- Faster Unboxing pad on each upper floor: +5% each, Gems, kept through prestige (saved in the profile)
local FLOOR_SPEED = { Bonus = 0.05, Prices = { [2] = 10000, [3] = 30000, [4] = 80000 } }
local FLOOR_HEIGHT = 16

-- Gems that must be on your stands to reach each prestige level (used up, since
-- prestige clears your stands). Levels past the list use the last entry.
local PRESTIGE_REQUIREMENTS = {
	[1] = { "IronOre" }, -- easy first prestige
	[2] = { "Amethyst", "Sapphire" },
	[3] = { "Emerald", "Ruby" },
	[4] = { "GoldNugget", "Diamond" },
	[5] = { "BlackPearl", "Diamond" },
	[6] = { "StarfireCrystal", "RedBeryl" },
	-- each level asks for gems from a crate you can already open
	-- two regular gems from two different crates (never secrets). Tuned with a progression sim.
	[7] = { "SoulGem", "BlackPearl" },           -- Mythic + Legendary
	[8] = { "SunDisc", "AbyssalPearl" },         -- Ancient + Mythic
	[9] = { "PharaohsMask", "Stardust" },        -- Ancient + Celestial
	[10] = { "HeavenlyPearl", "ObsidianBlade" }, -- Divine + Ancient
}


-- Offline earnings: part of your income while you're away
local OFFLINE_RATE = 0.25          -- 25% of normal income
local OFFLINE_MAX_HOURS = 8        -- counts at most 8 hours away (10 hours with VIP, see VIP_OFFLINE_HOURS)

-- Collection: finding every normal item in a crate pays its Gems reward x this
local COLLECTION_REWARD_MULT = 3 -- crates have 8 items each now, so finishing a set pays a bit more

-- Admins can use chat commands (/cash, /gems, /crate, /gem, /bloodmoon, /resetspin, /setprestige)
local ADMINS = { [803924825] = true, [256444] = true } -- User IDs only. A group ID is not a player ID.

-- Stealing
local STEAL_HOLD = 2              -- seconds to hold E to steal
local NORMAL_WALKSPEED = 20
local CARRY_WALKSPEED = 16        -- carrying a crate from the field
local STEAL_WALKSPEED = 14        -- carrying stolen loot (slower, so owners can catch you)
local CATCH_DISTANCE = 0          -- owner this close to a thief = loot snaps back (0 = off, use the Stick)
local STICK_RANGE = 7             -- how far the Stick reaches
local STICK_COOLDOWN = 2.5        -- seconds between swings
-- Bat knockdown: anyone hit falls over for KNOCK_TIME seconds, then can't be knocked
-- down again for KNOCK_IMMUNE seconds (no stun-locking). Set in whack() below.
-- KNOCK_TIME = 1.5, KNOCK_IMMUNE = 4
local STUN_TIME = 1               -- a whacked carrier is slowed for this long
local STUN_WALKSPEED = 6
local STEAL_GEM_PRODUCT_ID = 3744886876    -- Developer Product ID for Instant Steal Gem (0 = off)
local STEAL_CRATE_PRODUCT_ID = 3744886864  -- Developer Product ID for Instant Steal Crate (0 = off)
local STEAL_GEM_PRICE = 39        -- only used for the prompt text
local STEAL_CRATE_PRICE = 39

local DATASTORE_NAME = "GemTycoon_v3" -- change this to wipe everyone's progress
local AUTOSAVE_EVERY = 60

-- Crate tiers. Weight = chance this crate drops (they add up to about 100 here).
-- Price = Cash to buy it in the field (0 / missing = free). Event crates and Crate Rain are free.
local RARITIES = {
	-- UnboxTime is in seconds (1200 = 20 minutes)
	{ Name = "Common",    Color = Color3.fromRGB(190, 190, 190), Weight = 50, UnboxTime = 20,   GemReward = 5,   Price = 0 },
	{ Name = "Uncommon",  Color = Color3.fromRGB(110, 210, 110), Weight = 25, UnboxTime = 45,   GemReward = 10,  Price = 250 },
	{ Name = "Rare",      Color = Color3.fromRGB(70, 140, 255),  Weight = 14, UnboxTime = 120,  GemReward = 25,  Price = 2500 },
	{ Name = "Epic",      Color = Color3.fromRGB(170, 80, 255),  Weight = 7,  UnboxTime = 300,  GemReward = 60,  Price = 25000 },
	{ Name = "Legendary", Color = Color3.fromRGB(255, 190, 40),  Weight = 3,  UnboxTime = 600,  GemReward = 500, Price = 250000 }, -- Legendary+ give lots of Gems: the upper floors cost Gems
	{ Name = "Mythic",    Color = Color3.fromRGB(255, 70, 120),  Weight = 1,  UnboxTime = 1200, GemReward = 1500, Price = 2500000 },
	-- Event crates: Weight 0 = never drops normally, only during their event
	{ Name = "Blood Moon", Color = Color3.fromRGB(150, 10, 20),   Weight = 0,  UnboxTime = 240,  GemReward = 100, Glow = true, Event = "Blood Moon" },
	{ Name = "Snow",      Color = Color3.fromRGB(170, 225, 255), Weight = 0,  UnboxTime = 90,   GemReward = 30,  Glow = true, Event = "Snowstorm" },
	-- Above Mythic. Rare drop with a big price tag, so it's a late-game crate.
	{ Name = "Celestial", Color = Color3.fromRGB(120, 150, 255), Weight = 0.3, UnboxTime = 2400, GemReward = 4000, Price = 25000000, Glow = true },
	-- High Noon event crate (a bit better and rarer than the Blood Moon one)
	{ Name = "High Noon", Color = Color3.fromRGB(235, 160, 60), Weight = 0, UnboxTime = 270, GemReward = 120, Glow = true, Event = "High Noon" },
	-- Late-game crates. Weight 0: they never fall like normal crates.
	-- Ancient: appears buried somewhere on the island (dig it up).
	{ Name = "Ancient", Color = Color3.fromRGB(215, 170, 90), Weight = 0, UnboxTime = 1800, GemReward = 10000, Price = 1000000000, Glow = true },
	-- Divine: sparkles a few times an hour, announced to the server.
	{ Name = "Divine", Color = Color3.fromRGB(255, 230, 150), Weight = 0, UnboxTime = 3600, GemReward = 30000, Price = 5000000000, Glow = true },
	{ Name="Collector’s Cache", Color=Color3.fromHex("B280FF"), Weight=0, UnboxTime=600, GemReward=2500, Merchant=true },
	{ Name="Golden Collector’s Cache", Color=Color3.fromHex("FFCC54"), Weight=0, UnboxTime=600, GemReward=2500, Merchant=true, Golden=true },
	{ Name="Christmas Present", FullName=true, Color=Color3.fromHex("FF5264"), Weight=0, UnboxTime=120, GemReward=75, Glow=true, Event="Christmas 2026" },
}
local SECRET_COLOR = Color3.fromRGB(255, 255, 255)
local MEGA_COLOR = Color3.fromRGB(255, 50, 50)
local ULTRA_COLOR = Color3.fromRGB(110, 220, 255) -- Ultra Secret: between Secret and Mega Secret

-- Everything a crate can contain. Income = Cash per second while on a stand.
-- Rarity = which crate it comes from. Weight = odds among that crate's normal items.
-- Secrets use Chance instead (per crate opened, before luck): 0.0001 = 0.01% (1 in 10,000).
-- Secret kinds: "Mini" 1 in 2,500, "Secret" 1 in 10,000, "Mega" 1 in 25,000, "Ultra" (Snow event) 1 in 50,000.
-- Look: "Rock" = dull lump, "Gem" = glowing crystal. Hint shows on the Gem Index.
local GEMS = {
	-- Christmas 2026. Keep these IDs after the event for saved items and the Index.
	CandyCane = { Rarity=15, Tier="Common", Income=35, Weight=40, Look="Gem", Color=Color3.fromHex("F54D59"), DisplayName="Candy Cane" },
	Snowflake = { Rarity=15, Tier="Uncommon", Income=135, Weight=30, Look="Gem", Color=Color3.fromHex("A1E9FF") },
	ChristmasOrnament = { Rarity=15, Tier="Rare", Income=360, Weight=18, Look="Gem", Color=Color3.fromHex("35E89E"), DisplayName="Christmas Ornament" },
	GingerbreadMan = { Rarity=15, Tier="Epic", Income=720, Weight=9, Look="Gem", Color=Color3.fromHex("C77A42"), DisplayName="Gingerbread Man" },
	SantasHat = { Rarity=15, Tier="Legendary", Income=1500, Weight=2.9, Look="Gem", Color=Color3.fromHex("FF334D"), DisplayName="Santa's Hat" },
	NorthStar = { Rarity=15, Secret="Secret", Income=5000, Chance=0.001, Look="Gem", Color=Color3.fromHex("FFDF68"), DisplayName="North Star", Hint="Follow the light above the tree." },
	-- Every crate has the same loot table shape (Tier = rarity inside the crate):
	-- 2 Common (30, 25), 2 Uncommon (15, 12), 2 Rare (8, 5), 1 Epic (3.5), 1 Legendary (1.5), plus secrets.

	-- Common crate: dirt and rocks
	Dirt     = { Rarity = 1, Tier = "Common",    Income = 0.5, Weight = 30,  Look = "Rock", Color = Color3.fromRGB(105, 70, 40) },
	Stone    = { Rarity = 1, Tier = "Common",    Income = 1,   Weight = 25,  Look = "Rock", Color = Color3.fromRGB(130, 130, 130) },
	ClayLump = { Rarity = 1, Tier = "Uncommon",  Income = 2,   Weight = 15,  Look = "Rock", Color = Color3.fromRGB(180, 110, 70), DisplayName = "Clay Lump" },
	Flint    = { Rarity = 1, Tier = "Uncommon",  Income = 2,   Weight = 12,  Look = "Rock", Color = Color3.fromRGB(70, 70, 78) },
	Coal     = { Rarity = 1, Tier = "Rare",      Income = 3,   Weight = 8,   Look = "Rock", Color = Color3.fromRGB(28, 28, 30) },
	Geode    = { Rarity = 1, Tier = "Rare",      Income = 4,   Weight = 5,   Look = "Rock", Color = Color3.fromRGB(120, 90, 160) },
	Fossil   = { Rarity = 1, Tier = "Epic",      Income = 7,   Weight = 3.5, Look = "Rock", Color = Color3.fromRGB(210, 195, 160) },
	FoolsGold = { Rarity = 1, Tier = "Legendary", Income = 15, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(215, 190, 90), DisplayName = "Fool's Gold" },
	SuspiciousRock = { Rarity = 1, Income = 500, Secret = "Secret", Chance = 0.0001, Look = "Rock",
		Color = Color3.fromRGB(125, 125, 125), DisplayName = "Suspicious Rock", Hint = "Just a rock... right?" },

	-- Uncommon crate: raw ores
	CopperOre   = { Rarity = 2, Tier = "Common",    Income = 5,  Weight = 30,  Look = "Rock", Color = Color3.fromRGB(190, 110, 60), DisplayName = "Copper Ore" },
	TinOre      = { Rarity = 2, Tier = "Common",    Income = 6,  Weight = 25,  Look = "Rock", Color = Color3.fromRGB(170, 175, 180), DisplayName = "Tin Ore" },
	IronOre     = { Rarity = 2, Tier = "Uncommon",  Income = 8,  Weight = 15,  Look = "Rock", Color = Color3.fromRGB(140, 95, 80), DisplayName = "Iron Ore" },
	SaltCrystal = { Rarity = 2, Tier = "Uncommon",  Income = 10, Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(240, 235, 225), DisplayName = "Salt Crystal" },
	SilverOre   = { Rarity = 2, Tier = "Rare",      Income = 13, Weight = 8,   Look = "Rock", Color = Color3.fromRGB(195, 200, 210), DisplayName = "Silver Ore" },
	CobaltOre   = { Rarity = 2, Tier = "Rare",      Income = 16, Weight = 5,   Look = "Rock", Color = Color3.fromRGB(60, 90, 190), DisplayName = "Cobalt Ore" },
	PlatinumOre = { Rarity = 2, Tier = "Epic",      Income = 25, Weight = 3.5, Look = "Rock", Color = Color3.fromRGB(220, 225, 230), DisplayName = "Platinum Ore" },
	MithrilOre  = { Rarity = 2, Tier = "Legendary", Income = 50, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(170, 220, 240), DisplayName = "Mithril Ore" },
	AncientCoin = { Rarity = 2, Income = 1200, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(230, 180, 60), DisplayName = "Ancient Coin", Hint = "Lost by someone long ago." },

	-- Rare crate: first real minerals
	Quartz      = { Rarity = 3, Tier = "Common",    Income = 18,  Weight = 30,  Look = "Gem", Color = Color3.fromRGB(240, 240, 250) },
	Obsidian    = { Rarity = 3, Tier = "Common",    Income = 22,  Weight = 25,  Look = "Gem", Color = Color3.fromRGB(40, 25, 55) },
	Jade        = { Rarity = 3, Tier = "Uncommon",  Income = 26,  Weight = 15,  Look = "Gem", Color = Color3.fromRGB(70, 170, 110) },
	Amethyst    = { Rarity = 3, Tier = "Uncommon",  Income = 30,  Weight = 12,  Look = "Gem", Color = Color3.fromRGB(160, 90, 220) },
	Garnet      = { Rarity = 3, Tier = "Rare",      Income = 38,  Weight = 8,   Look = "Gem", Color = Color3.fromRGB(150, 20, 40) },
	Aquamarine  = { Rarity = 3, Tier = "Rare",      Income = 45,  Weight = 5,   Look = "Gem", Color = Color3.fromRGB(110, 220, 230) },
	Tanzanite   = { Rarity = 3, Tier = "Epic",      Income = 70,  Weight = 3.5, Look = "Gem", Color = Color3.fromRGB(80, 60, 200) },
	Alexandrite = { Rarity = 3, Tier = "Legendary", Income = 140, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(60, 160, 140) },
	CrystalSkull = { Rarity = 3, Income = 3000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(200, 240, 255), DisplayName = "Crystal Skull", Hint = "It stares back." },

	-- Epic crate: proper gems
	Topaz        = { Rarity = 4, Tier = "Common",    Income = 60,  Weight = 30,  Look = "Gem", Color = Color3.fromRGB(255, 170, 60) },
	Sapphire     = { Rarity = 4, Tier = "Common",    Income = 75,  Weight = 25,  Look = "Gem", Color = Color3.fromRGB(40, 90, 230) },
	Emerald      = { Rarity = 4, Tier = "Uncommon",  Income = 90,  Weight = 15,  Look = "Gem", Color = Color3.fromRGB(40, 200, 100) },
	Ruby         = { Rarity = 4, Tier = "Uncommon",  Income = 110, Weight = 12,  Look = "Gem", Color = Color3.fromRGB(220, 30, 50) },
	Spinel       = { Rarity = 4, Tier = "Rare",      Income = 140, Weight = 8,   Look = "Gem", Color = Color3.fromRGB(230, 60, 120) },
	Tourmaline   = { Rarity = 4, Tier = "Rare",      Income = 170, Weight = 5,   Look = "Gem", Color = Color3.fromRGB(50, 180, 140) },
	ImperialJade = { Rarity = 4, Tier = "Epic",      Income = 260, Weight = 3.5, Look = "Gem", Color = Color3.fromRGB(20, 150, 80), DisplayName = "Imperial Jade" },
	StarSapphire = { Rarity = 4, Tier = "Legendary", Income = 550, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(30, 60, 200), DisplayName = "Star Sapphire" },
	PhoenixFeather = { Rarity = 4, Income = 6000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 120, 30), DisplayName = "Phoenix Feather", Hint = "Still warm." },
	EyeOfTheStorm = { Rarity = 4, Income = 15000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(120, 200, 255), DisplayName = "Eye of the Storm", Hint = "Thunder in a stone." },

	-- Legendary crate: precious
	GoldNugget  = { Rarity = 5, Tier = "Common",    Income = 250,  Weight = 30,  Look = "Gem", Color = Color3.fromRGB(255, 200, 50), DisplayName = "Gold Nugget" },
	Opal        = { Rarity = 5, Tier = "Common",    Income = 300,  Weight = 25,  Look = "Gem", Color = Color3.fromRGB(200, 230, 240) },
	BlackPearl  = { Rarity = 5, Tier = "Uncommon",  Income = 380,  Weight = 15,  Look = "Gem", Color = Color3.fromRGB(35, 35, 50), DisplayName = "Black Pearl" },
	Diamond     = { Rarity = 5, Tier = "Uncommon",  Income = 450,  Weight = 12,  Look = "Gem", Color = Color3.fromRGB(190, 245, 255) },
	RedBeryl    = { Rarity = 5, Tier = "Rare",      Income = 600,  Weight = 8,   Look = "Gem", Color = Color3.fromRGB(200, 30, 70), DisplayName = "Red Beryl" },
	Painite     = { Rarity = 5, Tier = "Rare",      Income = 720,  Weight = 5,   Look = "Gem", Color = Color3.fromRGB(150, 60, 40) },
	BlueDiamond = { Rarity = 5, Tier = "Epic",      Income = 1100, Weight = 3.5, Look = "Gem", Color = Color3.fromRGB(80, 160, 255), DisplayName = "Blue Diamond" },
	RoyalSceptre = { Rarity = 5, Tier = "Exotic", Income = 4500, Weight = 0.2, Look = "Gem", Color = Color3.fromRGB(255, 205, 70), DisplayName = "Royal Sceptre" },
	PinkStarDiamond = { Rarity = 5, Tier = "Legendary", Income = 2200, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(255, 140, 200), DisplayName = "Pink Star Diamond" },
	CrownOfTheIsland = { Rarity = 5, Income = 12000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 215, 90), DisplayName = "Crown of the Island", Hint = "Fit for a ruler." },
	DragonsEye = { Rarity = 5, Income = 5000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(255, 60, 40), DisplayName = "Dragon's Eye", Hint = "It blinked." },
	HeartOfTheIsland = { Rarity = 5, Income = 40000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(80, 255, 140), DisplayName = "Heart of the Island", Hint = "The island's pulse." },

	-- Mythic crate: magical
	StarfireCrystal = { Rarity = 6, Tier = "Common",    Income = 1200,  Weight = 30,  Look = "Gem", Color = Color3.fromRGB(255, 150, 220), DisplayName = "Starfire Crystal" },
	FrozenHeart     = { Rarity = 6, Tier = "Common",    Income = 1500,  Weight = 25,  Look = "Gem", Color = Color3.fromRGB(150, 220, 255), DisplayName = "Frozen Heart" },
	AbyssalPearl    = { Rarity = 6, Tier = "Uncommon",  Income = 1800,  Weight = 15,  Look = "Gem", Color = Color3.fromRGB(30, 60, 130), DisplayName = "Abyssal Pearl" },
	DragonScale     = { Rarity = 6, Tier = "Uncommon",  Income = 2000,  Weight = 12,  Look = "Gem", Color = Color3.fromRGB(40, 150, 70), DisplayName = "Dragon Scale" },
	ThunderCrystal  = { Rarity = 6, Tier = "Rare",      Income = 2600,  Weight = 8,   Look = "Gem", Color = Color3.fromRGB(255, 240, 90), DisplayName = "Thunder Crystal" },
	TimeCrystal     = { Rarity = 6, Tier = "Rare",      Income = 3200,  Weight = 5,   Look = "Gem", Color = Color3.fromRGB(120, 255, 230), DisplayName = "Time Crystal" },
	SoulGem         = { Rarity = 6, Tier = "Epic",      Income = 5000,  Weight = 3.5, Look = "Gem", Color = Color3.fromRGB(150, 80, 255), DisplayName = "Soul Gem" },
	PhilosophersStone = { Rarity = 6, Tier = "Legendary", Income = 10000, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(230, 20, 40), DisplayName = "Philosopher's Stone" },
	VoidShard = { Rarity = 6, Income = 15000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(90, 0, 160), DisplayName = "Void Shard", Hint = "A piece of nothing." },
	MeteoriteCore = { Rarity = 6, Income = 35000, Secret = "Secret", Chance = 0.0001, Look = "Rock",
		Color = Color3.fromRGB(90, 50, 40), DisplayName = "Meteorite Core", Hint = "Fell from the sky." },
	ShardOfCreation = { Rarity = 6, Income = 100000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(255, 255, 255), DisplayName = "Shard of Creation", Hint = "Where it all began." },

	-- Celestial: from the stars. Its own loot table, Tier = rarity inside the crate.
	MoonRock    = { Rarity = 9, Tier = "Common",    Income = 2000,  Weight = 30,  Look = "Rock", Color = Color3.fromRGB(165, 165, 175), DisplayName = "Moon Rock" },
	Stardust    = { Rarity = 9, Tier = "Common",    Income = 2500,  Weight = 25,  Look = "Gem",  Color = Color3.fromRGB(235, 225, 255) },
	Moonstone   = { Rarity = 9, Tier = "Uncommon",  Income = 3500,  Weight = 15,  Look = "Gem",  Color = Color3.fromRGB(215, 225, 255) },
	Sunstone    = { Rarity = 9, Tier = "Uncommon",  Income = 4000,  Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(255, 170, 60) },
	CometShard  = { Rarity = 9, Tier = "Rare",      Income = 6000,  Weight = 8,   Look = "Gem",  Color = Color3.fromRGB(120, 200, 255), DisplayName = "Comet Shard" },
	StarlightCrystal = { Rarity = 9, Tier = "Rare", Income = 7500,  Weight = 5,   Look = "Gem",  Color = Color3.fromRGB(255, 245, 170), DisplayName = "Starlight Crystal" },
	NebulaOpal  = { Rarity = 9, Tier = "Epic",      Income = 12000, Weight = 3.5, Look = "Gem",  Color = Color3.fromRGB(180, 100, 255), DisplayName = "Nebula Opal" },
	GalaxyHeart = { Rarity = 9, Tier = "Legendary", Income = 25000, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(255, 120, 220), DisplayName = "Galaxy Heart" },
	ShootingStar = { Rarity = 9, Income = 50000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(255, 250, 210), DisplayName = "Shooting Star", Hint = "Make a wish." },
	SupernovaCore = { Rarity = 9, Income = 120000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 240, 200), DisplayName = "Supernova Core", Hint = "A dying star's last light." },
	BlackHole = { Rarity = 9, Income = 400000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(25, 10, 45), DisplayName = "Black Hole", Hint = "Even light can't escape." },

	-- Ancient crate: relics dug up from the island. Exotic = 0.2%, between Legendary and the secrets.
	TempleStone   = { Rarity = 11, Tier = "Common",    Income = 8000,   Weight = 30,  Look = "Rock", Color = Color3.fromRGB(185, 160, 115), DisplayName = "Temple Stone" },
	RuneStone     = { Rarity = 11, Tier = "Common",    Income = 10000,  Weight = 25,  Look = "Rock", Color = Color3.fromRGB(110, 115, 125), DisplayName = "Rune Stone" },
	ClayTablet    = { Rarity = 11, Tier = "Uncommon",  Income = 14000,  Weight = 15,  Look = "Rock", Color = Color3.fromRGB(190, 120, 80), DisplayName = "Clay Tablet" },
	BronzeScarab  = { Rarity = 11, Tier = "Uncommon",  Income = 18000,  Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(185, 120, 50), DisplayName = "Bronze Scarab" },
	ObsidianBlade = { Rarity = 11, Tier = "Rare",      Income = 26000,  Weight = 8,   Look = "Gem",  Color = Color3.fromRGB(45, 30, 60), DisplayName = "Obsidian Blade" },
	JadeMask      = { Rarity = 11, Tier = "Rare",      Income = 34000,  Weight = 5,   Look = "Gem",  Color = Color3.fromRGB(60, 170, 110), DisplayName = "Jade Mask" },
	SunDisc       = { Rarity = 11, Tier = "Epic",      Income = 55000,  Weight = 3.5, Look = "Gem",  Color = Color3.fromRGB(255, 190, 50), DisplayName = "Sun Disc" },
	PharaohsMask  = { Rarity = 11, Tier = "Legendary", Income = 100000, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(255, 200, 60), DisplayName = "Pharaoh's Mask" },
	GoldenIdol    = { Rarity = 11, Tier = "Exotic",    Income = 250000, Weight = 0.2, Look = "Gem",  Color = Color3.fromRGB(255, 200, 40), DisplayName = "Golden Idol" },
	CursedAmulet = { Rarity = 11, Income = 800000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(120, 255, 140), DisplayName = "Cursed Amulet", Hint = "Don't put it on." },
	EternalTorch = { Rarity = 11, Income = 2000000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 160, 60), DisplayName = "Eternal Torch", Hint = "It has burned for 5,000 years." },
	CrystalPyramid = { Rarity = 11, Income = 6000000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(140, 230, 255), DisplayName = "Crystal Pyramid", Hint = "The builders were never found." },

	-- Divine crate: sparkles.
	CloudStone    = { Rarity = 12, Tier = "Common",    Income = 120000,  Weight = 30,  Look = "Rock", Color = Color3.fromRGB(235, 240, 250), DisplayName = "Cloud Stone" },
	Celestine     = { Rarity = 12, Tier = "Common",    Income = 150000,  Weight = 25,  Look = "Gem",  Color = Color3.fromRGB(150, 200, 255) },
	HaloQuartz    = { Rarity = 12, Tier = "Uncommon",  Income = 210000,  Weight = 15,  Look = "Gem",  Color = Color3.fromRGB(255, 245, 200), DisplayName = "Halo Quartz" },
	SunbeamShard  = { Rarity = 12, Tier = "Uncommon",  Income = 270000,  Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(255, 220, 120), DisplayName = "Sunbeam Shard" },
	AngelsTear    = { Rarity = 12, Tier = "Rare",      Income = 400000,  Weight = 8,   Look = "Gem",  Color = Color3.fromRGB(180, 225, 255), DisplayName = "Angel's Tear" },
	HeavenlyPearl = { Rarity = 12, Tier = "Rare",      Income = 520000,  Weight = 5,   Look = "Gem",  Color = Color3.fromRGB(255, 248, 235), DisplayName = "Heavenly Pearl" },
	SeraphCrystal = { Rarity = 12, Tier = "Epic",      Income = 800000,  Weight = 3.5, Look = "Gem",  Color = Color3.fromRGB(255, 190, 130), DisplayName = "Seraph Crystal" },
	HolyGrail     = { Rarity = 12, Tier = "Legendary", Income = 1500000, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(255, 210, 90), DisplayName = "Holy Grail" },
	AngelsHalo = { Rarity = 12, Income = 12000000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(255, 235, 130), DisplayName = "Angel's Halo", Hint = "Someone up there lost it." },
	WingsOfDawn = { Rarity = 12, Income = 30000000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 200, 170), DisplayName = "Wings of Dawn", Hint = "First light, taking flight." },
	Divinium = { Rarity = 12, Income = 90000000, Secret = "Mega", Chance = 0.00004, Look = "Gem",
		Color = Color3.fromRGB(255, 235, 160), Hint = "The purest ore there is." },

	BrokenCompass = {Rarity=13, DisplayName="Broken Compass", Income=3000, Color=Color3.fromHex("C76A56"), Look="Gem", Tier="Common", Weight=30},
	CollectorCoin = {Rarity=13, DisplayName="Collector Coin", Income=3500, Color=Color3.fromHex("F5B751"), Look="Gem", Tier="Common", Weight=25},
	JadeScarab = {Rarity=13, DisplayName="Jade Scarab", Income=4500, Color=Color3.fromHex("45D7AE"), Look="Gem", Tier="Uncommon", Weight=15},
	RoyalSeal = {Rarity=13, DisplayName="Royal Seal", Income=5500, Color=Color3.fromHex("ED5A69"), Look="Gem", Tier="Uncommon", Weight=12},
	EnchantedHourglass = {Rarity=13, DisplayName="Enchanted Hourglass", Income=8000, Color=Color3.fromHex("9CD5FF"), Look="Gem", Tier="Rare", Weight=8},
	LostCrown = {Rarity=13, DisplayName="Lost Crown", Income=10000, Color=Color3.fromHex("FFC141"), Look="Gem", Tier="Rare", Weight=5},
	EyeOfEternity = {Rarity=13, DisplayName="Eye of Eternity", Income=18000, Color=Color3.fromHex("AC81FF"), Look="Gem", Tier="Epic", Weight=3.5},
	CollectorsDiamond = {Rarity=13, DisplayName="Collector’s Diamond", Income=40000, Color=Color3.fromHex("75ECFF"), Look="Gem", Tier="Legendary", Weight=1.5},
	HeartOfTime = {Rarity=13, DisplayName="Heart of Time", Income=500000, Color=Color3.fromHex("FF638E"), Look="Gem", Secret="Secret", Chance=.0001, Hint="Still ticking after all these years."},
	TheFirstGem = {Rarity=13, DisplayName="The First Gem", Income=1500000, Color=Color3.fromHex("FFEEBD"), Look="Gem", Secret="Mega", Chance=.00005, Hint="Before the first mine."},
	Prestigium = { Rarity=6, Tier="Prestige", Income=125, Exclusive=true, NoSteal=true, Look="Gem", Color=Color3.fromHex("AA75FF") },
	-- Disguised world drops are independent of normal loot and Index completion.
	WreckedCrate = { Rarity=6, Tier="Rare", Income=2600, Exclusive=true, Look="Gem", Color=Color3.fromHex("86D9FF"), DisplayName="Wrecked Crate" },
	Mimic = { Rarity=6, Tier="Epic", Income=5000, Exclusive=true, Look="Gem", Color=Color3.fromHex("FF443B"), DisplayName="Mimic" },
	SuspiciousCrate = { Rarity=6, Secret="Secret", Income=120000, Exclusive=true, Look="Gem", Color=Color3.fromHex("CA5AFF"), DisplayName="Chaos Box" },
	-- Exclusive: not in any crate and not in the Gem Index. A thank-you gift, given once to VIPs.
	-- Otherwise a normal gem: can be stolen, sold, mutated, and is cleared by prestige.
	VipGem = { Rarity = 3, Income = 45, Exclusive = true, Look = "Gem",
		Color = Color3.fromRGB(255, 200, 40), DisplayName = "VIP Gem" },

	-- Blood Crate (Blood Moon event only). Every event crate has one "trash" item.
	RottenBone   = { Rarity = 7, Tier = "Common",    Income = 20,   Weight = 30,  Look = "Rock", Color = Color3.fromRGB(170, 160, 130), DisplayName = "Rotten Bone" },
	Bloodstone   = { Rarity = 7, Tier = "Common",    Income = 150,  Weight = 25,  Look = "Gem", Color = Color3.fromRGB(120, 10, 20) },
	VampireFang  = { Rarity = 7, Tier = "Uncommon",  Income = 220,  Weight = 15,  Look = "Gem", Color = Color3.fromRGB(235, 225, 210), DisplayName = "Vampire Fang" },
	CrimsonHeart = { Rarity = 7, Tier = "Uncommon",  Income = 320,  Weight = 12,  Look = "Gem", Color = Color3.fromRGB(200, 20, 40), DisplayName = "Crimson Heart" },
	Moonshard    = { Rarity = 7, Tier = "Rare",      Income = 480,  Weight = 8,   Look = "Gem", Color = Color3.fromRGB(255, 120, 120) },
	CursedRuby   = { Rarity = 7, Tier = "Rare",      Income = 620,  Weight = 5,   Look = "Gem", Color = Color3.fromRGB(130, 0, 30), DisplayName = "Cursed Ruby" },
	BloodChalice = { Rarity = 7, Tier = "Epic",      Income = 950,  Weight = 3.5, Look = "Gem", Color = Color3.fromRGB(180, 140, 60), DisplayName = "Blood Chalice" },
	BloodCrown   = { Rarity = 7, Tier = "Legendary", Income = 2000, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(170, 10, 30), DisplayName = "Blood Crown" },
	EyeOfTheBloodMoon = { Rarity = 7, Income = 20000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 30, 30), DisplayName = "Eye of the Blood Moon", Hint = "It only opens under a red sky." },

	-- High Noon Crate (High Noon event only): the Wild West
	Tumbleweed     = { Rarity = 10, Tier = "Common",    Income = 25,   Weight = 30,  Look = "Rock", Color = Color3.fromRGB(170, 130, 80) },
	DesertGlass    = { Rarity = 10, Tier = "Common",    Income = 170,  Weight = 25,  Look = "Gem",  Color = Color3.fromRGB(210, 230, 170), DisplayName = "Desert Glass" },
	CactusFlower   = { Rarity = 10, Tier = "Uncommon",  Income = 250,  Weight = 15,  Look = "Gem",  Color = Color3.fromRGB(255, 110, 170), DisplayName = "Cactus Flower" },
	SunbakedAmber  = { Rarity = 10, Tier = "Uncommon",  Income = 360,  Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(255, 150, 30), DisplayName = "Sunbaked Amber" },
	SheriffsStar   = { Rarity = 10, Tier = "Rare",      Income = 540,  Weight = 8,   Look = "Gem",  Color = Color3.fromRGB(240, 200, 80), DisplayName = "Sheriff's Star" },
	RattlerFang    = { Rarity = 10, Tier = "Rare",      Income = 700,  Weight = 5,   Look = "Gem",  Color = Color3.fromRGB(235, 225, 200), DisplayName = "Rattler Fang" },
	GoldenSpur     = { Rarity = 10, Tier = "Epic",      Income = 1100, Weight = 3.5, Look = "Gem",  Color = Color3.fromRGB(255, 200, 60), DisplayName = "Golden Spur" },
	OutlawsTreasure = { Rarity = 10, Tier = "Legendary", Income = 2300, Weight = 1.5, Look = "Gem", Color = Color3.fromRGB(255, 215, 90), DisplayName = "Outlaw's Treasure" },
	MiragePearl = { Rarity = 10, Income = 6000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(150, 230, 255), DisplayName = "Mirage Pearl", Hint = "Is it even there?" },
	NoonSun = { Rarity = 10, Income = 24000, Secret = "Secret", Chance = 0.0001, Look = "Gem",
		Color = Color3.fromRGB(255, 230, 120), DisplayName = "Noon Sun", Hint = "Twelve o'clock, every day." },

	-- Snow Crate (Snowstorm event only). A beginner-friendly event crate.
	Snowball      = { Rarity = 8, Tier = "Common",    Income = 3,   Weight = 30,  Look = "Rock", Color = Color3.fromRGB(240, 245, 255) },
	Icicle        = { Rarity = 8, Tier = "Common",    Income = 12,  Weight = 25,  Look = "Gem",  Color = Color3.fromRGB(200, 235, 255) },
	FrostQuartz   = { Rarity = 8, Tier = "Uncommon",  Income = 20,  Weight = 15,  Look = "Gem",  Color = Color3.fromRGB(180, 220, 255), DisplayName = "Frost Quartz" },
	GlacierShard  = { Rarity = 8, Tier = "Uncommon",  Income = 35,  Weight = 12,  Look = "Gem",  Color = Color3.fromRGB(120, 190, 255), DisplayName = "Glacier Shard" },
	AuroraCrystal = { Rarity = 8, Tier = "Rare",      Income = 60,  Weight = 8,   Look = "Gem",  Color = Color3.fromRGB(120, 255, 200), DisplayName = "Aurora Crystal" },
	PolarPearl    = { Rarity = 8, Tier = "Rare",      Income = 75,  Weight = 5,   Look = "Gem",  Color = Color3.fromRGB(235, 245, 255), DisplayName = "Polar Pearl" },
	FrostDiamond  = { Rarity = 8, Tier = "Epic",      Income = 120, Weight = 3.5, Look = "Gem",  Color = Color3.fromRGB(190, 235, 255), DisplayName = "Frost Diamond" },
	WinterCrown   = { Rarity = 8, Tier = "Legendary", Income = 250, Weight = 1.5, Look = "Gem",  Color = Color3.fromRGB(160, 215, 255), DisplayName = "Winter Crown" },
	SnowGlobe = { Rarity = 8, Income = 1000, Secret = "Mini", Chance = 0.0004, Look = "Gem",
		Color = Color3.fromRGB(200, 230, 255), DisplayName = "Snow Globe", Hint = "A tiny storm inside." },
	HeartOfTheBlizzard = { Rarity = 8, Income = 10000, Secret = "Ultra", Chance = 0.00002, Look = "Gem",
		Color = Color3.fromRGB(110, 220, 255), DisplayName = "Heart of the Blizzard", Hint = "Beats only in the coldest storm." },
}

-- Old item names from earlier versions, so saved gems still load
local LEGACY_IDS = { VoidOpal = "Diamond", Pebble = "Dirt" }

------------------------------------------------------------------
-- BASE SHOP: paints & materials (bought at the market stalls in the plaza)
-- Price 0 = free for everyone. Currency = "Cash" or "Gems".
-- Starter = offered in the free color pick when you first claim a base.
-- Bought items stay owned; switch between them any time.
------------------------------------------------------------------
local MARKET_RADIUS = 32          -- how far the stalls are from the spawn
local SHOP_BUY_DISTANCE = 60      -- must be this close to the center to buy

local SHOP_SLOTS = {
	{ Id = "WallColor", Name = "Wall Paint" },
	{ Id = "WallMaterial", Name = "Wall Material" },
	{ Id = "FloorMaterial", Name = "Floor" },
	{ Id = "TrimColor", Name = "Trim" },
	{ Id = "CarpetColor", Name = "Carpet" },
	{ Id = "LanternColor", Name = "Light Color" },
	{ Id = "LampStyle", Name = "Path Lamps" },
	{ Id = "StairStyle", Name = "Stairs" },
	{ Id = "TowerStyle", Name = "Towers" },
	{ Id = "PathStyle", Name = "Path" },
}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local SHOP_ITEMS = {
	-- Two-tone finishes and crafted scenery. Keep seasonal and reward items separate.
	{ Id="Wall_Dusk", Slot="WallColor", Name="Dusk Horizon", Color=rgb(66,45,104), Accent=rgb(230,107,117), Price=8500000, Currency="Cash" },
	{ Id="WallMat_Shipyard", Slot="WallMaterial", Name="Shipyard Steel", Material="DiamondPlate", Price=450, Currency="Gems" },
	{ Id="Floor_Caldera", Slot="FloorMaterial", Name="Caldera", Material="CrackedLava", Color=rgb(104,48,41), Price=18000000, Currency="Cash" },
	{ Id="Trim_Kintsugi", Slot="TrimColor", Name="Ink & Gold", Material="Metal", Color=rgb(32,32,55), Accent=rgb(255,195,74), Price=65000000, Currency="Cash" },
	{ Id="Carpet_Stars", Slot="CarpetColor", Name="Star Atlas", Material="Fabric", Color=rgb(31,35,81), Price=950, Currency="Gems" },
	{ Id="Lantern_Twin", Slot="LanternColor", Name="Twin Flames", Color=rgb(255,116,56), Accent=rgb(68,224,255), Price=120000000, Currency="Cash" },
	{ Id="Lamp_Orbit", Slot="LampStyle", Name="Pocket Planet", Price=1850, Currency="Gems" },
	{ Id="Stairs_Piano", Slot="StairStyle", Name="Piano Keys", Material="SmoothPlastic", Color=rgb(250,239,210), Accent=rgb(31,27,42), Price=36000000, Currency="Cash" },
	{ Id="Tower_Beacon", Slot="TowerStyle", Name="Harbor Beacon", Material="Concrete", Color=rgb(244,235,213), Price=420000000, Currency="Cash" },
	{ Id="Path_Comet", Slot="PathStyle", Name="Meteor Shower", Material="Basalt", Color=rgb(32,37,67), Price=260000000, Currency="Cash" },
	-- All six are free. Only the four flagged colors appear on first claim.
	{ Id = "Wall_SlateBlue", Slot = "WallColor", Name = "Slate Blue",   Color = rgb(95, 110, 140),  Price = 0, Starter = true },
	{ Id = "Wall_BrickRed",  Slot = "WallColor", Name = "Brick Red",    Color = rgb(150, 60, 50),   Price = 0, Starter = true },
	{ Id = "Wall_Forest",    Slot = "WallColor", Name = "Forest Green", Color = rgb(60, 110, 70),   Price = 0, Starter = true },
	{ Id = "Wall_Sand",      Slot = "WallColor", Name = "Sand",         Color = rgb(205, 185, 140), Price = 0 },
	{ Id = "Wall_Charcoal",  Slot = "WallColor", Name = "Charcoal",     Color = rgb(60, 60, 65),    Price = 0 },
	{ Id = "Wall_Lavender",  Slot = "WallColor", Name = "Lavender",     Color = rgb(150, 130, 190), Price = 0, Starter = true },
	{ Id = "Wall_Sky",       Slot = "WallColor", Name = "Sky Blue",     Color = rgb(110, 180, 235), Price = 20000, Currency = "Cash" },
	{ Id = "Wall_Pink",      Slot = "WallColor", Name = "Bubblegum",    Color = rgb(240, 140, 190), Price = 25000, Currency = "Cash" },
	{ Id = "Wall_Orange",    Slot = "WallColor", Name = "Tangerine",    Color = rgb(240, 140, 50),  Price = 30000, Currency = "Cash" },
	{ Id = "Wall_White",     Slot = "WallColor", Name = "Snow White",   Color = rgb(235, 235, 240), Price = 60000, Currency = "Cash" },
	{ Id = "Wall_Black",     Slot = "WallColor", Name = "Midnight",     Color = rgb(25, 25, 35),    Price = 85000, Currency = "Cash" },

	-- Wall material
	{ Id = "WallMat_Brick",  Slot = "WallMaterial", Name = "Brick",         Material = "Brick",        Price = 0 },
	{ Id = "WallMat_Wood",   Slot = "WallMaterial", Name = "Wood Planks",   Material = "WoodPlanks",   Price = 40,  Currency = "Gems" },
	{ Id = "WallMat_Cobble", Slot = "WallMaterial", Name = "Cobblestone",   Material = "Cobblestone",  Price = 40,  Currency = "Gems" },
	{ Id = "WallMat_Marble", Slot = "WallMaterial", Name = "Marble",        Material = "Marble",       Price = 120, Currency = "Gems" },
	{ Id = "WallMat_Metal",  Slot = "WallMaterial", Name = "Diamond Plate", Material = "DiamondPlate", Price = 120, Currency = "Gems" },
	{ Id = "WallMat_Ice",    Slot = "WallMaterial", Name = "Ice",           Material = "Ice",          Price = 200, Currency = "Gems" },

	-- Floor
	{ Id = "Floor_Wood",     Slot = "FloorMaterial", Name = "Wood Planks",  Material = "WoodPlanks", Color = rgb(160, 125, 90),  Price = 0 },
	{ Id = "Floor_Concrete", Slot = "FloorMaterial", Name = "Concrete",     Material = "Concrete",   Color = rgb(140, 140, 145), Price = 60, Currency = "Gems" },
	{ Id = "Floor_Grass",    Slot = "FloorMaterial", Name = "Grass",        Material = "Grass",      Color = rgb(80, 150, 80),   Price = 60, Currency = "Gems" },
	{ Id = "Floor_Tiles",    Slot = "FloorMaterial", Name = "Slate Tiles",  Material = "Slate",      Color = rgb(90, 95, 105),   Price = 100, Currency = "Gems" },
	{ Id = "Floor_Marble",   Slot = "FloorMaterial", Name = "White Marble", Material = "Marble",     Color = rgb(230, 230, 235), Price = 200, Currency = "Gems" },

	-- Trim (top of the walls and the door arch)
	{ Id = "Trim_Gold",    Slot = "TrimColor", Name = "Gold",         Color = rgb(255, 200, 60),  Price = 0 },
	{ Id = "Trim_Silver",  Slot = "TrimColor", Name = "Silver",       Color = rgb(200, 205, 215), Price = 40000, Currency = "Cash" },
	{ Id = "Trim_Ruby",    Slot = "TrimColor", Name = "Ruby",         Color = rgb(200, 30, 50),   Price = 65000, Currency = "Cash" },
	{ Id = "Trim_Emerald", Slot = "TrimColor", Name = "Emerald",      Color = rgb(40, 190, 100),  Price = 80000, Currency = "Cash" }, -- Emerald
	{ Id = "Trim_Royal",   Slot = "TrimColor", Name = "Royal Purple", Color = rgb(120, 60, 200),  Price = 100000, Currency = "Cash" },

	-- Carpet
	{ Id = "Carpet_Red",    Slot = "CarpetColor", Name = "Red",    Color = rgb(150, 30, 40),  Price = 0 },
	{ Id = "Carpet_Blue",   Slot = "CarpetColor", Name = "Navy",   Color = rgb(30, 50, 120),  Price = 12000, Currency = "Cash" },
	{ Id = "Carpet_Purple", Slot = "CarpetColor", Name = "Purple", Color = rgb(100, 40, 130), Price = 15000, Currency = "Cash" },
	{ Id = "Carpet_Black",  Slot = "CarpetColor", Name = "Black",  Color = rgb(25, 25, 30),   Price = 20000, Currency = "Cash" },
	{ Id = "Carpet_Gold",   Slot = "CarpetColor", Name = "Gold",   Color = rgb(220, 170, 50), Price = 60000, Currency = "Cash" },

	-- Corner tower lanterns
	{ Id = "Lantern_Warm",  Slot = "LanternColor", Name = "Warm",        Color = rgb(255, 200, 120), Price = 0 },
	{ Id = "Lantern_Ice",   Slot = "LanternColor", Name = "Icy Blue",    Color = rgb(120, 200, 255), Price = 12000, Currency = "Cash" },
	{ Id = "Lantern_Pink",  Slot = "LanternColor", Name = "Pink",        Color = rgb(255, 120, 200), Price = 15000, Currency = "Cash" },
	{ Id = "Lantern_Green", Slot = "LanternColor", Name = "Toxic Green", Color = rgb(120, 255, 120), Price = 20000, Currency = "Cash" },
	{ Id = "Lantern_White", Slot = "LanternColor", Name = "Pure White", Color = rgb(255,255,255), Price = 1000, Currency = "Gems" },
	{ Id = "Lantern_Black", Slot = "LanternColor", Name = "Obsidian", Color = rgb(18,16,26), Glow = rgb(156,150,188), Price = 1500, Currency = "Gems" },
	{ Id = "Lantern_Red",   Slot = "LanternColor", Name = "Blood Red",   Color = rgb(255, 50, 50),   Price = 30000, Currency = "Cash" },

	-- Stairs to the upper floors
	{ Id = "Stairs_Wood",    Slot = "StairStyle", Name = "Oak",           Material = "WoodPlanks",   Color = rgb(125, 95, 65),   Price = 0 },
	{ Id = "Stairs_DarkWood", Slot = "StairStyle", Name = "Dark Wood",    Material = "WoodPlanks",   Color = rgb(70, 45, 30),    Price = 15000, Currency = "Cash" },
	{ Id = "Stairs_Stone",   Slot = "StairStyle", Name = "Stone",         Material = "Cobblestone",  Color = rgb(130, 130, 135), Price = 30000, Currency = "Cash" },
	{ Id = "Stairs_Marble",  Slot = "StairStyle", Name = "White Marble",  Material = "Marble",       Color = rgb(230, 230, 235), Price = 80,  Currency = "Gems" },
	{ Id = "Stairs_Metal",   Slot = "StairStyle", Name = "Diamond Plate", Material = "DiamondPlate", Color = rgb(170, 175, 185), Price = 120, Currency = "Gems" },
	{ Id = "Stairs_Glow",    Slot = "StairStyle", Name = "Neon Steps",    Material = "Neon",         Color = rgb(80, 230, 255),  Price = 900000000, Currency = "Cash", Luxury = true },

	-- Corner towers
	{Id="Path_Collector",Slot="PathStyle",Name="Midnight Path",Price=40000,Currency="Gems",Material="Slate",Color=rgb(40,34,52),Collector=true},
	{Id="Lamp_Collector",Slot="LampStyle",Name="Veiled Lantern",Price=40000,Currency="Gems",Collector=true},
	{Id="Lamp_Candy",Slot="LampStyle",Name="Candy Cane Lights",Price=1,Currency="Gems",RewardOnly=true},
	{Id="Tower_Collector",Slot="TowerStyle",Name="Gilded Spires",Price=40000,Currency="Gems",Material="Metal",Color=rgb(38,33,49),Collector=true},
	{ Id = "Tower_Stone",     Slot = "TowerStyle", Name = "Grey Stone",    Material = "Cobblestone", Color = rgb(70, 70, 78),    Price = 0 },
	{ Id = "Tower_Brick",     Slot = "TowerStyle", Name = "Red Brick",     Material = "Brick",       Color = rgb(140, 60, 50),   Price = 20000, Currency = "Cash" },
	{ Id = "Tower_Sand",      Slot = "TowerStyle", Name = "Sandstone",     Material = "Sandstone",   Color = rgb(215, 190, 140), Price = 75000, Currency = "Cash" },
	{ Id = "Tower_Wood",      Slot = "TowerStyle", Name = "Log Tower",     Material = "Wood",        Color = rgb(110, 75, 45),   Price = 60,  Currency = "Gems" },
	{ Id = "Tower_Marble",    Slot = "TowerStyle", Name = "White Marble",  Material = "Marble",      Color = rgb(230, 230, 235), Price = 150, Currency = "Gems" },
	{ Id = "Tower_Obsidian",  Slot = "TowerStyle", Name = "Obsidian",      Material = "Basalt",      Color = rgb(30, 25, 40),    Price = 350, Currency = "Gems" },
	{ Id = "Tower_Crystal",   Slot = "TowerStyle", Name = "Crystal",       Material = "Glass",       Color = rgb(150, 220, 255), Price = 800, Currency = "Gems" },
	{ Id = "Tower_Gold",      Slot = "TowerStyle", Name = "Solid Gold",    Material = "Foil",        Color = rgb(235, 185, 50),  Price = 1500000000, Currency = "Cash", Luxury = true },

	-- Path from your base to the plaza
	{ Id="Lamp_Auto", Slot="LampStyle", Name="Auto • Events", Price=0 },
	{ Id="Lamp_Cage", Slot="LampStyle", Name="Iron Lantern", Price=35000, Currency="Cash" },
	{ Id="Lamp_Skull", Slot="LampStyle", Name="Glass Skull", Price=300, Currency="Gems", Event="Blood Moon" },
	{ Id="Lamp_Frost", Slot="LampStyle", Name="Ice Spires", Price=175, Currency="Gems", Event="Snowstorm" },
	{ Id="Lamp_Sun", Slot="LampStyle", Name="Sunburst", Price=200, Currency="Gems", Event="High Noon" },
	{ Id="Lamp_Storm", Slot="LampStyle", Name="Storm Cloud", Price=125, Currency="Gems", Event="Rain" },
	{ Id="Lamp_Ghost", Slot="LampStyle", Name="Little Ghost", Price=5000, Currency="Gems", Prestige=3 },
	{ Id="Path_Garden", Slot="PathStyle", Name="Garden Pavers", Material="Grass", Color=rgb(72,113,67), Price=25000, Currency="Cash" },
	{ Id="Path_Timber", Slot="PathStyle", Name="Railway Oak", Material="Wood", Color=rgb(61,41,37), Price=95000, Currency="Cash" },
	{ Id="Path_Regal", Slot="PathStyle", Name="Royal Inlay", Material="Marble", Color=rgb(240,232,218), Price=250, Currency="Gems" },
	{ Id="Path_Circuit", Slot="PathStyle", Name="Neon Circuit", Material="Basalt", Color=rgb(41,43,65), Price=375, Currency="Gems" },
	{ Id = "Path_Cobble",     Slot = "PathStyle", Name = "Cobblestone",     Material = "Cobblestone",  Color = rgb(140, 135, 125), Price = 0 },
	{ Id = "Path_Gravel",     Slot = "PathStyle", Name = "Gravel",          Material = "Pebble",       Color = rgb(150, 145, 135), Price = 15000, Currency = "Cash" },
	{ Id = "Path_Brick",      Slot = "PathStyle", Name = "Brick Road",      Material = "Brick",        Color = rgb(160, 80, 60),   Price = 50000, Currency = "Cash" },
	{ Id = "Path_Dirt",       Slot = "PathStyle", Name = "Dirt Trail",      Material = "Ground",       Color = rgb(120, 90, 60),   Price = 40,  Currency = "Gems" },
	{ Id = "Path_Boardwalk",  Slot = "PathStyle", Name = "Boardwalk",       Material = "WoodPlanks",   Color = rgb(150, 115, 80),  Price = 80,  Currency = "Gems" },
	{ Id = "Path_Marble",     Slot = "PathStyle", Name = "Marble Walk",     Material = "Marble",       Color = rgb(230, 230, 235), Price = 200, Currency = "Gems" },
	{ Id = "Path_Diamond",    Slot = "PathStyle", Name = "Diamond Plate",   Material = "DiamondPlate", Color = rgb(170, 175, 185), Price = 300, Currency = "Gems" },
	{ Id = "Path_RedCarpet",  Slot = "PathStyle", Name = "Red Carpet",      Material = "Fabric",       Color = rgb(160, 20, 30),   Price = 600, Currency = "Gems" },
	{ Id = "Path_Glow",       Slot = "PathStyle", Name = "Neon Road",       Material = "Neon",         Color = rgb(80, 230, 255),  Price = 1200000000, Currency = "Cash", Luxury = true },

	-- More walls, floors, trims (cheap / mid / expensive, plenty for Gems)
	{ Id = "Wall_Mint",        Slot = "WallColor",     Name = "Mint",          Color = rgb(150, 225, 190), Price = 10000, Currency = "Cash" },
	{ Id = "Wall_Teal",        Slot = "WallColor",     Name = "Deep Teal",     Color = rgb(30, 110, 120),  Price = 150000, Currency = "Cash" },
	{ Id = "WallMat_Sand",     Slot = "WallMaterial",  Name = "Sandstone",     Material = "Sandstone",               Price = 80,  Currency = "Gems" },
	{ Id = "WallMat_Glass",    Slot = "WallMaterial",  Name = "Crystal Glass", Material = "Glass",                   Price = 750, Currency = "Gems" },
	{ Id = "Floor_Carpet",     Slot = "FloorMaterial", Name = "Soft Carpet",   Material = "Fabric", Color = rgb(200, 190, 175), Price = 25000, Currency = "Cash" },
	{ Id = "Floor_Checker",    Slot = "FloorMaterial", Name = "Diamond Plate", Material = "DiamondPlate", Color = rgb(170, 175, 185), Price = 400, Currency = "Gems" },
	{ Id = "Floor_Gold",       Slot = "FloorMaterial", Name = "Gold Floor",    Material = "Foil", Color = rgb(235, 185, 50), Price = 1200, Currency = "Gems" },
	{ Id = "Floor_Glass",      Slot = "FloorMaterial", Name = "Glass Floor",   Material = "Glass", Color = rgb(170, 225, 245), Price = 4000, Currency = "Gems" },
	{ Id = "Trim_Bronze",      Slot = "TrimColor",     Name = "Bronze",        Color = rgb(180, 110, 60),  Price = 15000, Currency = "Cash" },
	{ Id = "Trim_Diamond",     Slot = "TrimColor",     Name = "Diamond",       Color = rgb(170, 240, 255), Material = "Glass", Price = 600, Currency = "Gems" },
	{ Id = "Lantern_Gold",     Slot = "LanternColor",  Name = "Gold Flame",    Color = rgb(255, 190, 40),  Price = 150, Currency = "Gems" },
	{ Id = "Carpet_Emerald",   Slot = "CarpetColor",   Name = "Emerald",       Color = rgb(20, 120, 60),   Price = 100, Currency = "Gems" },
	{ Id = "Stairs_Gold",      Slot = "StairStyle",    Name = "Gold Steps",    Material = "Foil", Color = rgb(235, 185, 50), Price = 500, Currency = "Gems" },
	-- Rainbow walls: the big Gems flex
	{ Id = "Wall_Rainbow",     Slot = "WallColor",     Name = "Rainbow Walls", Color = rgb(255, 120, 200), Animated = "Rainbow", Price = 3000, Currency = "Gems" },

	-- Luxury: late-game Cash items. Material = optional special material, Animated = "Rainbow" cycles colours.
	{ Id = "Trim_Neon",        Slot = "TrimColor",    Name = "Neon Glow",    Color = rgb(80, 230, 255),  Material = "Neon", Price = 750000000,  Currency = "Cash", Luxury = true },
	{ Id = "Carpet_Glow",      Slot = "CarpetColor",  Name = "Glowing Gold", Color = rgb(255, 200, 60),  Material = "Neon", Price = 1000000000, Currency = "Cash", Luxury = true },
	{ Id = "Lantern_Rainbow",  Slot = "LanternColor", Name = "Rainbow",      Color = rgb(255, 120, 200), Animated = "Rainbow", Price = 1500000000, Currency = "Cash", Luxury = true },
	{ Id = "Wall_PureGold",    Slot = "WallColor",    Name = "Pure Gold",    Color = rgb(235, 185, 50),  Price = 2000000000, Currency = "Cash", Luxury = true },
	{ Id = "Trim_Rainbow",     Slot = "TrimColor",    Name = "Rainbow",      Color = rgb(255, 120, 200), Material = "Neon", Animated = "Rainbow", Price = 5000000000, Currency = "Cash", Luxury = true },

	-- Event-only: can only be BOUGHT while that event is running. Once bought, they're yours forever.
	{ Id = "Wall_Frost",       Slot = "WallColor",     Name = "Frost",        Color = rgb(200, 230, 250), Price = 150, Currency = "Gems", Event = "Snowstorm" },
	{ Id = "WallMat_Snow",     Slot = "WallMaterial",  Name = "Packed Snow",  Material = "Snow",                  Price = 200, Currency = "Gems", Event = "Snowstorm" },
	{ Id = "Floor_FrozenIce",  Slot = "FloorMaterial", Name = "Frozen Floor", Material = "Ice", Color = rgb(180, 220, 250), Price = 250, Currency = "Gems", Event = "Snowstorm" },
	{ Id = "Lantern_Aurora",   Slot = "LanternColor",  Name = "Aurora",       Color = rgb(120, 255, 200), Price = 120, Currency = "Gems", Event = "Snowstorm" },
	{ Id = "Wall_Crimson",     Slot = "WallColor",     Name = "Crimson",      Color = rgb(110, 10, 20),   Price = 400, Currency = "Gems", Event = "Blood Moon" },
	{ Id = "Floor_BloodRock",  Slot = "FloorMaterial", Name = "Blood Rock",   Material = "CrackedLava", Color = rgb(120, 20, 20), Price = 500, Currency = "Gems", Event = "Blood Moon" },
	{ Id = "Trim_Bone",        Slot = "TrimColor",     Name = "Bone",         Color = rgb(230, 220, 195), Price = 350, Currency = "Gems", Event = "Blood Moon" },
	{ Id = "Carpet_Blood",     Slot = "CarpetColor",   Name = "Blood Carpet", Color = rgb(90, 0, 10),     Price = 300, Currency = "Gems", Event = "Blood Moon" },
	{ Id = "Path_Snow",        Slot = "PathStyle",     Name = "Snowy Path",   Material = "Snow", Color = rgb(235, 240, 250), Price = 150, Currency = "Gems", Event = "Snowstorm" },
	{ Id = "Path_Lava",        Slot = "PathStyle",     Name = "Lava Road",    Material = "CrackedLava", Color = rgb(120, 20, 20), Price = 350, Currency = "Gems", Event = "Blood Moon" },
	{ Id = "Path_Desert",      Slot = "PathStyle",     Name = "Desert Trail", Material = "Sand", Color = rgb(222, 190, 130), Price = 300, Currency = "Gems", Event = "High Noon" },
	{ Id = "Wall_Sunbaked",    Slot = "WallColor",     Name = "Sunbaked",     Color = rgb(215, 150, 90),  Price = 400, Currency = "Gems", Event = "High Noon" },
	{ Id = "Tower_Adobe",      Slot = "TowerStyle",    Name = "Adobe",        Material = "Sandstone", Color = rgb(200, 130, 80), Price = 450, Currency = "Gems", Event = "High Noon" },
	{ Id = "Lantern_Ghost",    Slot = "LanternColor",  Name = "Ghost Flame",  Color = rgb(130, 255, 120), Price = 500, Currency = "Gems" },
	{ Id = "Floor_Grave",      Slot = "FloorMaterial", Name = "Grave Dirt",   Material = "Ground", Color = rgb(70, 55, 40), Price = 400, Currency = "Gems" },

	-- Prestige-only: unlock at that prestige level, then buy with Gems
	{ Id = "Trim_Platinum",    Slot = "TrimColor",    Name = "Platinum",       Color = rgb(230, 235, 245), Price = 50,  Currency = "Gems", Prestige = 1 },
	{ Id = "Wall_RoyalVelvet", Slot = "WallColor",    Name = "Royal Velvet",   Color = rgb(110, 20, 50),   Price = 100, Currency = "Gems", Prestige = 2 },
	{ Id = "Lantern_Prestige", Slot = "LanternColor", Name = "Prestige Flame", Color = rgb(190, 90, 255),  Price = 100, Currency = "Gems", Prestige = 3 },
	{ Id = "WallMat_Foil",     Slot = "WallMaterial", Name = "Shiny Foil",     Material = "Foil",         Price = 300, Currency = "Gems", Prestige = 5 },
	{ Id = "Floor_Obsidian",   Slot = "FloorMaterial", Name = "Obsidian",      Material = "Basalt", Color = rgb(30, 25, 40), Price = 250, Currency = "Gems", Prestige = 4 },
	{ Id = "Wall_Prestige",    Slot = "WallColor",    Name = "Prestige Purple", Color = rgb(120, 60, 200),  Price = 300, Currency = "Gems", Prestige = 6 },
	{ Id = "Carpet_Royal",     Slot = "CarpetColor",  Name = "Royal Purple",   Color = rgb(90, 30, 160),   Price = 200, Currency = "Gems", Prestige = 6 },

	-- More early picks
	{ Id = "Lantern_Violet",   Slot = "LanternColor",  Name = "Violet",       Color = rgb(170, 110, 255), Price = 18000, Currency = "Cash" },
	{ Id = "Carpet_Teal",      Slot = "CarpetColor",   Name = "Teal",         Color = rgb(30, 130, 130),  Price = 25000, Currency = "Cash" },
	{ Id = "Wall_Peach",       Slot = "WallColor",     Name = "Peach",        Color = rgb(250, 190, 150), Price = 35000, Currency = "Cash" },
	{ Id = "Stairs_Brick",     Slot = "StairStyle",    Name = "Red Brick",    Material = "Brick", Color = rgb(150, 70, 55), Price = 20000, Currency = "Cash" },
	{ Id = "Path_Pebble",      Slot = "PathStyle",     Name = "Pebble Path",  Material = "Pebble", Color = rgb(170, 160, 150), Price = 30, Currency = "Gems" },
	{ Id = "Floor_Sand",       Slot = "FloorMaterial", Name = "Sandy",        Material = "Sand", Color = rgb(220, 195, 140), Price = 45, Currency = "Gems" },

	-- Ancient set (Prestige 7-8): late-game Cash
	{ Id = "Wall_TempleGold",  Slot = "WallColor",     Name = "Temple Gold",    Color = rgb(205, 165, 80),  Price = 20000000000, Currency = "Cash", Luxury = true, Prestige = 7 },
	{ Id = "Floor_Temple",     Slot = "FloorMaterial", Name = "Temple Floor",   Material = "Sandstone", Color = rgb(215, 185, 125), Price = 30000000000, Currency = "Cash", Luxury = true, Prestige = 7 },
	{ Id = "Tower_Temple",     Slot = "TowerStyle",    Name = "Temple Pillars", Material = "Sandstone", Color = rgb(220, 190, 130), Price = 40000000000, Currency = "Cash", Luxury = true, Prestige = 7 },
	{ Id = "Path_Ancient",     Slot = "PathStyle",     Name = "Ancient Road",   Material = "Slate", Color = rgb(150, 130, 95), Price = 50000000000, Currency = "Cash", Luxury = true, Prestige = 7 },
	{ Id = "Trim_Jade",        Slot = "TrimColor",     Name = "Jade",           Color = rgb(40, 170, 110),  Price = 60000000000, Currency = "Cash", Luxury = true, Prestige = 8 },
	{ Id = "Lantern_Torch",    Slot = "LanternColor",  Name = "Eternal Flame",  Color = rgb(255, 140, 40),  Price = 80000000000, Currency = "Cash", Luxury = true, Prestige = 8 },

	-- Divine set (Prestige 9-10): mega late game
	{ Id = "Wall_Heavenly",    Slot = "WallColor",     Name = "Heavenly White", Color = rgb(250, 248, 240), Price = 500000000000, Currency = "Cash", Luxury = true, Prestige = 9 },
	{ Id = "Floor_Cloud",      Slot = "FloorMaterial", Name = "Cloud Floor",    Material = "Fabric", Color = rgb(245, 248, 255), Price = 750000000000, Currency = "Cash", Luxury = true, Prestige = 9 },
	{ Id = "Stairs_Crystal",   Slot = "StairStyle",    Name = "Crystal Steps",  Material = "Glass", Color = rgb(190, 230, 255), Price = 1000000000000, Currency = "Cash", Luxury = true, Prestige = 9 },
	{ Id = "Carpet_Divine",    Slot = "CarpetColor",   Name = "Divine Light",   Color = rgb(255, 225, 130), Material = "Neon", Price = 1500000000000, Currency = "Cash", Luxury = true, Prestige = 9 },
	{ Id = "Lantern_Halo",     Slot = "LanternColor",  Name = "Halo Light",     Color = rgb(255, 240, 170), Price = 2000000000000, Currency = "Cash", Luxury = true, Prestige = 9 },
	{ Id = "Tower_Divine",     Slot = "TowerStyle",    Name = "Divine Marble",  Material = "Marble", Color = rgb(250, 248, 245), Price = 3000000000000, Currency = "Cash", Luxury = true, Prestige = 10 },
	{ Id = "Path_Gold",        Slot = "PathStyle",     Name = "Golden Road",    Material = "Foil", Color = rgb(235, 190, 60), Price = 4000000000000, Currency = "Cash", Luxury = true, Prestige = 10 },
	{ Id = "Trim_Divine",      Slot = "TrimColor",     Name = "Divine Gold",    Color = rgb(255, 215, 110), Material = "Neon", Price = 10000000000000, Currency = "Cash", Luxury = true, Prestige = 10 },
}

local DEFAULT_STYLE = {
	WallColor = "Wall_SlateBlue",
	WallMaterial = "WallMat_Brick",
	FloorMaterial = "Floor_Wood",
	TrimColor = "Trim_Gold",
	CarpetColor = "Carpet_Red",
	LanternColor = "Lantern_Warm",
	LampStyle = "Lamp_Auto",
	StairStyle = "Stairs_Wood",
	TowerStyle = "Tower_Stone",
	PathStyle = "Path_Cobble",
}

local SHOP_BY_ID = {}
for _, item in ipairs(SHOP_ITEMS) do
	SHOP_BY_ID[item.Id] = item
end

------------------------------------------------------------------
-- REDEEM CODES (typed at the Codes stall). Not case sensitive.
-- Each account can use each code once. Set Active = false to turn one off.
------------------------------------------------------------------
-- Rewards: Cash, Gems, Spins (extra spins on the Daily Spin wheel)
local CODES = {
	XMAS2026 = { Active=true, Gems=500, LuckSeconds=900 },
	WELCOME = { Cash = 200, Gems = 50, Active = true },
	MARKO = { Spins = 2, Active = true },
}

------------------------------------------------------------------
-- GROUP REWARD, VIP AND DAILY SPIN
------------------------------------------------------------------
local GROUP_ID = 70088508          -- Steal a Gem group (0 = group reward off). The Rewards button (RewardsUI) reads it too.
local GROUP_REWARD_CASH = 50       -- one-time reward for joining: 50 GEMS (name kept so nothing else breaks)
local GROUP_REWARD_CRATE = 3       -- one-time crate (3 = Rare)
local GROUP_UNBOX_BONUS = 0.03     -- 3% faster unboxing while in the group

local VIP_GAMEPASS_ID = 2120975830          -- VIP gamepass ID (0 = can't be bought yet; the Daily Spin can still award VIP)
local VIP_UNBOX_BONUS = 0.03       -- 3% faster unboxing
local VIP_GEM_MULT = 1.2           -- x1.2 Gems received from unboxing

-- More gamepasses (IDs from Creator Hub -> Monetization -> Passes; 0 = not for sale yet)
local GAMEPASSES = {
	-- GiftProductId = a Developer Product (same price) that gives this pass to another player
	{ Key = "Lucky",        Id = 2121587618, GiftProductId = 3744868367, Name = "Lucky",         Desc = "2x luck when unboxing (5x with ULTRA Lucky)" },
	{ Key = "UltraLucky",   Id = 2121102018, GiftProductId = 3744868395, Name = "ULTRA Lucky",   Desc = "3x luck when unboxing (5x with Lucky)" },
	{ Key = "MutationKing", Id = 2121629485, GiftProductId = 3744868416, Name = "Mutation King", Desc = "1.5x mutation chance" },
	{ Key = "DoubleCash",   Id = 2121725626, GiftProductId = 3744868438, Name = "Double Cash",   Desc = "2x cash from your stands" },
	{ Key = "DoubleGems", Id = 2120849228, GiftProductId = 3744858150, Name = "2x Gems", Desc = "Double Gems from gameplay, including crates, quests and prestige" },
	{ Key = "ExtraBench",   Id = 2120825668, GiftProductId = 3744868461, Name = "Extra Workbench", Desc = "An extra workbench in the middle of every floor of your base (99 R$)" },
}
local VIP_GIFT_PRODUCT_ID = 3744868338      -- Developer Product for gifting VIP (0 = gifting VIP off)

-- Lookup tables for gifting
local PASS_BY_KEY = { VIP = { Key = "VIP", Name = "VIP", GiftProductId = VIP_GIFT_PRODUCT_ID } }
for _, pass in ipairs(GAMEPASSES) do
	PASS_BY_KEY[pass.Key] = pass
end
local GIFT_PRODUCTS = {} -- [productId] = pass key
for key, pass in pairs(PASS_BY_KEY) do
	if pass.GiftProductId and pass.GiftProductId ~= 0 then
		GIFT_PRODUCTS[pass.GiftProductId] = key
	end
end
local LUCKY_MULT = 2
local ULTRA_LUCKY_MULT = 3         -- luck passes add up: both = 2 + 3 = 5x
local MUTATION_KING_MULT = 1.5
local DOUBLE_CASH_MULT = 2

-- More Developer Products (0 = hidden)
local INSTANT_UNBOX_PRODUCT_ID = 3744886844 -- finishes the crate on one workbench right away
local SNOW = {}
SNOW.InstantProducts = {[39]=INSTANT_UNBOX_PRODUCT_ID,[29]=3745038972,[19]=3745038993,[9]=3745039016}
function SNOW.InstantTier(id)
	for price,pid in pairs(SNOW.InstantProducts) do if pid==id then return price end end
end
function SNOW.InstantPrice(state)
	local left=math.max(0,state.EndsAt-os.time())
	state.Duration=state.Duration or math.max(1,left)
	local f=left/math.max(1,state.Duration)
	return f<=0.10 and 9 or f<=0.35 and 19 or f<=0.65 and 29 or 39
end
local INSTANT_UNBOX_PRICE = 39     -- only used for the prompt text
local RESPIN_PRODUCT_ID = 0        -- one extra Daily Spin
local RESPIN_PRICE = 49

local SPIN_COOLDOWN = 24 * 60 * 60 -- one free spin every 24 hours
-- Kind: Cash / Gems (Amount), Crate (Rarity), LegendaryGem, VIP. Weight = chance in %.
local SPIN_REWARDS = {
	{ Name = "$200 Cash",      Kind = "Cash", Amount = 200,  Weight = 25.9, Color = "#6be36b" },
	{ Name = "$500 Cash",      Kind = "Cash", Amount = 500,  Weight = 20,   Color = "#6be36b" },
	{ Name = "10 Gems",        Kind = "Gems", Amount = 10,   Weight = 20,   Color = "#5ab4ff" },
	{ Name = "25 Gems",        Kind = "Gems", Amount = 25,   Weight = 12,   Color = "#5ab4ff" },
	{ Name = "$1,500 Cash",    Kind = "Cash", Amount = 1500, Weight = 8,    Color = "#3fcf3f" },
	{ Name = "Uncommon Crate", Kind = "Crate", Rarity = 2,   Weight = 5,    Color = "#6ed26e" },
	{ Name = "75 Gems",        Kind = "Gems", Amount = 75,   Weight = 4,    Color = "#2f8cff" },
	{ Name = "+1 Spin",        Kind = "ExtraSpin",           Weight = 5,    Color = "#ffffff" },
	{ Name = "Legendary Gem",  Kind = "LegendaryGem",        Weight = 0.05, Color = "#ffbe28" },
	{ Name = "VIP",            Kind = "VIP",                 Weight = 0.05, Color = "#ff4fd8" },
}

-- Mutations multiply a gem's income. Chance is per gem unboxed.
-- Each mutation rolls separately, so one gem can have several (income multiplies).
-- Event mutations have Chance 0 and only appear during their event.
local MUTATIONS = {
	{ Name="Festive", Chance=0, Mult=2, Event="Christmas 2026", Limited=true },
	{ Name = "Rainbow", Chance = 0.0075, Mult = 5 },
	{ Name = "Golden",  Chance = 0.05,   Mult = 2 },
	{ Name = "Shiny",   Chance = 0.06,   Mult = 1.5 },
	{ Name = "Bloody",  Chance = 0,    Mult = 3, Event = "Blood Moon" },
	{ Name = "Frozen",  Chance = 0,    Mult = 1.2, Event = "Snowstorm" },
	{ Name = "Lucky",   Chance = 0,    Mult = 1.5 }, -- only from the Lucky Charm potion (Cash Shop)
	{ Name = "Scorched", Chance = 0,   Mult = 2, Event = "High Noon" },
	{ Name = "Wet",      Chance = 0,   Mult = 1.2, Event = "Rain" },
	{ Name = "Zombified", Chance = 0,  Mult = 6, Event = "Graveyard", Limited = true }, -- admin event only, not needed for Rare Hunter
	-- Limited = true for one-off events (e.g. Halloween 2026): those don't count for RARE HUNTER
}
-- Distinct mutations stack without a count limit.

------------------------------------------------------------------
-- BLOOD MOON EVENT
------------------------------------------------------------------
local BLOOD_TIER = 7                    -- the Blood crate's place in RARITIES
-- Events: one rolls every 1-2 hours (random), picked from the event list.
-- Right now the Blood Moon is the only event, so it's always the one.
local EVENT_FIRST = 4 * 60              -- first event 4 min after the server starts, so new players see one
local EVENT_EVERY_MIN = 60 * 60         -- then exactly every hour
local EVENT_EVERY_MAX = 60 * 60         -- (set MIN and MAX apart to make it random)
local BLOOD_MOON_DURATION = 10 * 60     -- lasts 10 minutes
local BLOOD_CRATE_EVERY = 12            -- crates drop this often during the event
local BLOOD_MAX_CRATES = 8
local BLOOD_CRATE_CHANCE = 0.2          -- 20% of crates during the event are Blood Moon Crates
local BLOODY_CHANCE_BLOOD_CRATE = 0.15  -- Bloody chance for gems from a Blood Crate (any time)
local BLOODY_CHANCE_DURING_EVENT = 0.0375 -- Bloody chance for any other crate opened during the event

-- SNOWSTORM EVENT (the beginner event, picked twice as often as the Blood Moon)
SNOW = {
	InstantProducts=SNOW.InstantProducts, InstantTier=SNOW.InstantTier, InstantPrice=SNOW.InstantPrice,
	Tier = 8,                 -- the Snow crate's place in RARITIES
	Duration = 8 * 60,
	CrateEvery = 15,          -- crates drop this often during the storm
	MaxCrates = 7,
	CrateChance = 0.15,       -- 15% of crates during the storm are Snow Crates
	FrozenFromSnowCrate = 0.2,
	FrozenDuringEvent = 0.0625,
	StandChance = 0.05,       -- per gem on a stand, every minute of the storm
	Active = false,
}
-- Server clock, midnight Dec 24 through Jan 3 inclusive in Riga (UTC+2).
SNOW.Xmas = {Tier=15, Start=1798063200, Finish=1799013600, Mode="auto",
	WorldChance=.25, ElfChance=.55, Cooldown=12*3600, UnboxChance=.01, StandChance=.0015}
function SNOW.Xmas.active(now)
	local x=SNOW.Xmas
	if x.Mode~="auto" then return x.Mode=="on" end
	now=now or os.time()
	return now>=x.Start and now<x.Finish
end
-- HIGH NOON EVENT: desert sun, High Noon Crates, Scorched (x2) and a little Golden.
-- About as good as the Blood Moon but a bit rarer (see EVENTS).
SNOW.HN = {
	Tier = 10,
	Duration = 9 * 60,
	CrateEvery = 13,
	MaxCrates = 8,
	CrateChance = 0.17,           -- 17% of crates during the event are High Noon Crates
	ScorchedFromCrate = 0.18,     -- Scorched chance for gems from a High Noon Crate
	ScorchedDuringEvent = 0.043750000000000004,  -- Scorched chance for any other crate opened during the event
	GoldenDuringEvent = 0.025,     -- small extra Golden chance on every crate opened during the event
	StandChance = 0.03125,          -- per gem on a stand, every minute: Scorched
	GoldenStandChance = 0.00625,    -- per gem on a stand, every minute: Golden (quite low)
	Active = false,
}
-- RAIN EVENT: simple and common (like the Snowstorm). Grey clouds, rain, the Wet mutation (x1.2)
-- and a very small chance of Rainbow. No crate, no title, nothing else.
SNOW.Rain = {
	Duration = 8 * 60,
	WetDuringEvent = 0.0625,        -- Wet chance on every crate opened during the rain
	StandChance = 0.0375,           -- per gem on a stand, every minute: Wet
	RainbowDuringEvent = 0.0025,   -- extra Rainbow chance on crates opened during the rain (very low)
	RainbowStandChance = 0.00125,   -- per gem on a stand, every minute: Rainbow (very low)
	Active = false,
}
-- GRAVEYARD (ADMIN ABUSE) EVENT: admin-only. Zombified (x6, doesn't count for Rare Hunter),
-- 1.5x cash, 1.5x faster unboxing, Cash Shop restocks every 45s, better Daily Spin odds.
SNOW.Grave = {
	Duration = 10 * 60,
	ZombieChance = 0.025,      -- Zombified chance on every crate opened during the event (low)
	StandChance = 0.005,      -- per gem on a stand, every minute
	CashMult = 1.5,
	UnboxSpeed = 1.5,
	RestockEvery = 45,
	SpinRareMult = 4,         -- rare wheel slices are this many times more likely
	Active = false,
}

------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------
local RED = Color3.fromRGB(220, 60, 60)
local GREEN = Color3.fromRGB(60, 220, 90)
local GOLD = Color3.fromRGB(255, 200, 60)
local PROMPT_TAG = "GemPrompt"

-- Under a million: 2,500. From a million up: 1.5M, 5.15T, 3.2Qa (signs, pads, messages)
local NUMBER_SUFFIXES = { { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" } }
local function formatNumber(n)
	for _, suffix in ipairs(NUMBER_SUFFIXES) do
		if n >= suffix[1] then
			local v = n / suffix[1]
			local text = v >= 100 and tostring(math.floor(v)) or v >= 10 and string.format("%.1f", v) or string.format("%.2f", v)
			return (text:gsub("%.?0+$", "")) .. suffix[2]
		end
	end
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

-- Like formatNumber, but keeps one decimal for small amounts ($0.5)
local function formatMoney(n)
	if n < 10 and n ~= math.floor(n) then
		return string.format("%.1f", n)
	end
	return formatNumber(n)
end

-- 0.00001 -> "0.001%"
local function formatChance(chance)
	local s = string.format("%.4f", chance * 100):gsub("0+$", ""):gsub("%.$", "")
	return s .. "%"
end

local function formatTime(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function makePart(props)
	local p = Instance.new(props.ClassName or "Part") -- ClassName = "TrussPart" for ladders
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	for key, value in pairs(props) do
		if key ~= "Parent" and key ~= "Shape" and key ~= "ClassName" then
			p[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

-- Size of all floating world text. Labels are sized in studs, so they shrink with distance.
local LABEL_SCALE = 0.85

local function addLabel(part, text, width, height, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale((width or 150) / 22 * LABEL_SCALE, (height or 45) / 22 * LABEL_SCALE)
	gui.StudsOffset = Vector3.new(0, offsetY or 2.5, 0)
	gui.MaxDistance = 80
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.Text = text
	label.Parent = gui
	return label
end

-- audience: nil = everyone (no filtering), "Owner" = base owner only, "Others" = everyone but the owner.
-- Filtered prompts are shown/hidden per player by the GemPromptFilter LocalScript,
-- using the attributes Active, Audience and OwnerId.
local function makePrompt(parent, actionText, holdDuration, audience)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.HoldDuration = holdDuration or 0.3
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	if audience then
		prompt:SetAttribute("Audience", audience)
		prompt:SetAttribute("Active", false)
		prompt:SetAttribute("OwnerId", 0)
		CollectionService:AddTag(prompt, PROMPT_TAG)
	end
	prompt.Parent = parent
	return prompt
end

local function addLight(part, color, range)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 14
	light.Brightness = 1.5
	light.Parent = part
end

-- Show or hide a part (and its floating label)
local function setShown(part, shown, visibleTransparency)
	part.Transparency = shown and (visibleTransparency or 0) or 1
	part.CanTouch = shown
	local gui = part:FindFirstChildOfClass("BillboardGui")
	if gui then
		gui.Enabled = shown
	end
end

local function getPlayerFromHit(hit)
	local character = hit:FindFirstAncestorOfClass("Model")
	if not character then
		return nil
	end
	return Players:GetPlayerFromCharacter(character)
end

-- The real numbers live in player.Stats; leaderstats only shows short text (3.2M, 1.5B)
local function getStat(player, name)
	local stats = player:FindFirstChild("Stats")
	return stats and stats:FindFirstChild(name)
end

local function getRoot(player)
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end

local function setWalkSpeed(player, speed)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = speed
	end
end

local function flash(part, color)
	local original = part.Color
	part.Color = color
	task.delay(0.4, function()
		if part.Parent then
			part.Color = original
		end
	end)
end

local cooldowns = {}
local function onCooldown(key, seconds)
	if cooldowns[key] then
		return true
	end
	cooldowns[key] = true
	task.delay(seconds, function()
		cooldowns[key] = nil
	end)
	return false
end

------------------------------------------------------------------
-- GEMS
------------------------------------------------------------------
-- Lists of normal items and secrets per crate, most common first
local REGULAR_BY_CRATE, SECRETS_BY_CRATE = {}, {}
for i = 1, #RARITIES do
	REGULAR_BY_CRATE[i] = {}
	SECRETS_BY_CRATE[i] = {}
end
for id, def in pairs(GEMS) do
	if not def.Exclusive then
		table.insert(def.Secret and SECRETS_BY_CRATE[def.Rarity] or REGULAR_BY_CRATE[def.Rarity], id)
	end
end
for i = 1, #RARITIES do
	table.sort(REGULAR_BY_CRATE[i], function(a, b) return GEMS[a].Weight > GEMS[b].Weight end)
	table.sort(SECRETS_BY_CRATE[i], function(a, b) return GEMS[a].Chance > GEMS[b].Chance end)
end

local MUTATION_MULT = {}
for _, m in ipairs(MUTATIONS) do
	MUTATION_MULT[m.Name] = m.Mult
end
-- One entry per mutation, including in older saves and queued grants.
do
	local canonical={}
	for _,m in ipairs(MUTATIONS) do canonical[m.Name:lower()]=m.Name end
	function SNOW.UniqueMutations(raw)
		if type(raw)~="string" or raw=="" then return nil end
		local seen,names={},{}
		for token in raw:gmatch("%S+") do
			local key=token:lower()
			if not seen[key] then
				seen[key]=true
				table.insert(names,canonical[key] or token)
			end
		end
		return #names>0 and table.concat(names," ") or nil
	end
	function SNOW.CleanSavedGems(data)
		local p=data.Profile or {}
		-- Before the split, the Cache definition shadowed the Secret. Only
		-- unversioned saves use AncientCoin for the stack of Collector coins.
		local legacy=not p.CoinIdsV2
		for _,group in ipairs({(data.Plot and data.Plot.StandGems) or {},p.Backpack or {},p.PendingGems or {},p.ReelBackpack or {}}) do
			for _,gem in pairs(group) do
				if type(gem)=="table" then
					if legacy and gem.Id=="AncientCoin" then gem.Id="CollectorCoin" end
					gem.Mutation=SNOW.UniqueMutations(gem.Mutation)
				end
			end
		end
		if legacy and p.Found and p.Found.AncientCoin then
			p.Found.CollectorCoin=true
			p.Found.AncientCoin=nil
		end
		p.CoinIdsV2=true
	end
end

-- Non-event tiers are in release order. Only the newest three have pity clocks.
local function rollCrateRarity()
	local draw=math.random()
	for _,tier in ipairs(SNOW.WorldPool) do
		draw-=tier.chance
		if draw<0 then return tier.id end
	end
	return 1
end

-- luck: 1 = normal. Higher luck multiplies secret chances and shifts odds toward the
-- rarer items in the crate. mutationMult multiplies mutation chances.
function SNOW.TierWeight(id,bonus)
	local t=GEMS[id].Tier
	return GEMS[id].Weight*((t=="Epic" or t=="Legendary" or t=="Exotic") and (bonus or 1) or 1)
end
local function rollGem(rarity, luck, mutationMult, extraChances, secretMult, bonus)
	luck = luck or 1
	mutationMult = mutationMult or 1
	local id
	-- Secrets first: each has its own tiny chance (secretMult: Robux Mythic packs roll 20x)
	for _, secretId in ipairs(SECRETS_BY_CRATE[rarity]) do
		if math.random() < GEMS[secretId].Chance * luck * (secretMult or 1) then
			id = secretId
			break
		end
	end
	-- Otherwise a normal item, by weight
	if not id then
		local pool = REGULAR_BY_CRATE[rarity] -- most common first
		local function weightOf(k, itemId)
			-- the rarest item gets x luck, the most common x1, the rest in between
			local step = #pool > 1 and (k - 1) / (#pool - 1) or 0
			return SNOW.TierWeight(itemId,bonus) * luck ^ step
		end
		local total = 0
		for k, itemId in ipairs(pool) do
			total += weightOf(k, itemId)
		end
		local roll = math.random() * total
		for k, itemId in ipairs(pool) do
			roll -= weightOf(k, itemId)
			if roll <= 0 then
				id = itemId
				break
			end
		end
		id = id or pool[1]
	end
	return SNOW.WithMutations(id,mutationMult,extraChances)
end
-- New players get one guaranteed Legendary-tier gem (full-screen reveal) on crate 2 to 5.
-- Callers only use this for unpaid crates, so the odds shown for bought crates stay exact.
function SNOW.StarterRare(prof,tier)
	local opened=prof.Unboxed or 0
	if prof.StarterRare or opened<1 or opened>=5 or tier>4 then return nil end
	for _,id in ipairs(REGULAR_BY_CRATE[tier]) do
		if GEMS[id].Tier=="Legendary" then
			prof.StarterRare=true
			return id
		end
	end
	return nil
end
function SNOW.WithMutations(id,mutationMult,extraChances)
	-- Each mutation rolls on its own, so a gem can get several.
	-- They're stored as one string, e.g. "Golden Bloody".
	local found = {}
	for _, m in ipairs(MUTATIONS) do
		-- event/potion chances add on top of the normal chance (e.g. High Noon Golden = 5% + 2%)
		local chance = m.Chance + ((extraChances and extraChances[m.Name]) or 0)
		if chance > 0 and math.random() < chance * mutationMult then
			table.insert(found, m.Name)
		end
	end
	return { Id = id, Mutation = SNOW.UniqueMutations(table.concat(found, " ")) }
end

local function gemIncome(gem,level)
	local def = GEMS[gem.Id]
	if not def then
		return 0
	end
	local mult = 1
	if gem.Mutation then
		local seen={}
		for name in string.gmatch(gem.Mutation, "%S+") do
			if not seen[name] then
				seen[name]=true
				mult *= MUTATION_MULT[name] or 1
			end
		end
	end
	if gem.Id=="Prestigium" then return (125+5*math.clamp((level or 4)-4,0,6))*mult end
	return def.Income * mult
end

local function gemName(gem)
	local def = GEMS[gem.Id]
	local name = def.DisplayName or gem.Id
	if gem.Mutation then
		name = gem.Mutation .. " " .. name
	end
	return name
end

-- Builds the glowing gem part (used on stands and when carried)
local function makeGemPart(gem, cframe, parent, level)
	local def = GEMS[gem.Id]
	local isRock = def.Look == "Rock"
	local size = gem.Id=="SuspiciousCrate" and 1.8 or def.Secret == "Mega" and 3.3 or def.Secret == "Ultra" and 3 or def.Secret == "Mini" and 2.2 or def.Secret and 2.7 or (def.Rarity >= 5 and 1.8 or 1.35)
	local visual = makePart({
		Name = "GemDisplay",
		Shape = isRock and Enum.PartType.Ball or Enum.PartType.Block,
		Size = Vector3.new(size, size, size),
		CFrame = isRock and cframe or cframe * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Color = def.Color,
		Material = isRock and Enum.Material.Slate or Enum.Material.Neon,
		CanCollide = false,
		Parent = parent,
	})

	-- Secrets get an aura
	if def.Secret then
		local aura = Instance.new("ParticleEmitter")
		local auraColor = def.Secret == "Mega" and MEGA_COLOR or def.Secret == "Ultra" and ULTRA_COLOR or def.Color:Lerp(Color3.new(1, 1, 1), 0.5)
		aura.Color = ColorSequence.new(auraColor)
		aura.LightEmission = 1
		aura.Rate = def.Secret == "Mega" and 40 or def.Secret == "Ultra" and 28 or def.Secret == "Mini" and 8 or 15
		aura.Lifetime = NumberRange.new(1.5)
		aura.Speed = NumberRange.new(1, 3)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Size = NumberSequence.new(0.5, 0)
		aura.Parent = visual

		-- Bigger secrets: soft light, a glowing shell and star sparkles (no sky beam)
		if def.Secret ~= "Mini" and gem.Id~="SuspiciousCrate" and parent then -- stand display only (carried gems are welded, the shell would stay behind)
			local light = Instance.new("PointLight")
			light.Color = auraColor
			light.Range = def.Secret == "Mega" and 14 or 11
			light.Brightness = 1.6
			light.Shadows = true -- stops the light leaking through walls and roofs
			light.Parent = visual

			local shell = makePart({
				Name = "SecretShell",
				Shape = Enum.PartType.Ball,
				Size = Vector3.new(size * 1.6, size * 1.6, size * 1.6),
				CFrame = cframe,
				Color = auraColor,
				Material = Enum.Material.ForceField,
				Transparency = 0.2,
				CanCollide = false,
				CanTouch = false,
				CanQuery = false,
				Parent = visual,
			})
			shell.CastShadow = false

			local stars = Instance.new("ParticleEmitter")
			stars.Texture = "rbxasset://textures/particles/sparkles_main.dds"
			stars.Color = ColorSequence.new(Color3.new(1, 1, 1), auraColor)
			stars.LightEmission = 1
			stars.Rate = def.Secret == "Mega" and 14 or 9
			stars.Lifetime = NumberRange.new(1, 1.8)
			stars.Speed = NumberRange.new(0.5, 1.5)
			stars.SpreadAngle = Vector2.new(180, 180)
			stars.RotSpeed = NumberRange.new(-120, 120)
			stars.Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.9),
				NumberSequenceKeypoint.new(1, 0),
			})
			stars.Parent = visual
		end
	end

	-- Small twinkles around the gem (kept subtle: low rate, small size)
	local function glints(color, rate, size, lightEmission)
		local p = Instance.new("ParticleEmitter")
		p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		p.Color = typeof(color) == "ColorSequence" and color or ColorSequence.new(color)
		p.LightEmission = lightEmission or 0.8
		p.Rate = rate
		p.Lifetime = NumberRange.new(0.8, 1.4)
		p.Speed = NumberRange.new(0.3, 0.8)
		p.SpreadAngle = Vector2.new(180, 180)
		p.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, size),
			NumberSequenceKeypoint.new(1, 0),
		})
		p.RotSpeed = NumberRange.new(-90, 90)
		p.Parent = visual
		return p
	end

	-- Rare gems sparkle a little on their own
	if def.Tier == "Exotic" then
		glints(Color3.fromRGB(255, 225, 130), 7, 0.6, 1) -- Exotics get a light gold shimmer
	elseif not def.Secret and not isRock then
		if def.Rarity == 9 or def.Rarity == 12 then
			glints(def.Color:Lerp(Color3.new(1, 1, 1), 0.5), 7, 0.65, 1)
		elseif def.Rarity == 6 then
			glints(def.Color:Lerp(Color3.new(1, 1, 1), 0.4), 5, 0.6)
		elseif def.Rarity == 5 then
			glints(Color3.fromRGB(255, 235, 160), 3, 0.5)
		end
	end

	local muts = gem.Mutation or ""
	if muts:find("Golden") then
		glints(Color3.fromRGB(255, 215, 80), 6, 0.55)
	end
	if muts:find("Rainbow") then
		visual:SetAttribute("Rainbow", true) -- the GemFX LocalScript cycles its colour
		glints(ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 240, 90)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(90, 210, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 100, 255)),
		}), 8, 0.6, 1)
	end
	if muts:find("Bloody") then
		local drips = Instance.new("ParticleEmitter")
		drips.Color = ColorSequence.new(Color3.fromRGB(170, 0, 15))
		drips.Rate = 6
		drips.Lifetime = NumberRange.new(0.8, 1.2)
		drips.Speed = NumberRange.new(0.3)
		drips.Acceleration = Vector3.new(0, -10, 0)
		drips.Size = NumberSequence.new(0.2, 0.08)
		drips.Parent = visual
	end
	if muts:find("Shiny") then
		glints(Color3.new(1, 1, 1), 6, 0.6, 1) -- bright white glints
	end
	if muts:find("Lucky") then
		glints(Color3.fromRGB(110, 230, 110), 5, 0.5) -- little green clover twinkles
	end
	if muts:find("Frozen") then
		local flakes = glints(Color3.fromRGB(235, 248, 255), 4, 0.4, 0.4)
		flakes.Acceleration = Vector3.new(0, -1.5, 0)
	end
	if muts:find("Scorched") then
		-- little embers drifting up
		local embers = Instance.new("ParticleEmitter")
		embers.Color = ColorSequence.new(Color3.fromRGB(255, 170, 60), Color3.fromRGB(200, 50, 10))
		embers.LightEmission = 1
		embers.Rate = 5
		embers.Lifetime = NumberRange.new(0.8, 1.4)
		embers.Speed = NumberRange.new(0.5, 1.2)
		embers.SpreadAngle = Vector2.new(40, 40)
		embers.Acceleration = Vector3.new(0, 1.5, 0)
		embers.Size = NumberSequence.new(0.18, 0)
		embers.Parent = visual
	end
	if muts:find("Wet") then
		-- little water drips
		local drips = Instance.new("ParticleEmitter")
		drips.Color = ColorSequence.new(Color3.fromRGB(140, 190, 255))
		drips.LightEmission = 0.3
		drips.Rate = 4
		drips.Lifetime = NumberRange.new(0.6, 0.9)
		drips.Speed = NumberRange.new(0.2)
		drips.Acceleration = Vector3.new(0, -12, 0)
		drips.Size = NumberSequence.new(0.15, 0.06)
		drips.Parent = visual
	end
	if muts:find("Festive") then
		local lights=Instance.new("ParticleEmitter")
		lights.Name="FestiveSparkles"
		lights.Texture="rbxasset://textures/particles/sparkles_main.dds"
		lights.Color=ColorSequence.new({
			ColorSequenceKeypoint.new(0,Color3.fromRGB(255,38,61)),
			ColorSequenceKeypoint.new(.48,Color3.fromRGB(255,55,55)),
			ColorSequenceKeypoint.new(.52,Color3.fromRGB(45,255,136)),
			ColorSequenceKeypoint.new(1,Color3.fromRGB(45,255,136))})
		lights.Rate=5
		lights.Lifetime=NumberRange.new(.8,1.3)
		lights.LightEmission=.75
		lights.Size=NumberSequence.new(.48,0)
		lights.Speed=NumberRange.new(.7,1.8)
		lights.SpreadAngle=Vector2.new(160,160)
		lights.Parent=visual
	end
	if muts:find("Zombified") then
		-- slow green mist
		local mist = Instance.new("ParticleEmitter")
		mist.Color = ColorSequence.new(Color3.fromRGB(120, 220, 90))
		mist.LightEmission = 0.4
		mist.Transparency = NumberSequence.new(0.5, 1)
		mist.Rate = 4
		mist.Lifetime = NumberRange.new(1.5, 2.2)
		mist.Speed = NumberRange.new(0.3, 0.6)
		mist.SpreadAngle = Vector2.new(180, 180)
		mist.Size = NumberSequence.new(0.6, 1.2)
		mist.Parent = visual
	end
	-- Mutations: the gem itself is tinted toward the mutation colour (you can still tell what it
	-- is) and gives off a soft glow in its strongest mutation's colour. No outline box.
	if gem.Mutation then
		local TINTS = { -- strongest first: the first one found picks the outline colour
			{ "Festive", Color3.fromRGB(38,235,134) },
			{ "Zombified", Color3.fromRGB(110, 210, 80) },
			{ "Rainbow", Color3.fromRGB(255, 120, 200) },
			{ "Bloody",  Color3.fromRGB(200, 15, 25) },
			{ "Scorched", Color3.fromRGB(230, 110, 30) },
			{ "Golden",  Color3.fromRGB(255, 200, 40) },
			{ "Lucky",   Color3.fromRGB(110, 230, 110) },
			{ "Shiny",   Color3.fromRGB(255, 255, 255) },
			{ "Frozen",  Color3.fromRGB(160, 220, 255) },
			{ "Wet",     Color3.fromRGB(90, 150, 230) },
		}
		local outline, mix, count = nil, Vector3.zero, 0
		for _, t in ipairs(TINTS) do
			if muts:find(t[1]) then
				outline = outline or t[2]
				mix += Vector3.new(t[2].R, t[2].G, t[2].B)
				count += 1
			end
		end
		if count > 0 then
			mix /= count
			visual.Color = def.Color:Lerp(Color3.new(mix.X, mix.Y, mix.Z), math.min(0.35 + 0.05 * count, 0.55))
			local glow = Instance.new("PointLight")
			glow.Name = "MutationGlow"
			glow.Color = outline
			glow.Range = 6
			glow.Brightness = 0.8
			glow.Parent = visual
		end
	end

	-- Finish: what the surface looks like. Clear crystals have a glowing core inside;
	-- rocks and ores are rough; a few have their own material.
	local FINISH = {
		Coal = "Basalt", GoldNugget = "Metal", BlackPearl = "Pearl", AbyssalPearl = "Pearl",
		Obsidian = "DarkGlass", VoidShard = "DarkGlass",
		Icicle = "Ice", GlacierShard = "Ice", FrozenHeart = "Ice", FrostQuartz = "Ice", HeartOfTheBlizzard = "Ice",
		Snowball = "Snow", MeteoriteCore = "Lava", RottenBone = "Bone", VampireFang = "Bone",
		FoolsGold = "Metal", MithrilOre = "Metal", Fossil = "Bone", BloodChalice = "Metal", BloodCrown = "Metal",
		PolarPearl = "Pearl", FrostDiamond = "Ice", WinterCrown = "Ice",
		RattlerFang = "Bone", SheriffsStar = "Metal", GoldenSpur = "Metal", OutlawsTreasure = "Metal", MiragePearl = "Pearl",
	}
	local finish = FINISH[gem.Id] or (isRock and "Rough" or "Crystal")
	local function core(transparency)
		local c = makePart({ Name = "GemCore", Shape = visual.Shape, Size = visual.Size * 0.55, CFrame = visual.CFrame,
			Color = visual.Color, Material = Enum.Material.Neon, CanCollide = false, CanTouch = false, CanQuery = false,
			CastShadow = false, Massless = true, Transparency = transparency or 0, Parent = visual })
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = visual
		weld.Part1 = c
		weld.Parent = c
		c.Anchored = false
		return c
	end
	if finish == "Crystal" then
		visual.Material = Enum.Material.Glass
		visual.Transparency = 0.3
		visual.Reflectance = 0.2
		core()
	elseif finish == "Ice" then
		visual.Material = Enum.Material.Ice
		visual.Transparency = 0.25
		core(0.35)
	elseif finish == "DarkGlass" then
		visual.Material = Enum.Material.Glass
		visual.Reflectance = 0.45
		visual.Transparency = 0.1
		core(0.6)
	elseif finish == "Pearl" then
		visual.Shape = Enum.PartType.Ball
		visual.Material = Enum.Material.SmoothPlastic
		visual.Reflectance = 0.35
	elseif finish == "Metal" then
		visual.Material = Enum.Material.Foil
		visual.Reflectance = 0.1
	elseif finish == "Basalt" then
		visual.Material = Enum.Material.Basalt
	elseif finish == "Snow" then
		visual.Material = Enum.Material.Snow
	elseif finish == "Lava" then
		visual.Material = Enum.Material.CrackedLava
	elseif finish == "Bone" then
		visual.Material = Enum.Material.SmoothPlastic
	end
	-- Gems with a built model (GemModels) swap the plain shape for it
	require(script.Parent.GemModels).Apply(visual, gem.Id)
	if muts~="" then
		local frozen=muts:find("Frozen",1,true)
		local golden=muts:find("Golden",1,true)
		for _,piece in ipairs(visual:GetChildren()) do
			if piece:IsA("BasePart") and piece:GetAttribute("Tint") then
				if golden then piece.Color=piece.Color:Lerp(Color3.fromRGB(255,215,73),.23) end
				if frozen then
					piece.Color=piece.Color:Lerp(Color3.fromRGB(163,228,255),.28)
					piece.Transparency=1-(1-piece.Transparency)*.84
				end
			end
		end
	end

	-- Only real gems and secrets glow; dirt and ores stay dull
	if not isRock or def.Secret then
		addLight(visual, def.Secret == "Mega" and MEGA_COLOR or def.Secret == "Ultra" and ULTRA_COLOR or def.Color, def.Secret and 16 or 8)
	end

	-- Label: name on top, mutations underneath in small coloured text, then income
	local baseName = (gem.Fav and "★ " or "") .. (def.DisplayName or gem.Id)
	local income = "$" .. formatMoney(gemIncome(gem,level)) .. "/s"
	local mutationText = nil
	if gem.Mutation then
		local MUTATION_COLORS = {
			Golden = "#FFC83C", Shiny = "#F4FBFF", Bloody = "#E0202C",
			Frozen = "#9FDCFF", Lucky = "#72E872", Scorched = "#FF8C2A", Zombified = "#7CDC5A", Wet = "#5A96E6", Festive = "#4BFFA4",
		}
		local parts = {}
		for _, name in ipairs(gem.Mutation:split(" ")) do
			if name == "Rainbow" then
				local letters = {}
				for i = 1, #name do
					local c = Color3.fromHSV((i - 1) / #name, 0.75, 1)
					table.insert(letters, '<font color="#' .. c:ToHex() .. '">' .. name:sub(i, i) .. "</font>")
				end
				table.insert(parts, table.concat(letters))
			else
				table.insert(parts, '<font color="' .. (MUTATION_COLORS[name] or "#FFFFFF") .. '">' .. name .. "</font>")
			end
		end
		mutationText = "<b>" .. table.concat(parts, ' <font color="#8C8C96">•</font> ') .. "</b>"
	end

	local header = gem.Id=="Prestigium" and "PRESTIGE" or def.Secret and (def.Secret == "Mega" and "MEGA SECRET" or def.Secret == "Ultra" and "ULTRA SECRET" or def.Secret == "Mini" and "MINI SECRET" or "SECRET")
		or (def.Tier == "Exotic" and "EXOTIC") or nil
	local nameColor = def.Secret and (def.Secret == "Mega" and MEGA_COLOR or def.Secret == "Ultra" and ULTRA_COLOR or def.Secret == "Mini" and Color3.fromRGB(255, 215, 120) or SECRET_COLOR)
		or def.Color
	-- the name uses the gem's own colour; very dark gems get lightened so the text stays readable
	local brightness = nameColor.R * 0.3 + nameColor.G * 0.59 + nameColor.B * 0.11
	if brightness < 0.35 then
		nameColor = nameColor:Lerp(Color3.new(1, 1, 1), 0.45 - brightness)
	end
	local label = addLabel(visual, header and (header .. "\n" .. baseName) or baseName, 200, mutationText and 74 or 52, def.Secret and 3.4 or 3)
	label.TextColor3 = nameColor
	local gui = label.Parent
	-- Gems that naturally shimmer get a gradient name instead of one flat colour
	local NAME_GRADIENTS = {
		Amethyst        = { rgb(170, 90, 255), rgb(230, 170, 255) },
		Diamond         = { rgb(200, 240, 255), rgb(255, 255, 255), rgb(170, 220, 255) },
		Opal            = { rgb(255, 170, 210), rgb(170, 230, 255), rgb(200, 255, 200), rgb(255, 230, 170) },
		BlackPearl      = { rgb(90, 80, 110), rgb(200, 190, 230), rgb(90, 80, 110) },
		GoldNugget      = { rgb(255, 190, 40), rgb(255, 240, 150) },
		StarfireCrystal = { rgb(255, 120, 40), rgb(255, 220, 80), rgb(255, 120, 40) },
		FrozenHeart     = { rgb(255, 255, 255), rgb(130, 210, 255) },
		AbyssalPearl    = { rgb(40, 80, 200), rgb(60, 220, 220) },
		CrimsonHeart    = { rgb(255, 60, 70), rgb(140, 0, 20) },
		Moonshard       = { rgb(255, 150, 160), rgb(255, 240, 240) },
		GlacierShard    = { rgb(110, 180, 255), rgb(230, 245, 255) },
		Moonstone       = { rgb(190, 205, 255), rgb(255, 255, 255), rgb(190, 205, 255) },
		Sunstone        = { rgb(255, 130, 30), rgb(255, 230, 120) },
		CometShard      = { rgb(80, 170, 255), rgb(230, 250, 255) },
		NebulaOpal      = { rgb(120, 80, 255), rgb(255, 110, 210), rgb(90, 200, 255) },
		Stardust        = { rgb(255, 230, 250), rgb(200, 190, 255), rgb(255, 255, 255) },
		StarlightCrystal = { rgb(255, 240, 150), rgb(255, 255, 255) },
		GalaxyHeart     = { rgb(255, 90, 200), rgb(140, 90, 255), rgb(80, 200, 255) },
		FoolsGold       = { rgb(215, 180, 70), rgb(255, 240, 170) },
		MithrilOre      = { rgb(190, 205, 215), rgb(120, 230, 255) },
		Alexandrite     = { rgb(60, 200, 130), rgb(170, 60, 160) },
		StarSapphire    = { rgb(40, 80, 230), rgb(230, 240, 255), rgb(40, 80, 230) },
		PinkStarDiamond = { rgb(255, 120, 190), rgb(255, 255, 255) },
		ThunderCrystal  = { rgb(255, 230, 60), rgb(255, 255, 220) },
		TimeCrystal     = { rgb(90, 255, 220), rgb(255, 255, 255) },
		PhilosophersStone = { rgb(230, 20, 40), rgb(255, 200, 60) },
		BloodCrown      = { rgb(220, 20, 40), rgb(90, 0, 15) },
		WinterCrown     = { rgb(255, 255, 255), rgb(130, 200, 255) },
		AuroraCrystal   = { rgb(90, 255, 170), rgb(110, 180, 255), rgb(200, 120, 255) },
	}
	local stops = not def.Secret and NAME_GRADIENTS[gem.Id]
	if stops then
		local points = {}
		for i, c in ipairs(stops) do
			table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#stops - 1), c))
		end
		label.TextColor3 = Color3.new(1, 1, 1)
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(points)
		gradient.Parent = label
	end
	-- split the billboard into rows
	local nameShare = mutationText and 0.5 or 0.62
	label.Size = UDim2.fromScale(1, nameShare)
	local y = nameShare
	if mutationText then
		local m = Instance.new("TextLabel")
		m.Position = UDim2.fromScale(0, y)
		m.Size = UDim2.fromScale(1, 0.2)
		m.BackgroundTransparency = 1
		m.RichText = true
		m.Text = mutationText
		m.Font = Enum.Font.GothamBlack
		m.TextScaled = true
		m.TextStrokeTransparency = 0.25
		m.TextColor3 = Color3.new(1, 1, 1)
		m.Parent = gui
		y += 0.2
	end
	local inc = Instance.new("TextLabel")
	inc.Position = UDim2.fromScale(0, y)
	inc.Size = UDim2.fromScale(1, 1 - y)
	inc.BackgroundTransparency = 1
	inc.Text = income
	inc.Font = Enum.Font.GothamBold
	inc.TextScaled = true
	inc.TextStrokeTransparency = 0.3
	inc.TextColor3 = Color3.fromRGB(150, 235, 150)
	inc.Parent = gui
	return visual
end

-- Makes a plain block look like a wooden crate: a dark frame on the edges and an X brace
-- on every side. Event crates get glowing trim and particles; Legendary/Mythic sparkle.
local function decorateCrate(crate, rarity)
	local r = RARITIES[rarity]
	local TRIM = {
		[5] = Color3.fromRGB(255, 200, 60),  -- Legendary: gold
		[6] = Color3.fromRGB(255, 90, 160),  -- Mythic: pink
		[7] = Color3.fromRGB(255, 40, 40),   -- Blood
		[8] = Color3.fromRGB(170, 230, 255), -- Snow
		[9] = Color3.fromRGB(150, 200, 255), -- Celestial
	}
	local trim = TRIM[rarity] or r.Color:Lerp(Color3.new(0, 0, 0), 0.55)
	local glowingTrim = TRIM[rarity] ~= nil
	if rarity == 7 then
		crate.Color = Color3.fromRGB(110, 20, 25)
	elseif rarity == 8 then
		crate.Color = Color3.fromRGB(205, 225, 240)
	elseif rarity == 9 then
		crate.Color = Color3.fromRGB(35, 30, 80)
	end
	crate.Material = Enum.Material.WoodPlanks

	-- Frame + X brace drawn ON each face (an outline box used to drift off the edges)
	for _, face in ipairs(Enum.NormalId:GetEnumItems()) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 24
		gui.LightInfluence = glowingTrim and 0.2 or 1
		gui.MaxDistance = 70
		gui.Parent = crate
		local border = Instance.new("Frame")
		border.Size = UDim2.fromScale(1, 1)
		border.BackgroundTransparency = 1
		border.Parent = gui
		-- four edge planks, inside the face
		for _, edge in ipairs({
			{ UDim2.new(1, 0, 0, 8), UDim2.fromScale(0, 0) }, { UDim2.new(1, 0, 0, 8), UDim2.new(0, 0, 1, -8) },
			{ UDim2.new(0, 8, 1, 0), UDim2.fromScale(0, 0) }, { UDim2.new(0, 8, 1, 0), UDim2.new(1, -8, 0, 0) },
		}) do
			local plank = Instance.new("Frame")
			plank.Size = edge[1]
			plank.Position = edge[2]
			plank.BorderSizePixel = 0
			plank.BackgroundColor3 = trim
			plank.ZIndex = 2
			plank.Parent = border
		end
		for _, angle in ipairs({ 45, -45 }) do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = UDim2.new(1.35, 0, 0, 7)
			bar.Rotation = angle
			bar.BorderSizePixel = 0
			bar.BackgroundColor3 = trim
			bar.Parent = border
		end
		border.ClipsDescendants = true
	end

	-- effects
	local function particles(color, speed, accel, rate, size)
		local p = Instance.new("ParticleEmitter")
		p.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		p.Color = ColorSequence.new(color)
		p.LightEmission = 0.8
		p.Rate = rate
		p.Lifetime = NumberRange.new(1, 1.6)
		p.Speed = NumberRange.new(speed * 0.5, speed)
		p.SpreadAngle = Vector2.new(180, 180)
		p.Acceleration = accel
		p.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0) })
		p.Parent = crate
	end
	if rarity == 7 then
		particles(Color3.fromRGB(255, 50, 40), 1.5, Vector3.new(0, 3, 0), 10, 0.45) -- rising embers
	elseif rarity == 8 then
		particles(Color3.fromRGB(240, 250, 255), 1, Vector3.new(0, -2, 0), 10, 0.45) -- snowflakes
	elseif rarity == 9 then
		particles(Color3.fromRGB(190, 215, 255), 1, Vector3.new(0, 1, 0), 9, 0.55) -- drifting stars
	elseif rarity == 6 then
		particles(Color3.fromRGB(255, 150, 200), 0.8, Vector3.zero, 5, 0.5)
	elseif rarity == 5 then
		particles(Color3.fromRGB(255, 225, 120), 0.8, Vector3.zero, 3, 0.45)
	end
	if r.Glow then
		addLight(crate, trim, 12)
	end
end

function SNOW.CrateName(r)
	return (r.Merchant or r.FullName) and r.Name or r.Name.." Crate"
end
local function makeCratePart(rarity, parent)
	local r = RARITIES[rarity]
	local crate = makePart({
		Name = "Crate",
		Size = Vector3.new(3, 3, 3),
		Color = r.Color,
		Material = Enum.Material.WoodPlanks,
		Parent = parent,
	})
	local label = addLabel(crate, SNOW.CrateName(r), 150, 35, 3)
	label.TextColor3 = r.Color
	decorateCrate(crate, rarity)
	require(script.Parent.GemModels).ApplyCrate(crate, r) -- part-built crate model (keeps this box for pickup, carrying and the label)
	return crate
end

------------------------------------------------------------------
-- BUILD THE ISLAND
------------------------------------------------------------------
for _, name in ipairs({ "Baseplate", "SpawnLocation", "GemTycoon" }) do
	local old = workspace:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

local world = Instance.new("Folder")
world.Name = "GemTycoon"
world.Parent = workspace

makePart({
	Name = "Island",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(4, ISLAND_SIZE, ISLAND_SIZE),
	CFrame = CFrame.new(0, -2, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(75, 150, 80),
	Material = Enum.Material.Grass,
	Parent = world,
})

-- Invisible spawn point (players are moved to their own base right after spawning)
local spawnPad = Instance.new("SpawnLocation")
spawnPad.Anchored = true
spawnPad.Size = Vector3.new(12, 1, 12)
spawnPad.Position = Vector3.new(0, 0.5, 0)
spawnPad.Transparency = 1
spawnPad.CanCollide = false
spawnPad.CanQuery = false
spawnPad.Duration = 0 -- no spawn force field bubble
spawnPad.Parent = world
for _, d in ipairs(spawnPad:GetChildren()) do
	if d:IsA("Decal") then d:Destroy() end
end

makePart({
	Name = "Plaza",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.4, 44, 44),
	CFrame = CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(150, 150, 155),
	Material = Enum.Material.Slate,
	Parent = world,
})

require(script.Parent.GemModels).Landscape(world)
-- Decorations: trees, bushes, flowers and rocks between the paths.
-- Leaves can't be touched or bumped into, and falling crates pass through trunks,
-- so nothing ever gets stuck in a tree.
do
	local Physics = game:GetService("PhysicsService")
	for _, group in ipairs({ "Crates", "TreeTrunk" }) do
		if not Physics:IsCollisionGroupRegistered(group) then
			Physics:RegisterCollisionGroup(group)
		end
	end
	Physics:CollisionGroupSetCollidable("Crates", "TreeTrunk", false)

	local decor = Instance.new("Model")
	decor.Name = "Decorations"
	decor.Parent = world
	local rng = Random.new(42) -- same layout every server
	local LEAF_COLORS = { Color3.fromRGB(60, 140, 60), Color3.fromRGB(80, 160, 70), Color3.fromRGB(50, 120, 55) }
	local FLOWER_COLORS = { Color3.fromRGB(255, 120, 160), Color3.fromRGB(255, 220, 90), Color3.fromRGB(170, 130, 255), Color3.fromRGB(255, 255, 255) }

	local function noTouch(part)
		part.CanCollide = false
		part.CanTouch = false
		part.CanQuery = false
		return part
	end

	local function tree(pos, scale)
		local h = 9 * scale
		local trunk = makePart({ Name = "Trunk", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, 2 * scale, 2 * scale),
			CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color = Color3.fromRGB(105, 70, 45), Material = Enum.Material.Wood, Parent = decor })
		trunk.CollisionGroup = "TreeTrunk"
		for k = 1, 3 do
			local size = (7 + rng:NextNumber(0, 3)) * scale
			local offset = Vector3.new(rng:NextNumber(-2, 2) * scale, h + (k - 1) * 1.8 * scale, rng:NextNumber(-2, 2) * scale)
			noTouch(makePart({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.new(size, size, size),
				CFrame = CFrame.new(pos + offset), Color = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)],
				Material = Enum.Material.Grass, CastShadow = true, Parent = decor }))
		end
	end

	local function bush(pos)
		local s = rng:NextNumber(2.5, 4)
		local center = pos + Vector3.new(0, s * 0.35, 0)
		noTouch(makePart({ Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s, s),
			CFrame = CFrame.new(center), Color = LEAF_COLORS[rng:NextInteger(1, #LEAF_COLORS)],
			Material = Enum.Material.Grass, Parent = decor }))
		-- Spread blossoms around the crown and sink each center slightly into the surface.
		local rotation = 0
		for i = 1, 3 do
			local jitter = rng:NextNumber(-0.2, 0.2)
			if i == 1 then rotation = jitter * 5 * math.pi end
			local theta = rotation + (i - 1) * 2 * math.pi / 3 + jitter
			local y = rng:NextNumber(0.52, 0.84)
			local r = math.sqrt(1 - y * y)
			local normal = Vector3.new(math.cos(theta) * r, y, math.sin(theta) * r)
			noTouch(makePart({ Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.new(0.6, 0.6, 0.6),
				CFrame = CFrame.new(center + normal * (s * 0.5 - 0.06)),
				Color = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)], Material = Enum.Material.SmoothPlastic,
				CastShadow = false, Parent = decor }))
		end
	end

	local function flowers(pos)
		for _ = 1, 6 do
			local p = pos + Vector3.new(rng:NextNumber(-3, 3), 0.4, rng:NextNumber(-3, 3))
			noTouch(makePart({ Name = "Flower", Size = Vector3.new(0.7, 0.7, 0.7), CFrame = CFrame.new(p),
				Color = FLOWER_COLORS[rng:NextInteger(1, #FLOWER_COLORS)], Material = Enum.Material.SmoothPlastic,
				CastShadow = false, Parent = decor }))
		end
	end

	local function rock(pos)
		local s = rng:NextNumber(1.5, 3)
		makePart({ Name = "Rock", Shape = Enum.PartType.Ball, Size = Vector3.new(s * 1.4, s, s * 1.2),
			CFrame = CFrame.new(pos + Vector3.new(0, s * 0.3, 0)) * CFrame.Angles(0, rng:NextNumber(0, 6), 0),
			Color = Color3.fromRGB(120, 120, 125), Material = Enum.Material.Slate, Parent = decor })
	end

	local function at(angleDeg, radius)
		local a = math.rad(angleDeg)
		return Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius)
	end

	-- Paths run out from the plaza at 0, 60, 120... degrees, so decorations sit in the gaps (30, 90, 150...)
	for k = 0, 5 do
		local mid = 30 + k * 60
		tree(at(mid - 12, 62), 1)
		tree(at(mid + 13, 78), 1.15)
		tree(at(mid - 6, 105), 1.3)
		tree(at(mid + 10, 125), 1.1)
		tree(at(mid, 205), 1.6) -- big ones between the bases
		tree(at(mid - 9, 228), 1.4)
		bush(at(mid + 18, 48))
		bush(at(mid - 20, 90))
		bush(at(mid + 4, 140))
		flowers(at(mid + 2, 70))
		flowers(at(mid - 15, 118))
		rock(at(mid + 20, 98))
		rock(at(mid - 4, 160))
	end

	-- EVENT DECORATIONS: the plaza changes while an event runs, and goes back after.
	-- Called from the event start/end code as SNOW.Decor.Snow(true/false) and SNOW.Decor.Blood(true/false).
	local plaza = world:FindFirstChild("Plaza")
	local saved = {} -- [part] = { Color, Material, Transparency }
	local eventFolder = nil
	local function remember(part)
		if not saved[part] then
			saved[part] = { part.Color, part.Material, part.Transparency }
		end
	end
	local function restoreAll()
		for part, s in pairs(saved) do
			if part.Parent then
				part.Color, part.Material, part.Transparency = s[1], s[2], s[3]
				if s[4] ~= nil then part.CanCollide = s[4] end
			end
		end
		saved = {}
		if SNOW.Xmas.paint then SNOW.Xmas.paint() end
		if eventFolder then
			eventFolder:Destroy()
			eventFolder = nil
		end
	end
	local function newFolder(name)
		restoreAll()
		eventFolder = Instance.new("Model")
		eventFolder.Name = name
		eventFolder.Parent = world
		return eventFolder
	end
	local function prop(props)
		props.Parent = eventFolder
		props.CastShadow = props.CastShadow or false
		return noTouch(makePart(props))
	end

	local function snowDecor(on)
		if not on then restoreAll() return end
		newFolder("SnowstormDecor")
		local erng = Random.new(7)
		for _, p in ipairs(decor:GetChildren()) do
			if p.Name == "Leaves" then
				-- a snow cap on the top of each leaf ball
				prop({ Name = "SnowCap", Shape = Enum.PartType.Ball, Size = Vector3.new(p.Size.X * 1.04, p.Size.Y * 0.5, p.Size.Z * 1.04),
					CFrame = p.CFrame + Vector3.new(0, p.Size.Y * 0.3, 0), Color = Color3.fromRGB(245, 250, 255), Material = Enum.Material.Snow })
			elseif p.Name == "Bush" then
				remember(p)
				p.Color = p.Color:Lerp(Color3.fromRGB(235, 245, 255), 0.6)
				p.Material = Enum.Material.Snow
			elseif p.Name == "Flower" then
				remember(p)
				p.Transparency = 1
			elseif p.Name == "Rock" then
				prop({ Name = "RockSnow", Shape = Enum.PartType.Ball, Size = p.Size * Vector3.new(1.02, 0.45, 1.02),
					CFrame = p.CFrame + Vector3.new(0, p.Size.Y * 0.28, 0), Color = Color3.fromRGB(245, 250, 255), Material = Enum.Material.Snow })
			end
		end
		-- snow patches on the grass between the paths
		for k = 0, 5 do
			for _, r in ipairs({ 60, 95, 135, 185 }) do
				local size = erng:NextNumber(10, 20)
				local pos = at(30 + k * 60 + erng:NextNumber(-14, 14), r)
				prop({ Name = "SnowPatch", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, size, size * erng:NextNumber(0.7, 1)),
					CFrame = CFrame.new(pos + Vector3.new(0, 0.05, 0)) * CFrame.Angles(0, erng:NextNumber(0, 6), math.rad(90)),
					Color = Color3.fromRGB(240, 246, 255), Material = Enum.Material.Snow })
			end
		end
		-- icy plaza floor
		if plaza then
			remember(plaza)
			plaza.Color = Color3.fromRGB(190, 220, 240)
			plaza.Material = Enum.Material.Ice
		end
		-- a few snowmen
		for _, spot in ipairs({ { 30, 52 }, { 150, 58 }, { 270, 52 }, { 90, 112 }, { 210, 112 }, { 330, 112 } }) do
			local base = at(spot[1] + 10, spot[2])
			local face = CFrame.lookAt(base, Vector3.new(0, 0, 0))
			for i, s in ipairs({ 3.2, 2.4, 1.7 }) do
				local y = ({ 1.5, 4, 6 })[i]
				prop({ Name = "Snowman", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s, s), CFrame = face + Vector3.new(0, y, 0),
					Color = Color3.fromRGB(248, 250, 255), Material = Enum.Material.Snow, CastShadow = true })
			end
			prop({ Name = "Carrot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.25, 0.25),
				CFrame = face * CFrame.new(0, 6, -1) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(255, 140, 40), Material = Enum.Material.SmoothPlastic })
			for _, x in ipairs({ -0.35, 0.35 }) do
				prop({ Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.25, 0.25, 0.25),
					CFrame = face * CFrame.new(x, 6.35, -0.8), Color = Color3.fromRGB(20, 20, 25), Material = Enum.Material.SmoothPlastic })
			end
		end
	end

	local function bloodDecor(on)
		if not on then restoreAll() return end
		newFolder("BloodMoonDecor")
		local erng = Random.new(13)
		for _, p in ipairs(decor:GetChildren()) do
			if p.Name == "Leaves" then
				remember(p)
				p.Color = p.Color:Lerp(Color3.fromRGB(80, 8, 14), 0.75)
			elseif p.Name == "Bush" then
				remember(p)
				p.Color = p.Color:Lerp(Color3.fromRGB(40, 20, 20), 0.6)
			elseif p.Name == "Flower" then
				remember(p)
				p.Color = Color3.fromRGB(150, 0, 15)
			end
		end
		if plaza then
			remember(plaza)
			plaza.Color = Color3.fromRGB(90, 70, 72)
		end
		-- gravestones and candles between the paths
		for k = 0, 5 do
			for _, r in ipairs({ 70, 100, 130 }) do
				local pos = at(30 + k * 60 + erng:NextNumber(-12, 12), r)
				local face = CFrame.lookAt(pos, Vector3.new(0, 0, 0)) * CFrame.Angles(math.rad(erng:NextNumber(-8, 8)), 0, math.rad(erng:NextNumber(-6, 6)))
				prop({ Name = "Gravestone", Size = Vector3.new(2.2, 3, 0.6), CFrame = face + Vector3.new(0, 1.3, 0),
					Color = Color3.fromRGB(95, 95, 100), Material = Enum.Material.Slate, CastShadow = true })
				prop({ Name = "GravestoneTop", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 2.2, 2.2),
					CFrame = face * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(95, 95, 100), Material = Enum.Material.Slate })
				-- a candle in front of it
				local candlePos = (face * CFrame.new(erng:NextNumber(-0.8, 0.8), 0, -1.2)).Position
				prop({ Name = "Candle", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, 0.35, 0.35),
					CFrame = CFrame.new(candlePos + Vector3.new(0, 0.4, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(235, 225, 200), Material = Enum.Material.SmoothPlastic })
				prop({ Name = "Flame", Shape = Enum.PartType.Ball, Size = Vector3.new(0.3, 0.45, 0.3),
					CFrame = CFrame.new(candlePos + Vector3.new(0, 1, 0)), Color = Color3.fromRGB(255, 120, 40), Material = Enum.Material.Neon })
			end
		end
	end

	local island = world:FindFirstChild("Island")

	-- HIGH NOON: sand everywhere, cacti, dead bushes, bare trees, tumbleweeds
	local function highNoonDecor(on)
		if not on then restoreAll() return end
		newFolder("HighNoonDecor")
		local erng = Random.new(21)
		if island then
			remember(island)
			island.Color = Color3.fromRGB(222, 190, 130)
			island.Material = Enum.Material.Sand
		end
		if plaza then
			remember(plaza)
			plaza.Color = Color3.fromRGB(200, 165, 115)
			plaza.Material = Enum.Material.Sandstone
		end
		for _, p in ipairs(decor:GetChildren()) do
			if p.Name == "Leaves" or p.Name == "Flower" or p.Name == "Trunk" then
				-- trees are gone for the event (a trunk with no leaves looked odd); cacti take their place
				remember(p)
				p.Transparency = 1
				if p.Name == "Trunk" then
					saved[p][4] = p.CanCollide
					p.CanCollide = false
				end
			elseif p.Name == "Bush" then
				remember(p)
				p.Color = Color3.fromRGB(140, 105, 60) -- dead bush
				p.Material = Enum.Material.Wood
			end
		end
		local CACTUS = Color3.fromRGB(75, 135, 65)
		local function cactus(pos, h)
			local r = 1.6
			prop({ Name = "Cactus", Shape = Enum.PartType.Cylinder, Size = Vector3.new(h, r, r),
				CFrame = CFrame.new(pos + Vector3.new(0, h / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), Color = CACTUS, Material = Enum.Material.Grass, CastShadow = true })
			prop({ Name = "CactusTop", Shape = Enum.PartType.Ball, Size = Vector3.new(r, r, r), CFrame = CFrame.new(pos + Vector3.new(0, h, 0)),
				Color = CACTUS, Material = Enum.Material.Grass })
			-- two arms
			for _, side in ipairs({ -1, 1 }) do
				local armY = h * erng:NextNumber(0.4, 0.6)
				local armH = h * 0.35
				local yaw = CFrame.Angles(0, erng:NextNumber(0, 0.6), 0)
				local base = CFrame.new(pos) * yaw
				prop({ Name = "CactusArm", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.6, 1, 1),
					CFrame = base * CFrame.new(side * 1.3, armY, 0), Color = CACTUS, Material = Enum.Material.Grass })
				prop({ Name = "CactusArm", Shape = Enum.PartType.Cylinder, Size = Vector3.new(armH, 1, 1),
					CFrame = base * CFrame.new(side * 2, armY + armH / 2, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = CACTUS, Material = Enum.Material.Grass })
				prop({ Name = "CactusArmTop", Shape = Enum.PartType.Ball, Size = Vector3.new(1, 1, 1),
					CFrame = base * CFrame.new(side * 2, armY + armH, 0), Color = CACTUS, Material = Enum.Material.Grass })
			end
		end
		for k = 0, 5 do
			for _, r in ipairs({ 58, 92, 128, 170 }) do
				cactus(at(30 + k * 60 + erng:NextNumber(-14, 14), r), erng:NextNumber(5, 9))
			end
			-- tumbleweeds and sun-bleached rocks
			for _ = 1, 2 do
				local s = erng:NextNumber(1.8, 2.8)
				prop({ Name = "Tumbleweed", Shape = Enum.PartType.Ball, Size = Vector3.new(s, s, s),
					CFrame = CFrame.new(at(30 + k * 60 + erng:NextNumber(-20, 20), erng:NextNumber(50, 190)) + Vector3.new(0, s / 2, 0)),
					Color = Color3.fromRGB(165, 125, 75), Material = Enum.Material.Grass, Transparency = 0.15 })
			end
			local bone = at(30 + k * 60 + erng:NextNumber(-10, 10), erng:NextNumber(70, 150))
			prop({ Name = "Skull", Size = Vector3.new(1.6, 1.2, 2), CFrame = CFrame.new(bone + Vector3.new(0, 0.6, 0)) * CFrame.Angles(0, erng:NextNumber(0, 6), 0),
				Color = Color3.fromRGB(235, 225, 205), Material = Enum.Material.SmoothPlastic })
		end
	end

	-- GRAVEYARD: dead grass, rotten trees, graves and zombies
	local function graveDecor(on)
		if not on then restoreAll() return end
		newFolder("GraveyardDecor")
		local erng = Random.new(66)
		if island then
			remember(island)
			island.Color = Color3.fromRGB(60, 75, 50)
		end
		if plaza then
			remember(plaza)
			plaza.Color = Color3.fromRGB(75, 75, 80)
		end
		for _, p in ipairs(decor:GetChildren()) do
			if p.Name == "Leaves" then
				remember(p)
				p.Color = p.Color:Lerp(Color3.fromRGB(70, 55, 35), 0.8) -- rotten
				p.Transparency = 0.35
			elseif p.Name == "Trunk" then
				remember(p)
				p.Color = Color3.fromRGB(55, 45, 35)
			elseif p.Name == "Bush" then
				remember(p)
				p.Color = Color3.fromRGB(55, 60, 40)
			elseif p.Name == "Flower" then
				remember(p)
				p.Transparency = 1
			end
		end
		local STONE = Color3.fromRGB(110, 110, 115)
		for k = 0, 5 do
			for _, r in ipairs({ 60, 82, 104, 126, 150, 175 }) do
				local pos = at(30 + k * 60 + erng:NextNumber(-15, 15), r)
				local face = CFrame.lookAt(pos, Vector3.zero)
				if erng:NextNumber() < 0.35 then
					-- a cross
					prop({ Name = "Cross", Size = Vector3.new(0.5, 3.6, 0.5), CFrame = face + Vector3.new(0, 1.8, 0), Color = STONE, Material = Enum.Material.Slate, CastShadow = true })
					prop({ Name = "Cross", Size = Vector3.new(2, 0.5, 0.5), CFrame = face * CFrame.new(0, 2.6, 0), Color = STONE, Material = Enum.Material.Slate })
				else
					prop({ Name = "Gravestone", Size = Vector3.new(2.2, 3, 0.6), CFrame = face + Vector3.new(0, 1.3, 0), Color = STONE, Material = Enum.Material.Slate, CastShadow = true })
					prop({ Name = "GravestoneTop", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 2.2, 2.2),
						CFrame = face * CFrame.new(0, 2.8, 0) * CFrame.Angles(0, math.rad(90), 0), Color = STONE, Material = Enum.Material.Slate })
				end
				-- a dirt mound in front
				prop({ Name = "GraveDirt", Size = Vector3.new(2.4, 0.5, 4), CFrame = face * CFrame.new(0, 0.18, -2.4), Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.Ground })
			end
			-- two zombies shambling toward the plaza
			for z = 1, 2 do
				local pos = at(30 + k * 60 + erng:NextNumber(-18, 18), z == 1 and erng:NextNumber(48, 70) or erng:NextNumber(110, 160))
				local face = CFrame.lookAt(pos, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.rad(erng:NextNumber(-25, 25)), math.rad(erng:NextNumber(-6, 6)))
				local SKIN, SHIRT, PANTS = Color3.fromRGB(120, 170, 90), Color3.fromRGB(70, 90, 110), Color3.fromRGB(70, 55, 45)
				for _, x in ipairs({ -0.5, 0.5 }) do
					prop({ Name = "ZombieLeg", Size = Vector3.new(1, 2, 1), CFrame = face * CFrame.new(x, 1, 0), Color = PANTS, Material = Enum.Material.SmoothPlastic, CastShadow = true })
				end
				prop({ Name = "ZombieTorso", Size = Vector3.new(2, 2, 1), CFrame = face * CFrame.new(0, 3, 0), Color = SHIRT, Material = Enum.Material.Fabric, CastShadow = true })
				-- arms stretched forward
				for _, x in ipairs({ -1.5, 1.5 }) do
					prop({ Name = "ZombieArm", Size = Vector3.new(1, 1, 2), CFrame = face * CFrame.new(x, 3.5, -1.3) * CFrame.Angles(math.rad(erng:NextNumber(-8, 8)), 0, 0),
						Color = SKIN, Material = Enum.Material.SmoothPlastic, CastShadow = true })
				end
				prop({ Name = "ZombieHead", Size = Vector3.new(1.2, 1.2, 1.2), CFrame = face * CFrame.new(0, 4.6, 0) * CFrame.Angles(0, 0, math.rad(12)),
					Color = SKIN, Material = Enum.Material.SmoothPlastic, CastShadow = true })
				for _, x in ipairs({ -0.25, 0.25 }) do
					prop({ Name = "ZombieEye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.22, 0.22, 0.22),
						CFrame = face * CFrame.new(x, 4.75, -0.6), Color = Color3.fromRGB(255, 60, 40), Material = Enum.Material.Neon })
				end
			end
		end
	end

	SNOW.Decor = { Snow = snowDecor, Blood = bloodDecor, HighNoon = highNoonDecor, Grave = graveDecor }
end

local cratesFolder = Instance.new("Folder")
cratesFolder.Name = "Crates"
cratesFolder.Parent = world

-- Server-wide announcements (shown by the GemAnnouncer LocalScript)
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local announceEvent = ReplicatedStorage:FindFirstChild("GemAnnounce")
if not announceEvent then
	announceEvent = Instance.new("RemoteEvent")
	announceEvent.Name = "GemAnnounce"
	announceEvent.Parent = ReplicatedStorage
end

local function getRemote(className, name)
	local remote = ReplicatedStorage:FindFirstChild(name)
	if not remote then
		remote = Instance.new(className)
		remote.Name = name
		remote.Parent = ReplicatedStorage
	end
	return remote
end
local shopEvent = getRemote("RemoteEvent", "ShopEvent")          -- server -> client: "Open", "StarterPick"
local shopFunction = getRemote("RemoteFunction", "ShopFunction") -- client -> server: GetState / Buy / Equip

-- Shop catalog for the Shop tab (read by the GemIndexUI LocalScript)
do
	local items = {}
	for _, item in ipairs(SHOP_ITEMS) do
		table.insert(items, {
			Id = item.Id, Slot = item.Slot, Name = item.Name, Price = item.Price,
			Currency = item.Currency or "Cash", Material = item.Material,
			Color = item.Color and item.Color:ToHex() or nil, Starter = item.Starter == true, Prestige = item.Prestige,
			Event = item.Event, Accent = item.Accent and item.Accent:ToHex(), Animated = item.Animated, Collector=item.Collector, RewardOnly=item.RewardOnly,
		})
	end
	-- Keep price order consistent across prestige and event items.
	local function group(item)
		if (item.Price or 0) == 0 then return 1 end
		return item.Currency == "Gems" and 3 or 2
	end
	table.sort(items, function(a, b)
		local ga, gb = group(a), group(b)
		if ga ~= gb then return ga < gb end
		if a.Price ~= b.Price then return (a.Price or 0) < (b.Price or 0) end
		return a.Id < b.Id
	end)
	local value = ReplicatedStorage:FindFirstChild("ShopCatalog") or Instance.new("StringValue")
	value.Name = "ShopCatalog"
	value.Value = game:GetService("HttpService"):JSONEncode({ Slots = SHOP_SLOTS, Items = items })
	value.Parent = ReplicatedStorage
end

------------------------------------------------------------------
-- MARKET STALLS around the plaza (hold E to open the shop)
------------------------------------------------------------------
local function buildStall(angleDeg, awningColor, signText, promptText, onTriggered)
	local angle = math.rad(angleDeg)
	local position = Vector3.new(math.cos(angle) * MARKET_RADIUS, 0, math.sin(angle) * MARKET_RADIUS)
	local base = CFrame.lookAt(position, Vector3.new(0, 0, 0)) -- counter faces the spawn
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end

	local model = Instance.new("Model")
	model.Name = "MarketStall"
	model.Parent = world
	local wood = Color3.fromRGB(120, 80, 45)

	local counter = makePart({ Name = "Counter", Size = Vector3.new(8, 3, 3), CFrame = at(0, 1.5, 0),
		Color = wood, Material = Enum.Material.WoodPlanks, Parent = model })
	makePart({ Name = "CounterTop", Size = Vector3.new(8.6, 0.4, 3.6), CFrame = at(0, 3.2, 0),
		Color = Color3.fromRGB(90, 60, 35), Material = Enum.Material.Wood, Parent = model })
	-- Posts reach exactly up to the tilted awning (front and back posts differ in height)
	local AWNING_Y, AWNING_Z, AWNING_TILT = 8.3, -0.3, math.rad(12)
	for _, x in ipairs({ -4, 4 }) do
		for _, z in ipairs({ -1.5, 1.5 }) do
			local top = AWNING_Y - (z - AWNING_Z) * math.sin(AWNING_TILT) -- underside of the awning above this post
			makePart({ Name = "Post", Size = Vector3.new(0.6, top, 0.6), CFrame = at(x, top / 2, z),
				Color = wood, Material = Enum.Material.Wood, Parent = model })
		end
	end
	-- Striped awning
	for i = 0, 3 do
		makePart({ Name = "Awning", Size = Vector3.new(2.2, 0.3, 5.5),
			CFrame = at(-3.3 + i * 2.2, AWNING_Y, AWNING_Z) * CFrame.Angles(AWNING_TILT, 0, 0),
			Color = (i % 2 == 0) and awningColor or Color3.fromRGB(240, 240, 240),
			Material = Enum.Material.Fabric, Parent = model })
	end
	-- Paint cans on the counter
	for i, color in ipairs({ rgb(220, 60, 60), rgb(60, 140, 230), rgb(250, 210, 60) }) do
		makePart({ Name = "PaintCan", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1, 0.9, 0.9),
			CFrame = at(-2.6 + i * 1.3, 3.9, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Color = color, Material = Enum.Material.SmoothPlastic, Parent = model })
	end

	local sign = makePart({ Name = "ShopSign", Size = Vector3.new(1, 1, 1), CFrame = at(0, 10, 0),
		Transparency = 1, CanCollide = false, Parent = model })
	local label = addLabel(sign, signText, 220, 60, 1)
	label.TextColor3 = Color3.fromRGB(255, 210, 80)

	local prompt = makePrompt(counter, promptText, 0.2)
	prompt.Triggered:Connect(function(player) onTriggered(player, counter.Position) end)
end

-- Stalls sit between the paths (paths are at 0, 60, 120... degrees)
local function openShop(player, counter)
	shopEvent:FireClient(player, "Open", nil, counter)
end
local function openCodes(player, counter)
	shopEvent:FireClient(player, "Codes", nil, counter)
end
buildStall(30, rgb(200, 50, 50), "BASE SHOP\nPaints & Materials", "Open Shop", openShop)
buildStall(90, rgb(240, 180, 30), "CODES\nRedeem rewards", "Enter Code", openCodes)
-- Cash Shop: crates in stock, boost potions, Gems exchange
local CASH_SHOP_ANGLE = 270
local cashShopPosition = Vector3.new(math.cos(math.rad(CASH_SHOP_ANGLE)) * MARKET_RADIUS, 0, math.sin(math.rad(CASH_SHOP_ANGLE)) * MARKET_RADIUS)
buildStall(CASH_SHOP_ANGLE, rgb(60, 170, 80), "CASH SHOP\nCrates, Boosts & Gems", "Open Cash Shop", function(player, counter)
	shopEvent:FireClient(player, "CashShop", nil, counter)
end)
-- Gear Shop: coils, the invisibility cloak and the Mutation Totem (see the GEAR section)
SNOW.GearStallPos = Vector3.new(math.cos(math.rad(330)) * MARKET_RADIUS, 0, math.sin(math.rad(330)) * MARKET_RADIUS)
buildStall(330, rgb(90, 90, 110), "GEAR SHOP\nCoils, Cloak & Totems", "Open Gear Shop", function(player, counter)
	if SNOW.GearList then
		shopEvent:FireClient(player, "GearShop", SNOW.GearList(player), counter)
	end
end)

------------------------------------------------------------------
-- DAILY SPIN WHEEL (in the last gap between paths)
------------------------------------------------------------------
local spinWheelPosition
local spinPrompt -- connected in the PERKS section
do
	local angle = math.rad(210)
	spinWheelPosition = Vector3.new(math.cos(angle) * MARKET_RADIUS, 0, math.sin(angle) * MARKET_RADIUS)
	local base = CFrame.lookAt(spinWheelPosition, Vector3.new(0, 0, 0))
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end

	local model = Instance.new("Model")
	model.Name = "DailySpin"
	model.Parent = world

	local pedestal = makePart({ Name = "Pedestal", Size = Vector3.new(7, 2, 4), CFrame = at(0, 1, 0),
		Color = Color3.fromRGB(70, 70, 78), Material = Enum.Material.Slate, Parent = model })
	makePart({ Name = "Post", Size = Vector3.new(1, 8, 1), CFrame = at(0, 6, 0.8),
		Color = Color3.fromRGB(40, 40, 45), Material = Enum.Material.Metal, Parent = model })

	local hub = at(0, 10.5, 0)
	local faceCenter = CFrame.Angles(0, math.rad(90), 0) -- the wheel's round face points at the plaza
	makePart({ Name = "Rim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.5, 11, 11), CFrame = hub * CFrame.new(0, 0, 0.3) * faceCenter,
		Color = GOLD, Material = Enum.Material.Neon, Parent = model })
	makePart({ Name = "Wheel", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.6, 10, 10), CFrame = hub * faceCenter,
		Color = Color3.fromRGB(245, 245, 245), Material = Enum.Material.SmoothPlastic, Parent = model })
	local spokeColors = { rgb(230, 70, 70), rgb(250, 200, 50), rgb(70, 180, 90), rgb(70, 130, 230) }
	-- 8 spokes from the hub cap to the rim. They don't cross in the middle (that used to
	-- flicker), and each sits a hair apart in depth so they never fight for the same pixels.
	for k = 0, 7 do
		makePart({ Name = "Spoke", Size = Vector3.new(1.2, 3.1, 0.2),
			CFrame = hub * CFrame.Angles(0, 0, math.rad(k * 45)) * CFrame.new(0, 3.15, -0.35 - k * 0.005),
			Color = spokeColors[k % 4 + 1], Material = Enum.Material.Neon, Parent = model })
	end
	makePart({ Name = "HubCap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 3.2, 3.2), CFrame = hub * CFrame.new(0, 0, -0.5) * faceCenter,
		Color = GOLD, Material = Enum.Material.Neon, Parent = model })
	makePart({ Name = "Pointer", Size = Vector3.new(1, 1.6, 0.6), CFrame = hub * CFrame.new(0, 5.9, -0.5),
		Color = Color3.fromRGB(220, 40, 40), Material = Enum.Material.Neon, Parent = model })

	local sign = makePart({ Name = "SpinSign", Size = Vector3.new(1, 1, 1), CFrame = at(0, 17.5, 0),
		Transparency = 1, CanCollide = false, Parent = model })
	local label = addLabel(sign, "DAILY SPIN\nFree every 24 hours", 220, 60, 1)
	label.TextColor3 = Color3.fromRGB(255, 210, 80)

	spinPrompt = makePrompt(pedestal, "Daily Spin", 0.2)

	-- Rewards list for the spin popup
	local rewards = {}
	for _, r in ipairs(SPIN_REWARDS) do
		table.insert(rewards, { Name = r.Name, Color = r.Color, Weight = r.Weight })
	end
	local value = ReplicatedStorage:FindFirstChild("SpinCatalog") or Instance.new("StringValue")
	value.Name = "SpinCatalog"
	value.Value = game:GetService("HttpService"):JSONEncode({ Rewards = rewards, VipGamepassId = VIP_GAMEPASS_ID })
	value.Parent = ReplicatedStorage

SNOW.Donations = {
	{ Price = 10, ProductId = 3744859389 },
	{ Price = 100, ProductId = 3744859540 },
	{ Price = 500, ProductId = 3744859715 },
	{ Price = 1000, ProductId = 3744860003 },
	{ Price = 10000, ProductId = 3744860300 },
	{ Price = 50000, ProductId = 3744860305 },
}
SNOW.DonationById = {}
for _, tier in ipairs(SNOW.Donations) do
	SNOW.DonationById[tier.ProductId] = tier
end
	-- Gamepass list for the Store tab
	local passes = { { Key = "VIP", Id = VIP_GAMEPASS_ID, Name = "VIP", Giftable = VIP_GIFT_PRODUCT_ID ~= 0,
		Desc = "VIP title + gold chat tag, 3% faster unboxing, 1.2x Gems from crates, 10h offline earnings (instead of 8), and the VIP Gem on your stand that comes back after every prestige" } }
	for _, pass in ipairs(GAMEPASSES) do
		table.insert(passes, { Key = pass.Key, Id = pass.Id, Name = pass.Name, Desc = pass.Desc,
			Giftable = (pass.GiftProductId or 0) ~= 0 })
	end
	local storeValue = ReplicatedStorage:FindFirstChild("StoreCatalog") or Instance.new("StringValue")
	storeValue.Name = "StoreCatalog"
	storeValue.Value = game:GetService("HttpService"):JSONEncode({ Passes = passes, Donations = SNOW.Donations })
	storeValue.Parent = ReplicatedStorage
end

-- Item catalog for the Gem Index menu (read by the GemIndexUI LocalScript).
-- Secret names are NOT sent, so they stay hidden.
local function publishCatalog()
	local crates = {}
	for tier, r in ipairs(RARITIES) do
		if r.Golden then continue end
		-- Golden Cache shares the standard Cache page. Never use a saved tier as a UI index.
		r.Page=#crates+1
		local crate = { Name = r.Name, FullName = r.FullName, Merchant = r.Merchant, Color = r.Color:ToHex(), Weight = r.Weight, UnboxTime = r.UnboxTime, Event = r.Event, CollectionReward = r.GemReward * COLLECTION_REWARD_MULT, Items = {}, Secrets = {} }
		local total = 0
		for _, id in ipairs(REGULAR_BY_CRATE[tier]) do
			total += GEMS[id].Weight
		end
		for _, id in ipairs(REGULAR_BY_CRATE[tier]) do
			local def = GEMS[id]
			table.insert(crate.Items, { Name = def.DisplayName or id, Income = def.Income, Chance = def.Weight / total, Color = def.Color:ToHex(), Tier = def.Tier })
		end
		for _, id in ipairs(SECRETS_BY_CRATE[tier]) do
			local def = GEMS[id]
			table.insert(crate.Secrets, { Kind = def.Secret, Chance = def.Chance, Hint = def.Hint or "..." })
		end
		table.insert(crates, crate)
	end
	local mutations = {}
	for _, m in ipairs(MUTATIONS) do
		table.insert(mutations, { Name = m.Name, Chance = m.Chance, Mult = m.Mult, Event = m.Event })
	end

	local value = ReplicatedStorage:FindFirstChild("GemCatalog") or Instance.new("StringValue")
	value.Name = "GemCatalog"
	value.Value = game:GetService("HttpService"):JSONEncode({
		Crates = crates,
		Mutations = mutations,
		FastUnboxBonus = FAST_UNBOX_BONUS,
		FastUnboxPlusBonus = FAST_UNBOX_PLUS_BONUS,
	})
	value.Parent = ReplicatedStorage
end
publishCatalog()

------------------------------------------------------------------
-- STATE
------------------------------------------------------------------
local plots = {}
local plotOf = {}      -- [player] = their plot
local carrying = {}    -- [player] = what they carry: { Kind = "Crate"/"Gem", ... }
local pendingPaid = {} -- [player] = the instant steal they're paying for
local savedPlot = {}   -- [player] = saved plot data, applied when they claim
local dataLoaded = {}  -- [player] = true once loading finished (they can claim)
local saveAllowed = {} -- [player] = true only if loading worked
local cosmetics = {}   -- [player] = { Owned = {[itemId]=true}, Equipped = {[slot]=itemId}, Picked = bool }
local profile = {}     -- [player] = { LastSpin, VipFromSpin, VipGemGiven, GroupRewardClaimed, PendingGems, PendingCrates }
local vipPass = {}     -- [player] = true if they own the VIP gamepass
local groupMember = {} -- [player] = true if they're in the group
local processPending   -- defined in the PERKS section
local bloodMoonActive = false
local titleHooks = {} -- filled in by the TITLES section further down
-- Social: friends boost counts and the server-wide luck boost
local Social = { Friends = {}, ServerLuckUntil = 0 }
-- One server-owned onboarding funnel. A nil mask means an existing player
-- who joined before instrumentation, or a profile that hasn't loaded yet.
do
	local analytics=game:GetService("AnalyticsService")
	local studio=game:GetService("RunService"):IsStudio()
	local steps={"Joined","Picked up first crate","Put it on the workbench","Opened it",
		"Put a gem on a stand","Collected first cash","Tried to steal"}

	function Social.Onboard(player,step)
		local p=profile[player]
		if studio or not p or not saveAllowed[player] or not p.OnboardingSeen then return end
		if step then
			if step<=(p.OnboardingStep or 0) then return end
			p.OnboardingSeen=bit32.bor(p.OnboardingSeen,bit32.lshift(1,step-1))
		end
		-- Roblox fills skipped steps automatically. Hold early actions until
		-- every previous action has really happened, including across rejoins.
		for i=(p.OnboardingStep or 0)+1,#steps do
			if not bit32.btest(p.OnboardingSeen,bit32.lshift(1,i-1)) then break end
			local ok,err=pcall(function()
				analytics:LogOnboardingFunnelStepEvent(player,i,steps[i])
			end)
			if not ok then
				warn("Onboarding step failed",i,err)
				break
			end
			p.OnboardingStep=i
		end
	end

	function Social.BeginOnboarding(player,newPlayer)
		local p=profile[player]
		if studio or not p or not saveAllowed[player] then return end
		if newPlayer and p.OnboardingSeen==nil then p.OnboardingSeen=1 end
		Social.Onboard(player) -- flush Joined or resume an interrupted submission
	end
end
-- Only fresh profiles enter this sequence. A player can leave between the
-- first stand placement and the cash pad, so keep that milestone in the save.
function Social.TryGroupOffer(player,placed)
	local p=profile[player]
	if placed then Social.Onboard(player,5) end
	if not p or not p.GroupOfferStage or not saveAllowed[player] then return end
	if placed then p.GroupOfferStage="placed" end
	if p.GroupOfferStage=="placed" and p.TutorialDone then
		p.GroupOfferStage=nil
		if GROUP_ID~=0 and not p.GroupRewardClaimed then
			player:SetAttribute("GroupOfferReady",true)
		end
	end
end
-- Stash upgrades: slot 3 for Gems, slot 4 for Robux (Developer Product; 0 = not for sale yet). Kept through prestige.
Social.STASH_GEMS_PRICE = 7500
Social.STASH_ROBUX_PRICE = 129
Social.STASH_PRODUCT_ID = 3744886898
Social.AUTO_OPEN_PRICE = 10000 -- Gems, pad on Floor 2
-- Steal notices: short item name ("Iron Ore", "Epic crate") and a message to the victim
Social.LootName = function(carry)
	if carry.Kind == "Gem" then
		local def = GEMS[carry.Gem.Id]
		return def and (def.DisplayName or carry.Gem.Id) or "gem"
	end
	return SNOW.CrateName(RARITIES[carry.Rarity])
end
Social.TellVictim = function(carry, text)
	local plot = carry.FromPlot
	local victim = plot and plot.Owner
	if victim and victim.UserId == carry.VictimId then
		game:GetService("ReplicatedStorage").ShopEvent:FireClient(victim, "Notify", text)
	end
end
-- Backpack: gems you own that aren't on a stand (unboxed with full stands, or put away)
local BACKPACK_MAX = 30
local function backpackRoom(player)
	local prof = player and profile[player]
	return prof ~= nil and #(prof.Backpack or {})+#(prof.ReelBackpack or {}) < BACKPACK_MAX
end

-- Extra mutation chances for a crate being opened right now (Blood Moon)
local function eventMutationChances(rarity)
	local chances = {}
	if SNOW.Xmas.active() then chances.Festive=SNOW.Xmas.UnboxChance end
	if rarity == BLOOD_TIER then
		chances.Bloody = BLOODY_CHANCE_BLOOD_CRATE
	elseif bloodMoonActive then
		chances.Bloody = BLOODY_CHANCE_DURING_EVENT
	end
	if rarity == SNOW.Tier then
		chances.Frozen = SNOW.FrozenFromSnowCrate
	elseif SNOW.Active then
		chances.Frozen = SNOW.FrozenDuringEvent
	end
	if rarity == SNOW.HN.Tier then
		chances.Scorched = SNOW.HN.ScorchedFromCrate
	elseif SNOW.HN.Active then
		chances.Scorched = SNOW.HN.ScorchedDuringEvent
	end
	if SNOW.HN.Active then
		chances.Golden = SNOW.HN.GoldenDuringEvent
	end
	if SNOW.Grave.Active then
		chances.Zombified = SNOW.Grave.ZombieChance
	end
	if SNOW.Rain.Active then
		chances.Wet = SNOW.Rain.WetDuringEvent
		chances.Rainbow = SNOW.Rain.RainbowDuringEvent
	end
	return next(chances) and chances or nil
end

local function prestigeOf(player)
	local prof = profile[player]
	return prof and prof.Prestige or 0
end

local function prestigeCost(level)
	return PRESTIGE_BASE_COST * PRESTIGE_COST_MULT ^ level
end

local function isVip(player)
	local prof = profile[player]
	return vipPass[player] == true
		or (prof ~= nil and (prof.VipFromSpin == true or (prof.AdminPasses and prof.AdminPasses.VIP == true) or (prof.GiftedPasses ~= nil and prof.GiftedPasses.VIP == true)))
end

local pendingGift = {} -- [player] = { Key, TargetUserId, TargetName } while they're paying for a gift

local passOwned = {}      -- [player] = { [passKey] = true }
local pendingInstant = {} -- [player] = the workbench they're buying Instant Unbox for

-- Owned = bought the gamepass, or someone gifted it to them
local function ownsPass(player, key)
	if passOwned[player] ~= nil and passOwned[player][key] == true then
		return true
	end
	local prof = profile[player]
	return prof ~= nil and ((prof.AdminPasses ~= nil and prof.AdminPasses[key] == true) or (prof.GiftedPasses ~= nil and prof.GiftedPasses[key] == true))
end

-- Only earned Gem payouts use this helper. Never multiply wallet loads, purchases or admin grants.
function SNOW.gemReward(player, base)
	return ownsPass(player, "DoubleGems") and base * 2 or base
end

-- Luck passes add together: none = 1x, Lucky = 2x, ULTRA = 3x, both = 5x
function Social.IndexBonus(player,r)
	local found=profile[player] and profile[player].Found
	if not found then return 1 end
	for _,pool in ipairs({REGULAR_BY_CRATE[r],SECRETS_BY_CRATE[r]}) do
		for _,id in ipairs(pool) do if not found[id] then return 1 end end
	end
	return 1.1
end
local function luckFor(player,maximum)
	local luck = 0
	if ownsPass(player, "Lucky") then
		luck += LUCKY_MULT
	end
	if ownsPass(player, "UltraLucky") then
		luck += ULTRA_LUCKY_MULT
	end
	luck = math.max(1, luck)
	-- Cash Shop potion multiplies the current pass luck.
	local prof = profile[player]
	if prof and prof.Boosts and (prof.Boosts.Luck or 0) > os.time() then
		luck *= 1.5
	end
	-- Super Luck Potion (Robux Store): +2x
	if prof and prof.Boosts and (prof.Boosts.RLuck or 0) > os.time() then
		luck += require(ReplicatedStorage.RobuxStore).PotionLuck
	end
	-- Server Luck boost (someone bought it for everyone): x2
	if prof and prof.Boosts and (prof.Boosts.XmasLuck or 0)>os.time() then luck*=2 end
	if Social.ServerLuckUntil > os.time() then
		luck *= 2
	end
	return maximum and luck or math.min(luck,prof and prof.LuckCap or luck)
end

-- Kept off the replicated title catalog. Only one owned title can be active.
do
	local perks={
		Apprentice={cash=.0025}, Miner={cash=.005}, Veteran={cash=.0075}, Legend={cash=.0125},
		VIP={cash=.015}, Rich={cash=.0075}, Tycoon={cash=.01}, GemMogul={cash=.0125},
		Collector={cash=.01}, Loyal={cash=.005}, OnTheGrind={cash=.015},
		Ninja={speed=2}, Friendly={speed=1}, Snowy={speed=1},
		RareHunter={mutation=.005}, Secret={mutation=.004}, BloodMoon={mutation=.0025},
		HighNoon={mutation=.003}, ChristmasMiracle={mutation=.004}, Xmas2026={cash=.0025},
	}
	function titleHooks.bonus(player,stat)
		local p=profile[player]
		local id=p and p.EquippedTitle
		local perk=perks[id]
		if not perk or not p.Titles or not p.Titles[id] or (p.AdminTitles and p.AdminTitles[id]) then return 0 end
		return perk[stat] or 0
	end
end

local function mutationMultFor(player)
	local mult = ownsPass(player, "MutationKing") and MUTATION_KING_MULT or 1
	local prof = profile[player]
	if prof and (prof.TotemUntil or 0) > os.time() then
		mult *= 1.5 -- Mutation Totem (Gear Shop)
	end
	if prof and prof.Boosts and (prof.Boosts.RMutation or 0) > os.time() then
		mult *= require(ReplicatedStorage.RobuxStore).PotionMutation -- Mutation Potion (Robux Store)
	end
	if (Social.ServerMutationUntil or 0) > os.time() then mult *= 2 end
	return mult*(1+titleHooks.bonus(player,"mutation"))
end

-- Each base's door is in collision group "Door<N>". Every player's character gets its own
-- group "Char<slot>". Social.RefreshDoors decides which characters pass through which locked
-- door: always the owner, and the owner's Roblox friends if they turned "Friends can enter" on.
local function ownerGroupFor(player)
	local slot = player:GetAttribute("CharSlot")
	if not slot then
		local used = {}
		for _, p in ipairs(Players:GetPlayers()) do
			local s = p:GetAttribute("CharSlot")
			if s then used[s] = true end
		end
		for k = 1, 12 do
			if not used[k] then slot = k break end
		end
		if not slot then return "Default" end
		player:SetAttribute("CharSlot", slot)
	end
	local group = "Char" .. slot
	if not PhysicsService:IsCollisionGroupRegistered(group) then
		PhysicsService:RegisterCollisionGroup(group)
	end
	PhysicsService:CollisionGroupSetCollidable(group, "Crates", false)
	return group
end

Social.RefreshDoors = function()
	local everyone = Players:GetPlayers()
	for _, plot in ipairs(plots) do
		local doorGroup = "Door" .. plot.Index
		if PhysicsService:IsCollisionGroupRegistered(doorGroup) then
			local owner = plot.Owner
			local prof = owner and profile[owner]
			for k = 1, 12 do
				local group = "Char" .. k
				if PhysicsService:IsCollisionGroupRegistered(group) then
					local who
					for _, p in ipairs(everyone) do
						if p:GetAttribute("CharSlot") == k then who = p end
					end
					local allowed = who ~= nil and owner ~= nil and (who == owner
						or (prof ~= nil and prof.FriendsDoor == true and Social.AreFriends ~= nil and Social.AreFriends(owner, who)))
					PhysicsService:CollisionGroupSetCollidable(doorGroup, group, not allowed)
				end
			end
		end
	end
end

local function applyOwnerGroup(player)
	local character = player.Character
	if character then
		local group = ownerGroupFor(player)
		for _, d in ipairs(character:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CollisionGroup = group
			end
		end
	end
	task.spawn(Social.RefreshDoors)
end

------------------------------------------------------------------
-- PLOT LOGIC
------------------------------------------------------------------
function Social.RunIncome(gem,player)
	local level=player and prestigeOf(player) or 0
	return gemIncome(gem,level)*(gem.Id=="Prestigium" and 1 or prestigeMult(level))
end
-- Personal records use immutable snapshots, not references to tradeable inventory.
do
	local odds={}
	for tier,pool in ipairs(REGULAR_BY_CRATE) do
		local remaining,total=1,0
		for _,id in ipairs(SECRETS_BY_CRATE[tier]) do
			local chance=GEMS[id].Chance
			odds[id]=remaining*chance
			remaining*=1-chance
		end
		for _,id in ipairs(pool) do total+=GEMS[id].Weight end
		for _,id in ipairs(pool) do odds[id]=remaining*GEMS[id].Weight/total end
	end

	function Social.RecordGem(prof,gem,source)
		if not prof or not gem or not GEMS[gem.Id] then return end
		local records=prof.PersonalRecords or {}
		local income=gemIncome(gem,prof.Prestige or 0)
		local function snapshot(value)
			return {Value=value,Name=gemName(gem)}
		end
		if income>0 and (not records.Earner or income>records.Earner.Value) then
			records.Earner=snapshot(income)
		end
		if source=="steal" and (not records.Steal or income>records.Steal.Value) then
			records.Steal=snapshot(income)
		end
		local chance=odds[gem.Id]
		if source=="pull" and chance and (not records.Pull or chance<records.Pull.Value) then
			records.Pull=snapshot(chance)
		end
		if gem.Mutation then
			local unique=SNOW.UniqueMutations(gem.Mutation)
			local count=unique and #unique:split(" ") or 0
			if count>0 and count>=(prof.BestMutations or 0) and (not records.Stack or count>records.Stack.Value) then
				records.Stack=snapshot(count)
			end
		end
		prof.PersonalRecords=records
	end

	function Social.IsDiscovery(id)
		local def=GEMS[id]
		return def~=nil and odds[id]~=nil and (def.Secret=="Mega" or def.Secret=="Ultra" or odds[id]<=0.00001)
	end

	function Social.RecordRows(prof)
		local r=prof.PersonalRecords or {}
		local function rate(entry)
			if not entry then return "—" end
			local n=entry.Value
			local text=string.format("%.2f",n):gsub("%.?0+$","")
			local whole,tail=text:match("^(%d+)(.*)$")
			return "$"..whole:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")..tail.."/s"
		end
		local best=math.max(prof.BestMutations or 0,r.Stack and r.Stack.Value or 0)
		local chance=r.Pull and string.format("%.8f",r.Pull.Value*100):gsub("%.?0+$","")
		return {
			{"Rarest pull",r.Pull and r.Pull.Name or "Open a crate to set a record",chance and chance.."% base odds" or "—"},
			{"Top earning gem",r.Earner and r.Earner.Name or "Collect your first gem",rate(r.Earner)},
			{"Biggest gem steal",r.Steal and r.Steal.Name or "Bring a stolen gem home",rate(r.Steal)},
			{"Best mutation stack",r.Stack and r.Stack.Value==best and r.Stack.Name or (best>0 and "Earlier record" or "Find a mutated gem"),best==1 and "1 mutation" or best.." mutations"},
		}
	end
end

local function plotIncome(plot,excludeTitle,offline)
	local total = 0
	for i = 1, plot.Stands do
		local gem = plot.StandGems[i]
		if gem then
			total += Social.RunIncome(gem,plot.Owner)
		end
	end
	if plot.Owner and ownsPass(plot.Owner, "DoubleCash") then
		total *= DOUBLE_CASH_MULT
	end
	if plot.Owner then
		-- Friends boost: +5% per friend in the server, up to +25%
		total *= 1 + math.min(0.25, 0.05 * (Social.Friends[plot.Owner] or 0))
		if not excludeTitle then total *= 1+titleHooks.bonus(plot.Owner,"cash") end
		local p=profile[plot.Owner]
		if not excludeTitle and not offline and p and p.Boosts and (p.Boosts.InviteCash or 0)>os.time() then
			total *= 2
		end
	end
	if SNOW.Grave.Active then
		total *= SNOW.Grave.CashMult -- Graveyard admin event
	end
	return total
end

local function benchCount(plot)
	-- Workbench2 = bought with Gems (reset by prestige), Workbench2Paid = bought with Robux (kept)
	return (plot.Upgrades.Workbench2 or plot.Upgrades.Workbench2Paid) and 2 or 1
end

local function floorUnlocked(plot, floor)
	return floor == 1 or (plot.Owner ~= nil and prestigeOf(plot.Owner) >= (FLOOR_PRESTIGE[floor] or math.huge))
end

-- Workbenches: each floor has one free (left), one bought with Gems (right) and one from the
-- Extra Workbench gamepass (middle). Numbers keep the old order so saved crates still line up:
-- 1 ground free, 2 ground Gems, 3 Floor 2 free, 4 Floor 3 free, 5 ground pass,
-- 6 Floor 2 Gems, 7 Floor 2 pass, 8 Floor 3 Gems, 9 Floor 3 pass,
-- 10 Floor 4 free, 11 Floor 4 Gems, 12 Floor 4 pass
local BENCHES = {
	Floor = { 1, 1, 2, 3, 1, 2, 2, 3, 3, 4, 4, 4 },
	Kind = { "free", "gems", "free", "free", "pass", "gems", "pass", "gems", "pass", "free", "gems", "pass" },
	Price = { [6] = 2000, [8] = 10000, [11] = 40000 }, -- #2 uses WORKBENCH2_PRICE
}
local function benchUnlocked(plot, i)
	if i == 2 then
		return (plot.Upgrades.Workbench2 or plot.Upgrades.Workbench2Paid) == true
	end
	if not floorUnlocked(plot, BENCHES.Floor[i] or 1) then return false end
	local kind = BENCHES.Kind[i]
	if kind == "pass" then
		return plot.Owner ~= nil and ownsPass(plot.Owner, "ExtraBench")
	elseif kind == "gems" then
		return plot.Upgrades["Bench" .. i] == true
	end
	return true
end

local function unboxTime(plot, rarity)
	local t = RARITIES[rarity].UnboxTime
	-- New players: their first two crates open in 5 seconds whatever the tier, so they see a gem right away
	local FAST_START_CRATES, FAST_START_TIME = 2, 5
	local owner = plot.Owner and profile[plot.Owner]
	if owner then
		local started = owner.Unboxed or 0
		for _, bench in pairs(plot.Benches) do
			if bench then started += 1 end -- crates already opening count too
		end
		if started < FAST_START_CRATES then
			return FAST_START_TIME
		end
	end
	local bonus = 0
	if plot.Upgrades.FastUnbox then
		bonus += FAST_UNBOX_BONUS
	end
	if plot.Upgrades.FastUnboxPlus then
		bonus += FAST_UNBOX_PLUS_BONUS
	end
	if plot.Owner and isVip(plot.Owner) then
		bonus += VIP_UNBOX_BONUS
	end
	if owner and owner.FavoriteRewardClaimed then bonus+=Social.FavoriteBonus end
	if plot.Owner and groupMember[plot.Owner] then
		bonus += GROUP_UNBOX_BONUS
	end
	-- Speed Potion from the Cash Shop: 25% faster
	local prof = plot.Owner and profile[plot.Owner]
	if prof and prof.Boosts and (prof.Boosts.Speed or 0) > os.time() then
		bonus += 0.25
	end
	-- Super Speed Potion (Robux Store): 40% faster
	if prof and prof.Boosts and (prof.Boosts.RSpeed or 0) > os.time() then
		bonus += require(ReplicatedStorage.RobuxStore).PotionSpeed
	end
	bonus = math.min(bonus, 0.85) -- everything together can't make crates instant
	-- Faster Unboxing pads on the upper floors: +5% each (kept forever)
	for f in pairs(FLOOR_SPEED.Prices) do
		if prof and prof.FloorSpeed and prof.FloorSpeed[tostring(f)] then
			bonus += FLOOR_SPEED.Bonus
		end
	end
	t *= (1 - bonus)
	if SNOW.Grave.Active then
		t /= SNOW.Grave.UnboxSpeed -- Graveyard admin event: 1.5x faster
	end
	return math.floor(t)
end

function Social.SellPrice(player,gem)
	return math.floor(gemIncome(gem,prestigeOf(player))*SELL_MULT)
end
Social.PendingSales={}
Social.DefaultSellLimit=100000
function Social.AskSale(player,label,price,commit)
	local token=game:GetService("HttpService"):GenerateGUID(false)
	Social.PendingSales[player]={token=token,commit=commit,expires=os.clock()+30}
	shopEvent:FireClient(player,"ConfirmGemSale",{token=token,label=label,price=string.format("%.0f",price)})
	return {ok=false,confirm=true}
end
function Social.CheckSale(player,gem,price,commit)
	local limit=profile[player].SellLimit or Social.DefaultSellLimit
	if limit==0 or price<limit then return false end
	local name=gemName(gem)
	local uid=gem.Uid
	return Social.AskSale(player,name,price,function()
		if gem.Fav or gem.Uid~=uid or gemName(gem)~=name or Social.SellPrice(player,gem)~=price then return false end
		return commit()
	end)
end
function Social.RecordSale(player,gem)
	if gem.Id=="Prestigium" and not gem.RunOnly then
		profile[player].PrestigiumSold=true
	end
end
-- A sold reward stays gone until the next real prestige, including across rejoins.
function Social.Prestigium(player,plot,reset)
	local prof=profile[player]
	if not prof or not plot then return end
	local eligible=prestigeOf(player)>=4
	local kept
	local function removeExtra(list,sparse)
		local keys={}
		for i,gem in pairs(list or {}) do
			if gem.Id=="Prestigium" then
				if not kept and ((gem.RunOnly and not reset) or (eligible and not gem.RunOnly)) then
					kept=gem
					if reset then table.insert(keys,i) end
				else table.insert(keys,i) end
			end
		end
		table.sort(keys,function(a,b)return a>b end)
		for _,i in ipairs(keys) do
			if sparse then list[i]=nil else table.remove(list,i) end
		end
	end
	removeExtra(plot.StandGems,true)
	removeExtra(prof.Backpack,false)
	removeExtra(prof.PendingGems,false)
	if reset then prof.PrestigiumSold=nil end
	if eligible and not prof.PrestigiumSold and (reset or not kept) then table.insert(prof.PendingGems,1,kept or {Id="Prestigium"}) end
end

local function firstFreeStand(plot)
	for i = 1, plot.Stands do
		if not plot.StandGems[i] then
			return i
		end
	end
	return nil
end

local function firstFreeBench(plot)
	for i = 1, #plot.BenchParts do
		if benchUnlocked(plot, i) and not plot.Benches[i] then
			return i
		end
	end
	return nil
end

local function isLocked(plot)
	return plot.LockedUntil > os.time()
end

local function insideBase(plot, position)
	local rel = plot.BaseCFrame:PointToObjectSpace(position)
	return math.abs(rel.X) <= plot.Width / 2 and math.abs(rel.Z) <= plot.Depth / 2
end

local function beingRobbed(plot)
	for _, carry in pairs(carrying) do
		if carry.FromPlot == plot then
			return true
		end
	end
	return false
end

local function refreshSign(plot)
	if plot.Owner then
		local ready=math.floor(plot.Stored)
		if plot.Owner:GetAttribute("UncollectedCash")~=ready then plot.Owner:SetAttribute("UncollectedCash",ready) end
		local text = string.format(
			"%s's Base\n$%s/s\nUncollected: $%s",
			plot.Owner.Name, formatMoney(plotIncome(plot)), formatNumber(plot.Stored)
		)
		if beingRobbed(plot) then
			text = "!! BEING ROBBED !!\n" .. text
		end
		plot.SignLabel.Text = text
	else
		plot.SignLabel.Text = "" -- bases are claimed automatically when you join
	end
end

-- Doors lock for LOCK_DURATION, then open by themselves and can't be
-- locked again for LOCK_COOLDOWN. That gap is the window for thieves.
local function updateDoor(plot)
	local now = os.time()
	local locked = plot.LockedUntil > now
	plot.Door.CanCollide = locked
	plot.Model:SetAttribute("DoorLocked", locked)
	plot.Door.Transparency = locked and 0.3 or 0.8 -- locked: still a bit see-through
	plot.Door.Color = locked and Color3.fromRGB(170, 40, 40) or Color3.fromRGB(110, 70, 40)
	-- Floor 2's door (top of the outside stairs) locks with the front door
	if plot.Door2 then
		local built = plot.Owner ~= nil and floorUnlocked(plot, 2)
		plot.Door2.CanCollide = built and locked
		plot.Door2.Transparency = not built and 1 or (locked and 0.3 or 0.8)
		plot.Door2.Color = plot.Door.Color
	end

	local text
	if locked then
		text = "LOCKED\n" .. formatTime(plot.LockedUntil - now)
	elseif plot.LockCooldownUntil > now then
		text = "Can lock in\n" .. formatTime(plot.LockCooldownUntil - now)
	else
		text = "Door open\nStep here to LOCK"
	end
	for _, label in ipairs(plot.DoorLabels) do
		label.Text = text
	end
end

local function lockDoor(plot)
	local now = os.time()
	if plot.LockedUntil > now or plot.LockCooldownUntil > now then return end
	-- +10 seconds of lock for every prestige above 2 (P3 = 100s, P6 = 130s ...)
	local prof = plot.Owner and profile[plot.Owner]
	local duration = LOCK_DURATION + 10 * math.max(0, ((prof and prof.Prestige) or 0) - 2)
	plot.LockedUntil = now + duration
	plot.LockCooldownUntil = now + duration + LOCK_COOLDOWN
	updateDoor(plot)
end

-- Turns the prompts on stand i on/off to match its state
-- Transient reveal state lives outside saved gems. The server already owns the roll.
SNOW.Unrevealed = {}
SNOW.ReelTokens = {}
SNOW.ReelQueue = {}
local function updateStandPrompts(plot, i)
	local gem = plot.StandGems[i]
	local has = gem ~= nil and not SNOW.Unrevealed[gem] and plot.Owner ~= nil and i <= plot.Stands
	local sell = plot.SellPrompts[i]
	local steal = plot.StealPrompts[i]
	local paid = plot.PaidStealPrompts[i]

	local def = gem and GEMS[gem.Id]
	local protected = def ~= nil and def.NoSteal == true
	sell:SetAttribute("Active", has)
	if plot.StashPrompts and plot.StashPrompts[i] then
		plot.StashPrompts[i]:SetAttribute("Active", has)
	end
	-- Empty stand + owner holding a gem from their backpack = "Place" prompt
	local place = plot.PlacePrompts and plot.PlacePrompts[i]
	if place then
		local character = plot.Owner and plot.Owner.Character
		local held = character and character:FindFirstChildOfClass("Tool")
		local holdingGem = held ~= nil and held:GetAttribute("GemUid") ~= nil
		place:SetAttribute("Active", holdingGem and gem == nil and plot.Owner ~= nil and i <= plot.Stands)
		if holdingGem then
			place.ObjectText = held.Name
		end
	end
	steal:SetAttribute("Active", has and not protected)
	paid:SetAttribute("Active", has and not protected and STEAL_GEM_PRODUCT_ID ~= 0)
	if has then
		-- just the gem's name on prompts ("Iron Ore"); mutations show on the gem's own label
		local name = GEMS[gem.Id].DisplayName or gem.Id
		sell.ObjectText = name
		if plot.StashPrompts and plot.StashPrompts[i] then
			plot.StashPrompts[i].ObjectText = name
		end
		sell.ActionText = gem.Fav and "Favorited (can't sell)" or ("Sell ($" .. formatNumber(Social.SellPrice(plot.Owner,gem)) .. ")")
		steal.ObjectText = name
		paid.ObjectText = name
	end
end

-- Draws (or removes) the gem sitting on stand i
local function showStandGem(plot, i)
	local old = plot.StandVisuals[i]
	if old then
		old:Destroy()
		plot.StandVisuals[i] = nil
	end

	local gem = plot.StandGems[i]
	if gem and not SNOW.Unrevealed[gem] and plot.Owner and i <= plot.Stands then
		Social.RecordGem(profile[plot.Owner],gem)
		local visual = makeGemPart(gem, plot.StandParts[i].CFrame * CFrame.new(0, 3.5, 0), plot.Model,prestigeOf(plot.Owner))
		plot.StandVisuals[i] = visual
	end
	updateStandPrompts(plot, i)
end

do
	local function reveal(token)
		local record = SNOW.ReelTokens[token]
		if not record then return end
		SNOW.ReelTokens[token] = nil
		if record.say then task.defer(record.say) end
		local owner, plot, slot, gem = record.owner, record.plot, record.slot, record.gem
		local left = (SNOW.ReelQueue[owner] or 1) - 1
		SNOW.ReelQueue[owner] = left > 0 and left or nil
		if not slot then
			local p=profile[owner]
			local index=p and p.ReelBackpack and table.find(p.ReelBackpack,gem)
			if index then
				table.remove(p.ReelBackpack,index)
				p.Backpack=p.Backpack or {}
				table.insert(p.Backpack,gem)
				shopEvent:FireClient(owner,"Notify",gemName(gem).." went to your Backpack")
			end
		elseif SNOW.Unrevealed[gem] == token then
			SNOW.Unrevealed[gem] = nil
			if plot.Owner == owner and plot.StandGems[slot] == gem then
				showStandGem(plot, slot)
			end
		end
	end

	-- say() runs once the opener has seen the gem: messages that would spoil it go there
	function SNOW.queueReveal(owner, plot, slot, gem, say)
		local token = game:GetService("HttpService"):GenerateGUID(false)
		local depth = (SNOW.ReelQueue[owner] or 0) + 1
		SNOW.ReelQueue[owner] = depth
		SNOW.ReelTokens[token] = {owner=owner, plot=plot, slot=slot, gem=gem, say=say}
		if slot then SNOW.Unrevealed[gem] = token end
		-- A lost client event cannot hide a gem forever. Allow 12s per queued secret reveal.
		task.delay(5 + depth * 12, reveal, token)
		return token
	end

	shopEvent.OnServerEvent:Connect(function(player, action, token)
		if action ~= "ReelFinished" or type(token) ~= "string" then return end
		local record = SNOW.ReelTokens[token]
		if record and record.owner == player then reveal(token) end
	end)
end

-- Updates workbench i: visibility, crate on top, timer text, prompts
local function updateBench(plot, i)
	local bench = plot.BenchParts[i]
	local label = plot.BenchLabels[i]
	local prompt = plot.BenchPrompts[i]
	local steal = plot.BenchStealPrompts[i]
	local paid = plot.BenchPaidPrompts[i]
	local state = plot.Benches[i]
	if state then
		local now = os.time()
		local finish = math.min(now, Social.ServerSpeedUntil or 0)
		local from = math.max(state.SpeedTick or now, Social.ServerSpeedStart or 0)
		if finish > from and state.EndsAt > now then
			state.EndsAt = math.max(now,state.EndsAt - (finish-from))
		end
		state.SpeedTick = now
	end
	local shown = plot.Owner ~= nil and benchUnlocked(plot, i)

	setShown(bench, shown)
	bench.CanCollide = shown

	local crateVisual = plot.BenchCrates[i]
	if shown and state then
		if not crateVisual then
			crateVisual = makePart({
				Name = "BenchCrate",
				Size = Vector3.new(3, 3, 3),
				CFrame = bench.CFrame * CFrame.new(0, 3, 0),
				Material = Enum.Material.WoodPlanks,
				CanCollide = false,
				Parent = plot.Model,
			})
			crateVisual.Color = RARITIES[state.Rarity].Color
			decorateCrate(crateVisual, state.Rarity)
			require(script.Parent.GemModels).ApplyCrate(crateVisual, RARITIES[state.Rarity]) -- same model as everywhere else
			plot.BenchCrates[i] = crateVisual
		end
		crateVisual:SetAttribute("EndsAt",state.EndsAt) -- lets the owner's screen rattle it on time
	elseif crateVisual then
		crateVisual:Destroy()
		plot.BenchCrates[i] = nil
	end

	local timing = state and state.EndsAt > os.time()
	if timing then
		local prof=profile[plot.Owner]
		local price=SNOW.InstantPrice(state)
		local free=prof and prof.InstantUnboxCredits or 0
		local credit=prof and prof.InstantTiers and prof.InstantTiers[tostring(price)] or 0
		plot.BenchInstantPrompts[i].ActionText=free>0 and ("Use free unbox ("..free.." left)") or credit>0 and "Use saved instant unbox" or ("Instant Unbox ("..price.." R$)")
	end
	prompt:SetAttribute("Active", shown and not timing)
	steal:SetAttribute("Active", shown and state ~= nil and not state.StoreTicket)
	paid:SetAttribute("Active", shown and state ~= nil and not state.StoreTicket and STEAL_CRATE_PRODUCT_ID ~= 0)
	plot.BenchInstantPrompts[i]:SetAttribute("Active", shown and state ~= nil and state.EndsAt > os.time()
		and INSTANT_UNBOX_PRODUCT_ID ~= 0)
	local cancel = plot.BenchCancelPrompts and plot.BenchCancelPrompts[i]
	if cancel then
		cancel:SetAttribute("Active", shown and state ~= nil and not state.StoreTicket)
		if state then cancel.ObjectText = SNOW.CrateName(RARITIES[state.Rarity]) end
	end
	if not shown then
		return
	end

	if not state then
		label.Text = "Workbench\nBring a crate here"
		prompt.ActionText = "Place crate"
		return
	end

	if state.StoreTicket then
		local room=firstFreeStand(plot) or backpackRoom(plot.Owner)
		label.Text="Store Mythic\n"..(state.Opening and "Opening…" or room and "READY!" or "Make room for a gem")
		prompt.ActionText="Open Store Mythic"
		prompt:SetAttribute("Active",not state.Opening and room~=nil and room~=false)
		return
	end
	local rarity = RARITIES[state.Rarity]
	steal.ObjectText = SNOW.CrateName(rarity)
	paid.ObjectText = SNOW.CrateName(rarity)
	local left = state.EndsAt - os.time()
	if left > 0 then
		label.Text = SNOW.CrateName(rarity) .. "\nUnboxing: " .. formatTime(left)
		prompt.ActionText = "Unboxing..."
	elseif firstFreeStand(plot) then
		label.Text = SNOW.CrateName(rarity) .. "\nREADY!"
		prompt.ActionText = "Open crate"
	elseif backpackRoom(plot.Owner) then
		label.Text = SNOW.CrateName(rarity) .. "\nREADY! (goes to backpack)"
		prompt.ActionText = "Open crate"
	else
		label.Text = SNOW.CrateName(rarity) .. " READY\nStands and backpack full!"
		prompt.ActionText = "Open crate"
	end
end

-- Paints the base in its owner's chosen style (or the default if unclaimed)
Social.BaseDecor = require(game.ReplicatedStorage:WaitForChild("BaseDecor"))
local function applyStyle(plot)
	local c = plot.Owner and cosmetics[plot.Owner]
	local style = {}
	for slot, default in pairs(DEFAULT_STYLE) do
		local id = c and c.Equipped[slot]
		style[slot] = SHOP_BY_ID[id] or SHOP_BY_ID[default]
	end

	local function rainbowTag(part, on)
		if on then CollectionService:AddTag(part, "RainbowFX") else CollectionService:RemoveTag(part, "RainbowFX") end
	end
	for _, wallPart in ipairs(plot.Walls) do
		wallPart.Color = (wallPart.Size.X>wallPart.Size.Z and style.WallColor.Accent) or style.WallColor.Color
		wallPart.Material = Enum.Material[style.WallMaterial.Material]
		rainbowTag(wallPart, plot.Owner ~= nil and style.WallColor.Animated == "Rainbow")
	end
	for _, tower in ipairs(plot.Towers or {}) do
		tower.Color = style.TowerStyle.Color
		tower.Material = Enum.Material[style.TowerStyle.Material]
	end
	Social.BaseDecor.apply(plot, style, rainbowTag)
	-- "Rainbow" items are tagged; the GemFX LocalScript cycles their colour on every screen
	local function rainbow(part, on)
		if on then
			CollectionService:AddTag(part, "RainbowFX")
		else
			CollectionService:RemoveTag(part, "RainbowFX")
		end
	end
	for _, trim in ipairs(plot.Trims) do
		trim.Color = plot.Owner and ((trim.Name=="ArchTop" or trim.Size.X>trim.Size.Z) and style.TrimColor.Accent or style.TrimColor.Color) or Color3.fromRGB(150, 150, 160)
		trim.Material = Enum.Material[plot.Owner and style.TrimColor.Material or "SmoothPlastic"]
		rainbow(trim, plot.Owner ~= nil and style.TrimColor.Animated == "Rainbow")
	end
	plot.Carpet.Color = style.CarpetColor.Color
	plot.Carpet.Material = Enum.Material[style.CarpetColor.Material or "Fabric"]
	for i, step in ipairs(plot.Stairs or {}) do
		step.Color = (i%2==0 and style.StairStyle.Accent) or style.StairStyle.Color
		step.Material = Enum.Material[style.StairStyle.Material]
	end
	for i, lantern in ipairs(plot.Lanterns) do
		lantern.Color = (i%2==0 and style.LanternColor.Accent) or style.LanternColor.Color
		rainbow(lantern, plot.Owner ~= nil and style.LanternColor.Animated == "Rainbow")
		local light = lantern:FindFirstChildOfClass("PointLight")
		if light then
			light.Color = style.LanternColor.Glow or lantern.Color
		end
	end
end

for attribute in pairs(Social.BaseDecor.Events) do
	workspace:GetAttributeChangedSignal(attribute):Connect(function()
		for _,plot in pairs(plots) do applyStyle(plot) end
	end)
end

function Social.BaseLikeText(name,likes)
	return name .. "'s base\n" .. likes .. (likes==1 and " like" or " likes")
end

local function refresh(plot)
	local claimed = plot.Owner ~= nil
	local ownerId = claimed and plot.Owner.UserId or 0
	for _, prompt in ipairs(plot.Prompts) do
		prompt:SetAttribute("OwnerId", ownerId)
	end

	applyStyle(plot)

	for i, stand in ipairs(plot.StandParts) do
		local shown = claimed and i <= plot.Stands
		setShown(stand, shown)
		stand.CanCollide = shown
		setShown(plot.StandCaps[i], shown)
		plot.StandCaps[i].CanCollide = shown
		showStandGem(plot, i)
	end
	for i = 1, #plot.BenchParts do
		updateBench(plot, i)
	end

	local nextPrice = STAND_PRICES[plot.Stands - START_STANDS + 1]
	setShown(plot.StandButton, claimed and nextPrice ~= nil)
	if nextPrice then
		local needed = STAND_PRESTIGE[plot.Stands + 1]
		local locked = needed ~= nil and plot.Owner ~= nil and prestigeOf(plot.Owner) < needed
		local nextStand = plot.Stands + 1
		local floorTag = nextStand >= 25 and " (Floor 4)" or nextStand >= 17 and " (Floor 3)" or (nextStand >= 9 and " (Floor 2)" or "")
		plot.StandButtonLabel.Text = "Display Stand #" .. nextStand .. floorTag .. "\n" .. formatNumber(nextPrice) .. " Gems"
			.. (locked and ("\nNeeds Prestige " .. needed) or "")
	end
	local hasBench2 = plot.Upgrades.Workbench2 or plot.Upgrades.Workbench2Paid
	setShown(plot.BenchButton, claimed and not hasBench2)
	setShown(plot.FastButton, claimed and not plot.Upgrades.FastUnbox)
	if plot.RobuxBenchButton then
		setShown(plot.RobuxBenchButton, claimed and not hasBench2 and WORKBENCH2_PRODUCT_ID ~= 0)
		setShown(plot.RobuxFastButton, claimed and not plot.Upgrades.FastUnboxPlus and FAST_UNBOX_PRODUCT_ID ~= 0)
	end
	setShown(plot.ClaimPad, not claimed)
	if plot.LikeLabel then
		local ownerProf = claimed and profile[plot.Owner]
		plot.LikeLabel.Text = claimed and Social.BaseLikeText(plot.Owner.DisplayName, ownerProf and ownerProf.Likes or 0) or ""
		plot.LikePrompt:SetAttribute("Active", claimed)
	end

	-- Upper floors appear once the owner's prestige is high enough
	-- Every layer always has a roof: Floor 2's deck roofs the ground floor, Floor 3's deck
	-- roofs Floor 2, Floor 4's deck roofs Floor 3, and TopRoof covers the highest floor (4).
	local function showSolid(part, on)
		setShown(part, on, part:GetAttribute("ShownTransparency"))
		part.CanCollide = on
	end
	if plot.TopRoof then
		showSolid(plot.TopRoof, claimed and floorUnlocked(plot, 4))
	end
	if plot.UpdateTowers then
		local topFloor = 1
		for f = 2, 4 do
			if claimed and floorUnlocked(plot, f) then topFloor = f end
		end
		plot.InteriorTop = 1 + topFloor * FLOOR_HEIGHT
		plot.Model:SetAttribute("InteriorTop", plot.InteriorTop)
		plot.UpdateTowers(topFloor)
		Social.BaseDecor.gild(plot)
	end
	for f, pad in pairs(plot.FloorSpeedPads or {}) do
		local prof = claimed and profile[plot.Owner]
		setShown(pad, claimed and floorUnlocked(plot, f) and not (prof and prof.FloorSpeed and prof.FloorSpeed[tostring(f)]))
	end
	for f, floor in pairs(plot.Floors or {}) do
		local open = claimed and floorUnlocked(plot, f)
		local deckShown = f == 2 or (claimed and floorUnlocked(plot, f - 1))
		showSolid(floor.Deck, deckShown)
		for _, extra in ipairs(floor.DeckExtras or {}) do
			showSolid(extra, deckShown)
		end
		if floor.Hatch then
			showSolid(floor.Hatch, deckShown and not open) -- the stair opening is closed while locked
		end
		for _, part in ipairs(floor.Parts) do
			if part:GetAttribute("StairDetail") then
				part.Transparency = open and 0 or 1
			else
				showSolid(part, open)
			end
		end
		if floor.UpPad then
			local upOpen = open and floorUnlocked(plot, f + 1)
			setShown(floor.UpPad, upOpen)
			floor.UpPad.CanCollide = upOpen
		end
	end
	if plot.GroundUpPad then
		setShown(plot.GroundUpPad, claimed and floorUnlocked(plot, 2))
	end
	for i, buyPad in pairs(plot.BenchBuyPads or {}) do
		setShown(buyPad, claimed and floorUnlocked(plot, BENCHES.Floor[i]) and not plot.Upgrades["Bench" .. i])
	end
	if plot.Door2 then updateDoor(plot) end -- the Floor 2 door appears with the floor
	refreshSign(plot)
end

local function resetPlotState(plot)
	plot.Stored = 0
	plot.PadTransfer = 0
	plot.Stands = START_STANDS
	plot.Upgrades = {}
	plot.StandGems = {}
	plot.StoreStash={}
	plot.Benches = {}
	plot.LockedUntil = 0
	plot.LockCooldownUntil = 0
end

local function releasePlot(plot)
	local oldOwner = plot.Owner
	if oldOwner then
		plotOf[oldOwner] = nil
	end
	plot.Owner = nil
	if oldOwner then
		applyOwnerGroup(oldOwner)
		oldOwner:SetAttribute("PlotIndex", nil)
		oldOwner:SetAttribute("UncollectedCash",nil)
	end
	resetPlotState(plot)
	updateDoor(plot)
	refresh(plot)
end

-- Owner pays for something. Returns true if it worked.
local function tryBuy(plot, player, statName, price, button)
	if not player or player ~= plot.Owner then return false end
	-- after a purchase the pad pauses for 2.5s, so standing on it doesn't buy several in a row
	if os.clock() < (button:GetAttribute("BuyLockUntil") or 0) then return false end
	if onCooldown(button, 0.5) then return false end
	local stat = getStat(player, statName)
	if not stat then return false end
	if stat.Value < price then
		flash(button, RED)
		return false
	end
	stat.Value -= price
	button:SetAttribute("BuyLockUntil", os.clock() + 2.5)
	return true
end

------------------------------------------------------------------
-- SOUNDS, SLOWS, QUESTS, COLLECTION, DAILY STREAK (used by systems below)
------------------------------------------------------------------
local SOUNDS = {
	-- names from ReplicatedStorage.GameSounds
	Collect = "Coin",
	Unbox = "Open",
	Click = "Tick",
	Swing = "rbxasset://sounds/swordslash.wav",
}

local function playSound(part, soundId, volume, pitch)
	if not part or not part.Parent then return end
	local own = require(ReplicatedStorage:WaitForChild("GameSounds"))
	if own.Names[soundId] then own.play(soundId, pitch, volume, part, 90) return end
	local sound = Instance.new("Sound")
	sound.SoundId = soundId
	sound.Volume = volume or 0.6
	sound.PlaybackSpeed = pitch or 1
	sound.RollOffMaxDistance = 90
	sound.Parent = part
	sound:Play()
	game:GetService("Debris"):AddItem(sound, 4)
end

local slowToken,stunToken = {},{}
function Social.RestoreSpeed(player)
	local now=carrying[player]
	local speed=now and (now.FromPlot and STEAL_WALKSPEED or CARRY_WALKSPEED) or NORMAL_WALKSPEED
	if slowToken[player] then speed=math.min(speed,slowToken[player].speed) end
	if stunToken[player] then speed=math.min(speed,STUN_WALKSPEED) end
	setWalkSpeed(player,speed)
end
local function slowPlayer(target, speed, seconds)
	local token = {speed=speed}
	slowToken[target] = token
	Social.RestoreSpeed(target)
	task.delay(seconds, function()
		if slowToken[target] ~= token then return end
		slowToken[target] = nil
		Social.RestoreSpeed(target)
	end)
end

local function today()
	return math.floor(os.time() / 86400)
end

-- Daily quests: 3 different kinds are picked each day. Reward = Gems.
local QUEST_POOL = {
	{ Kind = "Unbox",   Goal = 5,    Reward = 25, Text = "Unbox 5 crates" },
	{ Kind = "Pickup",  Goal = 5,    Reward = 15, Text = "Pick up 5 crates" },
	{ Kind = "Steal",   Goal = 1,    Reward = 40, Text = "Steal something and bring it home", PvP = true },
	{ Kind = "Catch",   Goal = 1,    Reward = 30, Text = "Whack a thief to send loot back", PvP = true },
	{ Kind = "Collect", Goal = 5000, IncomeSeconds = 600, Reward = 20, Text = "Collect cash from your base" },
	{ Kind = "Sell",    Goal = 1,    Reward = 10, Text = "Sell a gem" },
	{ Kind = "Spin",    Goal = 1,    Reward = 10, Text = "Use the Daily Spin" },
}

-- Weekly progress uses a separate pool so existing daily save indices remain valid.
QUEST_POOL.Weekly = {
	{ Kind = "Unbox", Goal = 30, Reward = 125, Text = "Unbox 30 crates" },
	{ Kind = "Pickup", Goal = 30, Reward = 75, Text = "Pick up 30 crates" },
	{ Kind = "Steal", Goal = 5, Reward = 200, Text = "Bring home 5 successful steals", PvP = true },
	{ Kind = "Catch", Goal = 5, Reward = 150, Text = "Stop 5 thieves carrying loot", PvP = true },
	{ Kind = "Collect", Goal = 50000, IncomeSeconds = 3600, Reward = 100, Text = "Collect cash from your base" },
	{ Kind = "Sell", Goal = 8, Reward = 50, Text = "Sell 8 gems" },
	{ Kind = "Spin", Goal = 4, Reward = 50, Text = "Use the Daily Spin 4 times" },
}

-- Shared with the shop's price floor. Read both inventories even before the first income tick.
function QUEST_POOL.ownedIncome(plot, pprof)
	local owned = 0
	for s = 1, plot.Stands do
		if plot.StandGems[s] then owned += Social.RunIncome(plot.StandGems[s],plot.Owner) end
	end
	for _, g in ipairs(pprof.Backpack or {}) do
		if GEMS[g.Id] then owned += Social.RunIncome(g,plot.Owner) end
	end
	owned *= (ownsPass(plot.Owner, "DoubleCash") and DOUBLE_CASH_MULT or 1)
	return owned
end

function QUEST_POOL.describe(def, q)
	if not def.IncomeSeconds then return def.Text end
	local digits = string.format("%.0f", q.Goal or def.Goal)
	local amount = digits:reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", "")
	return "Collect $" .. amount .. " from your base"
end

local function ensureQuests(player)
	local prof = profile[player]
	if not prof then return nil end
	local day = today()
	local monday = day - (day + 3) % 7 -- Unix day zero was Thursday, UTC
	local function roll(pool, startDay)
		local picks, usedKinds, pvpCount = {}, {}, 0
		while #picks < 3 do
			local index = math.random(#pool)
			local def = pool[index]
			-- Different kinds, and at most one quest that needs other players
			if not usedKinds[def.Kind] and not (def.PvP and pvpCount >= 1) then
				usedKinds[def.Kind] = true
				if def.PvP then
					pvpCount += 1
				end
				table.insert(picks, { Pool = index, Progress = 0, Done = false })
			end
		end
		return { Day = startDay, List = picks }
	end
	if not prof.Quests or prof.Quests.Day ~= day then
		prof.Quests = roll(QUEST_POOL, day)
	end
	if not prof.WeeklyQuests or prof.WeeklyQuests.Day ~= monday then
		prof.WeeklyQuests = roll(QUEST_POOL.Weekly, monday)
	end
	-- Store the goal per player. Keep already-started legacy quests at their original amounts.
	local plot = plotOf[player]
	local function lockGoals(quests, pool)
		for _, q in ipairs(quests.List) do
			local def = pool[q.Pool]
			if def and def.IncomeSeconds and not q.Goal then
				if q.Done or q.Progress > 0 then
					q.Goal = def.Goal
				elseif plot and plot.Owner == player then
					local rate = math.max(QUEST_POOL.ownedIncome(plot, prof), prof.PriceIncome or 0)
					q.Goal = math.max(def.Goal, math.ceil(rate * def.IncomeSeconds))
				end
			end
		end
	end
	lockGoals(prof.Quests, QUEST_POOL)
	lockGoals(prof.WeeklyQuests, QUEST_POOL.Weekly)
	return prof.Quests, prof.WeeklyQuests
end

local function questProgress(player, kind, amount)
	local daily, weekly = ensureQuests(player)
	if not daily then return end
	local function advance(quests, pool, label)
		for _, q in ipairs(quests.List) do
			local def = pool[q.Pool]
			if def and def.Kind == kind and not q.Done then
				local goal = q.Goal or def.Goal
				q.Progress = math.min(goal, q.Progress + (amount or 1))
				if q.Progress >= goal then
					q.Done = true
					local gems = getStat(player, "Gems")
					if gems then
						gems.Value += SNOW.gemReward(player, def.Reward)
					end
					shopEvent:FireClient(player, "Notify", label .. " complete: " .. QUEST_POOL.describe(def, q) .. "! +" .. SNOW.gemReward(player, def.Reward) .. " Gems")
				end
			end
		end
	end
	advance(daily, QUEST_POOL, "Quest")
	advance(weekly, QUEST_POOL.Weekly, "Weekly quest")
end

-- Collection: remembers every item you've unboxed; finishing a crate's set pays a bonus
local function markFound(player, gemId, tell)
	local prof = profile[player]
	tell = tell or function(text) shopEvent:FireClient(player, "Notify", text) end
	if not prof then return end
	prof.Found = prof.Found or {}
	if prof.Found[gemId] then return end
	prof.Found[gemId] = true
	local def = GEMS[gemId]
	if not def or def.Exclusive or def.Secret then return end
	prof.CollectionClaimed = prof.CollectionClaimed or {}
	local key = tostring(def.Rarity)
	if prof.CollectionClaimed[key] then return end
	for _, id in ipairs(REGULAR_BY_CRATE[def.Rarity]) do
		if not prof.Found[id] and GEMS[id].Tier ~= "Exotic" then return end -- Exotics are a bonus, not needed
	end
	prof.CollectionClaimed[key] = true
	if def.Rarity==SNOW.Xmas.Tier and cosmetics[player] then
		cosmetics[player].Owned.Lamp_Candy=true
		tell("Candy Cane Lights unlocked! Equip them in the Base Shop.")
	end
	local reward = SNOW.gemReward(player, RARITIES[def.Rarity].GemReward * COLLECTION_REWARD_MULT)
	local gems = getStat(player, "Gems")
	if gems then
		gems.Value += reward
	end
	tell("Collection complete: " .. SNOW.CrateName(RARITIES[def.Rarity]) .. "! +" .. reward .. " Gems")
end

-- First time you get each mutation: a small Gem prize
local MUTATION_FIRST_REWARD = { Shiny = 10, Wet = 10, Golden = 15, Lucky = 15, Frozen = 20, Bloody = 25, Scorched = 30, Rainbow = 50, Zombified = 60 }
local function markMutations(player, gem, tell)
	local prof = profile[player]
	tell = tell or function(text) shopEvent:FireClient(player, "Notify", text) end
	if not prof or not gem or not gem.Mutation then return end
	gem.Mutation=SNOW.UniqueMutations(gem.Mutation)
	if not gem.Mutation then return end
	Social.RecordGem(prof,gem)
	prof.MutationsFound = prof.MutationsFound or {}
	local list = gem.Mutation:split(" ")
	prof.BestMutations = math.max(prof.BestMutations or 0, #list)
	for _, name in ipairs(list) do
		if not prof.MutationsFound[name] then
			prof.MutationsFound[name] = true
			local reward = SNOW.gemReward(player, MUTATION_FIRST_REWARD[name] or 10)
			local gems = getStat(player, "Gems")
			if gems then gems.Value += reward end
			tell("First " .. name .. " gem! +" .. reward .. " Gems")
		end
	end
end

-- Daily login streak (rewards cycle every 7 days; missing a day starts over)
local STREAK_REWARDS = {
	{ Cash = 500 }, { Gems = 20 }, { Cash = 2000 }, { Gems = 50 }, { Crate = 3 }, { Gems = 100 }, { Crate = 4 },
}

local function dailyLogin(player)
	local prof = profile[player]
	if not prof or prof.LastLoginDay == today() then return end
	prof.Streak = (prof.LastLoginDay == today() - 1) and ((prof.Streak or 0) + 1) or 1
	prof.LastLoginDay = today()
	local reward = STREAK_REWARDS[(prof.Streak - 1) % #STREAK_REWARDS + 1]
	local text
	if reward.Cash then
		getStat(player, "Cash").Value += reward.Cash
		text = "$" .. formatNumber(reward.Cash)
	elseif reward.Gems then
		getStat(player, "Gems").Value += SNOW.gemReward(player, reward.Gems)
		text = SNOW.gemReward(player, reward.Gems) .. " Gems"
	elseif reward.Crate then
		table.insert(prof.PendingCrates, reward.Crate)
		text = "a " .. RARITIES[reward.Crate].Name .. " crate"
	end
	shopEvent:FireClient(player, "Notify", "Day " .. prof.Streak .. " login reward: " .. text .. "! Come back tomorrow for more")
end

------------------------------------------------------------------
-- CARRYING (crates and stolen loot ride on your head)
------------------------------------------------------------------
local function startCarry(player, carry, part)
	local root = getRoot(player)
	if not root then
		part:Destroy()
		return false
	end
	-- Give the character an explicit carry offset, including for freshly dug crates
	-- whose model welds have never been active in Workspace.
	local anchor=root
	local offset=CFrame.new(0,4.5,0)
	if carry.Kind=="Crate" then
		local c=player.Character
		local torso=c:FindFirstChild("UpperTorso") or c:FindFirstChild("Torso")
		local head=c:FindFirstChild("Head")
		if torso and head then
			anchor=torso
			offset=CFrame.new(0,torso.Size.Y*.5+head.Size.Y+part.Size.Y*.5+.15,0)
		end
	end
	part.Parent = nil
	part.Anchored = false
	part.CanCollide = false
	part.Massless = true
	part.CFrame = anchor.CFrame * offset
	for _, piece in ipairs(part:GetChildren()) do
		if piece:IsA("BasePart") then
			local joint = piece:FindFirstChildOfClass("Weld")
			if joint and joint.Part0 == part and joint.Part1 == piece then
				piece.CFrame = part.CFrame * joint.C0 * joint.C1:Inverse()
			end
		end
	end
	local weld = Instance.new("Weld")
	weld.Name = "CarryWeld"
	weld.C0 = offset
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part
	part.Parent = player.Character

	carry.Part = part
	carrying[player] = carry
	if carry.Kind=="Crate" then Social.Onboard(player,2) end
	if carry.Kind=="Crate" and player.Character then
		local hum=player.Character:FindFirstChildOfClass("Humanoid")
		if hum then hum:UnequipTools() end
	end
	player:SetAttribute("CrateCarryMode", carry.Kind == "Crate" and (carry.FromPlot and "Stolen" or "Held") or nil)
	Social.RestoreSpeed(player)
	if carry.FromPlot then
		refreshSign(carry.FromPlot)
		-- Alarm for the owner, wherever they are
		local victim = carry.FromPlot.Owner
		if victim then
			shopEvent:FireClient(victim, "StealAlert", { Thief = player.UserId, ThiefName = player.DisplayName, Item = Social.LootName(carry) })
		end
	end
	if carry.FromPlot then shopEvent:FireClient(player, "HeistStarted", {}) end
	return true
end

-- lost = the loot did not make it to the thief's base
local function endCarry(player, lost)
	local carry = carrying[player]
	carrying[player] = nil
	player:SetAttribute("CrateCarryMode", nil)
	if carry and carry.Part then
		carry.Part:Destroy()
	end
	if carry and carry.FromPlot and carry.FromPlot.Owner then
		shopEvent:FireClient(carry.FromPlot.Owner, "StealEnded", { Thief = player.UserId, Saved = lost == true })
	end
	if carry and carry.FromPlot then shopEvent:FireClient(player, "HeistEnded", { Lost = lost == true }) end
	Social.RestoreSpeed(player)
	return carry
end

-- Puts stolen loot back in the victim's base (if they still own it)
local function returnStolen(carry)
	local plot = carry.FromPlot
	if not plot or not plot.Owner or plot.Owner.UserId ~= carry.VictimId then
		return false
	end
	if carry.Kind == "Gem" then
		local slot = carry.FromSlot
		if slot > plot.Stands or plot.StandGems[slot] then
			slot = firstFreeStand(plot)
		end
		if not slot then
			-- stands full: it waits for a free stand / the backpack instead of being lost
			local prof = profile[plot.Owner]
			if not prof then return false end
			table.insert(prof.PendingGems, carry.Gem)
			processPending(plot)
			refreshSign(plot)
			return true
		end
		plot.StandGems[slot] = carry.Gem
		showStandGem(plot, slot)
	else
		-- Came from the stash? Put it back there if the spot is still free
		if carry.FromStash and plot.StashOf then
			local stash = plot.StashOf()
			if stash and stash[carry.FromStash] == 0 then
				plot.SetStash(carry.FromStash,carry.Rarity,carry.RewardPaid)
				plot.UpdateStash()
				refreshSign(plot)
				return true
			end
		end
		local slot = carry.FromSlot
		if carry.FromStash or not benchUnlocked(plot, slot) or plot.Benches[slot] then
			slot = firstFreeBench(plot)
		end
		if not slot then
			-- workbenches full: the crate waits for one, keeping the time it had left
			local prof = profile[plot.Owner]
			if not prof then return false end
			local left = carry.EndsAt and math.max(0, carry.EndsAt - os.time()) or nil
			table.insert(prof.PendingCrates,{Rarity=carry.Rarity,Seconds=left,RewardPaid=carry.RewardPaid})
			refreshSign(plot)
			return true
		end
		plot.Benches[slot] = { Rarity = carry.Rarity, RewardPaid=carry.RewardPaid, Duration=carry.Duration, EndsAt = carry.EndsAt }
		updateBench(plot, slot)
	end
	refreshSign(plot)
	return true
end

-- Drops whatever a player carries. Stolen loot goes back to its owner.
local function dropCarry(player)
	local carry = endCarry(player, true)
	if carry and carry.FromPlot then
		if returnStolen(carry) then
			Social.TellVictim(carry, "You got your " .. Social.LootName(carry) .. " back!")
		end
	end
end

------------------------------------------------------------------
-- STEALING
------------------------------------------------------------------
local function canStealFrom(thief, plot)
	if not plot.Owner or thief == plot.Owner or not plotOf[thief] then return false end
	if not isLocked(plot) then return true end
	local root = getRoot(thief)
	if not root or not insideBase(plot, root.Position) then return false end
	local height = plot.BaseCFrame:PointToObjectSpace(root.Position).Y
	return height >= 1 and height < (plot.InteriorTop or 1 + FLOOR_HEIGHT)
end

local function freeStealGem(thief, plot, i)
	local gem = plot.StandGems[i]
	if not gem or SNOW.Unrevealed[gem] or carrying[thief] or not canStealFrom(thief, plot) then return end
	if GEMS[gem.Id].NoSteal then return end
	Social.Onboard(thief,7)
	if not firstFreeStand(plotOf[thief]) and not backpackRoom(thief) then
		shopEvent:FireClient(thief, "Notify", "Your stands and backpack are full")
		return
	end
	if not getRoot(thief) then return end

	plot.StandGems[i] = nil
	showStandGem(plot, i)
	local part = makeGemPart(gem, CFrame.new(), nil)
	startCarry(thief, { Kind = "Gem", Gem = gem, FromPlot = plot, FromSlot = i, VictimId = plot.Owner.UserId }, part)
end

local function freeStealCrate(thief, plot, i)
	local state = plot.Benches[i]
	if not state or state.StoreTicket or state.Opening or carrying[thief] or not canStealFrom(thief, plot) then return end
	if not getRoot(thief) then return end

	Social.Onboard(thief,7)
	plot.Benches[i] = nil
	updateBench(plot, i)
	local part = makeCratePart(state.Rarity, nil)
	startCarry(thief, {
		Kind = "Crate", Rarity = state.Rarity, EndsAt = state.EndsAt, RewardPaid=state.RewardPaid, Duration=state.Duration,
		FromPlot = plot, FromSlot = i, VictimId = plot.Owner.UserId,
	}, part)
end

-- Instant (paid) steals
local function paidTargetValid(thief, p)
	local plot, myPlot = p.Plot, plotOf[thief]
	if not p.Target or not profile[thief] or not myPlot or not canStealFrom(thief, plot)
		or plot.Owner.UserId ~= p.VictimId then return false end
	if p.Kind == "Gem" then
		local gem = plot.StandGems[p.Slot]
		return gem == p.Target and not SNOW.Unrevealed[gem] and not GEMS[gem.Id].NoSteal
			and (firstFreeStand(myPlot) ~= nil or backpackRoom(thief))
	end
	if p.Stash then
		if (plot.StoreStash and plot.StoreStash[p.Slot]) or plot.StashOf()[p.Slot] ~= p.Target or p.Target == 0 or plot.StashCrates[p.Slot] ~= p.Visual then return false end
	else
		if plot.Benches[p.Slot] ~= p.Target or p.Target.StoreTicket or p.Target.Opening then return false end
	end
	return firstFreeBench(myPlot) ~= nil or myPlot.FreeStash() ~= nil
end

local function grantPaidSteal(thief, p)
	if not paidTargetValid(thief, p) then return false end
	local plot, myPlot = p.Plot, plotOf[thief]
	local what = p.Kind == "Gem" and { Kind = "Gem", Gem = plot.StandGems[p.Slot] } or { Kind = "Crate", Rarity = p.Stash and p.Target or p.Target.Rarity }
	if p.Kind~="Gem" then what.RewardPaid=if p.Stash then plot.StashPaid(p.Slot) else p.Target.RewardPaid end
	Social.TellVictim({ FromPlot = plot, VictimId = p.VictimId }, thief.DisplayName .. " instantly stole your " .. Social.LootName(what) .. "!")
	if p.Kind == "Gem" then
		local gem = plot.StandGems[p.Slot]
		plot.StandGems[p.Slot] = nil
		showStandGem(plot, p.Slot)
		gem.Fav = nil -- a stolen gem isn't the thief's favorite
		local slot = firstFreeStand(myPlot)
		if slot then
			myPlot.StandGems[slot] = gem
			Social.TryGroupOffer(thief,true)
			showStandGem(myPlot, slot)
		else
			local prof = profile[thief]
			prof.Backpack = prof.Backpack or {}
			table.insert(prof.Backpack, gem)
		end
	else
		local slot = firstFreeBench(myPlot)
		if p.Stash then
			plot.SetStash(p.Slot,0)
			plot.UpdateStash()
		else
			plot.Benches[p.Slot] = nil
			updateBench(plot, p.Slot)
		end
		if slot then
			myPlot.Benches[slot] = p.Stash and {Rarity=what.Rarity,RewardPaid=what.RewardPaid, EndsAt=os.time()+unboxTime(myPlot,what.Rarity)} or p.Target
			updateBench(myPlot, slot)
		else
			myPlot.SetStash(myPlot.FreeStash(),what.Rarity,what.RewardPaid)
			myPlot.UpdateStash()
		end
	end
	refreshSign(plot)
	refreshSign(myPlot)
	return true
end

local function requestPaidSteal(thief, plot, kind, slot, stash)
	if not canStealFrom(thief, plot) then return end
	local p = { Kind = kind, Plot = plot, Slot = slot, VictimId = plot.Owner.UserId, Stash = stash }
	if stash then
		p.Target = plot.StashOf()[slot]
		p.Visual = plot.StashCrates[slot]
	elseif kind == "Gem" then p.Target = plot.StandGems[slot]
	else p.Target = plot.Benches[slot] end
	if not paidTargetValid(thief, p) then
		shopEvent:FireClient(thief, "Notify", "Target unavailable or no free space at your base")
		return
	end

	Social.Onboard(thief,7)
	-- Use a saved credit first (from an earlier purchase that couldn't be delivered)
	local creditAttr = kind .. "StealCredits"
	local credits = thief:GetAttribute(creditAttr) or 0
	if credits > 0 then
		if grantPaidSteal(thief, p) then
			thief:SetAttribute(creditAttr, credits - 1)
		end
		return
	end

	local productId = kind == "Gem" and STEAL_GEM_PRODUCT_ID or STEAL_CRATE_PRODUCT_ID
	if productId == 0 then return end
	pendingPaid[thief] = pendingPaid[thief] or {}
	pendingPaid[thief][kind] = p
	MarketplaceService:PromptProductPurchase(thief, productId)
end

------------------------------------------------------------------
-- WORKBENCH (owner)
------------------------------------------------------------------
-- Disguise and outcome stay on the server. Re-dropping the same crate never rolls again.
function SNOW.HiddenDrop(tier)
	if tier<1 or tier>6 or math.random(999)~=1 then return nil end
	local roll=math.random(100)
	return roll<=80 and "WreckedCrate" or roll<=99 and "Mimic" or "SuspiciousCrate"
end

function SNOW.RevealHome(player,plot,carry)
	if not carry.HiddenDrop or carrying[player]~=carry or not plot or plot.Owner~=player then return false end
	local prof=profile[player]
	if not prof or not saveAllowed[player] then return false end
	local chances=eventMutationChances(carry.Rarity) or {}
	if prof.Boosts and (prof.Boosts.Clover or 0)>os.time() then chances.Lucky=.1 end
	local gem=SNOW.WithMutations(carry.HiddenDrop,mutationMultFor(player),chances)
	if gem.Mutation and gem.Mutation:find("Festive",1,true) then
		shopEvent:FireClient(player,"Notify",(GEMS[gem.Id].DisplayName or gem.Id).." is feeling festive!")
	end
	local prize=gemName(gem)
	local message=player.Name.." brought home a suspicious crate... out popped a "..prize.."!"
	if gem.Id=="SuspiciousCrate" then
		message=player.Name.." cracked open a suspicious crate at home... out popped a SECRET "..prize.."!"
	end
	table.insert(prof.PendingGems,gem)
	endCarry(player)
	markFound(player,gem.Id)
	markMutations(player,gem)
	if gem.Id=="SuspiciousCrate" then titleHooks.unlock(player,"Secret") end
	announceEvent:FireAllClients("",message,"Suspicious")
	if not firstFreeStand(plot) and not backpackRoom(player) then
		shopEvent:FireClient(player,"Notify",prize.." saved! Free a stand or backpack slot to receive it.")
	end
	processPending(plot)
	return true
end

local function onBench(plot, i, player, auto)
	if player ~= plot.Owner or not benchUnlocked(plot, i) then return end
	local state = plot.Benches[i]

	if not state then
		-- Place the crate you're carrying (picked up or stolen)
		local carry = carrying[player]
		if not carry or carry.Kind ~= "Crate" then return end
		if carry.HiddenDrop then SNOW.RevealHome(player,plot,carry) return end
		endCarry(player)
		plot.Benches[i] = {
			RewardPaid=carry.RewardPaid, Rarity = carry.Rarity,
			Duration=carry.Duration, EndsAt = carry.EndsAt or (os.time() + unboxTime(plot, carry.Rarity)),
		}
		Social.Onboard(player,3)
		updateBench(plot, i)
		do -- turn READY the moment the timer ends, not on the next one-second check
			local placed=plot.Benches[i]
			local wait=placed.EndsAt-DateTime.now().UnixTimestampMillis/1000
			if wait<60 then
				task.delay(math.max(0,wait)+.03,function()
					if plot.Benches[i]==placed and plot.Owner==player then updateBench(plot,i) end
				end)
			end
		end
		if carry.FromPlot then
			refreshSign(carry.FromPlot)
			Social.TellVictim(carry, player.DisplayName .. " stole your " .. Social.LootName(carry) .. "!")
			-- A stolen crate made it home
			local prof = profile[player]
			if prof then
				prof.Steals = (prof.Steals or 0) + 1
			end
			questProgress(player, "Steal")
		end
		return
	end

	if os.time() < state.EndsAt or state.Opening then return end
	if not firstFreeStand(plot) and not backpackRoom(player) then return end

	-- Open it: the crate shakes, bursts, then the gem appears on a stand
	state.Opening = true
	task.spawn(function()
		local crate = plot.BenchCrates[i]
		if crate then
			local home = crate.CFrame
			crate:SetAttribute("Opening",true)
			if not auto then shopEvent:FireClient(player, "CrateOpening", { Crate = crate, Rarity = state.Rarity, First = (profile[player] and profile[player].Unboxed or 0) < 3 }) end
			for k = 1, 11 do -- harder and harder
				local tilt = (k % 2 == 0 and 1 or -1) * (3 + k * 1.3)
				crate.CFrame = home * CFrame.new(0, k * 0.07, 0) * CFrame.Angles(math.rad(tilt * 0.4), 0, math.rad(tilt))
				if k % 3 == 1 then playSound(crate, SOUNDS.Click, 0.35, 0.7 + k * 0.06) end
				task.wait(0.075)
				if plot.Benches[i] ~= state or plot.Owner ~= player then return end
			end
			crate.CFrame = home
			-- Burst on a separate part so it survives the crate disappearing
			local burstPart = makePart({ Name = "Burst", Size = Vector3.new(1, 1, 1), CFrame = home,
				Transparency = 1, CanCollide = false, Parent = plot.Model })
			local burst = Instance.new("ParticleEmitter")
			burst.Color = ColorSequence.new(RARITIES[state.Rarity].Color)
			burst.LightEmission = 1
			burst.Speed = NumberRange.new(12, 20)
			burst.SpreadAngle = Vector2.new(180, 180)
			burst.Lifetime = NumberRange.new(0.5, 0.8)
			burst.Rate = 0
			burst.Parent = burstPart
			burst:Emit(40)
			playSound(burstPart, SOUNDS.Unbox, 0.8)
			game:GetService("Debris"):AddItem(burstPart, 2)
		end
		task.wait(0.1)

		-- Things may have changed while it shook
		if plot.Benches[i] ~= state or plot.Owner ~= player then return end
		local slot = firstFreeStand(plot)
		if not slot and not backpackRoom(player) then
			state.Opening = nil
			if crate and crate.Parent then crate:SetAttribute("Opening",nil) end
			return
		end

		local gems = getStat(player, "Gems")
		local prof=profile[player]
		if not prof then return end
		local poolTier=RARITIES[state.Rarity].Golden and 13 or state.Rarity
		local gem
		local ticket=state.StoreTicket
		if ticket then
			local index=table.find(prof.StoreMythics or {},ticket)
			if not index then return end
			gem=rollGem(ticket.Tier,ticket.Luck,ticket.Mutation,nil,ticket.Secret,ticket.Index)
			table.remove(prof.StoreMythics,index)
			prof.StoreMythicRevision=(prof.StoreMythicRevision or 0)+1
			if gems then gems.Value+=ticket.Gems end
		else
			if gems and state.RewardPaid and not RARITIES[state.Rarity].Merchant then
				local reward=RARITIES[state.Rarity].GemReward
				if isVip(player) then reward=math.floor(reward*VIP_GEM_MULT) end
				gems.Value+=SNOW.gemReward(player,reward)
			end
			local chances=eventMutationChances(state.Rarity) or {}
			if prof.Boosts and (prof.Boosts.Clover or 0)>os.time() then chances.Lucky=.1 end
			local extra=next(chances) and chances or nil
			local early=not state.RewardPaid and not RARITIES[state.Rarity].Golden and SNOW.StarterRare(prof,poolTier)
			if early then
				gem=SNOW.WithMutations(early,mutationMultFor(player),extra)
			else
				gem=rollGem(poolTier,luckFor(player),mutationMultFor(player),extra,nil,Social.IndexBonus(player,poolTier))
			end
		end
		-- Your very first gem is always at least Shiny
		if (prof.Unboxed or 0)==0 and not ticket and not gem.Mutation then gem.Mutation="Shiny" end
		if RARITIES[state.Rarity].Golden then
			local list=gem.Mutation and gem.Mutation:split(" ") or {}
			if not table.find(list,"Golden") then
				-- Guaranteed Golden preserves every existing mutation.
				table.insert(list,1,"Golden")
				gem.Mutation=table.concat(list," ")
			end
		end
		-- Rewards are given right away; the messages about them wait for the reveal
		local later={}
		local function tell(text) table.insert(later,text) end
		for id,earned in pairs({Secret=GEMS[gem.Id].Secret=="Secret",ChristmasMiracle=gem.Id=="NorthStar"}) do
			if earned and not (prof.Titles and prof.Titles[id]) then
				titleHooks.unlock(player,id,true)
				tell("New title unlocked! Equip it in Menu > Titles")
			end
		end
		if gem.Mutation and gem.Mutation:find("Festive",1,true) then
			tell((GEMS[gem.Id].DisplayName or gem.Id).." is feeling festive!")
		end
		-- The opener sees a spinning reel that lands on what they got
		do
			local d = GEMS[gem.Id]
			local spot = plot.BenchParts[i].Position
			local token = SNOW.queueReveal(player, plot, slot, gem, function()
				if player.Parent then
					for _,text in ipairs(later) do shopEvent:FireClient(player,"Notify",text) end
				end
				if d.Secret then
					shopEvent:FireAllClients("SecretSky",{Kind=d.Secret,Position=spot,UserId=player.UserId,Finder=player.DisplayName})
				end
				-- Tell the whole server about Secrets, Exotics and stacked mutations (2+) on Legendary,
				-- Mythic or Celestial gems. Chat only, see GemAnnouncer.
				local stacked = gem.Mutation ~= nil and gem.Mutation:find(" ") ~= nil
				local bigStack = stacked and (d.Rarity == 5 or d.Rarity == 6 or d.Rarity == 9)
				if Social.IsDiscovery(gem.Id) and Social.BroadcastDiscovery then
					Social.BroadcastDiscovery(player.Name,gem)
				elseif d.Secret or bigStack or d.Tier == "Exotic" then
					announceEvent:FireAllClients(player.Name, gemName(gem), d.Secret or (d.Tier == "Exotic" and "Exotic") or "Mutation")
				end
			end)
			shopEvent:FireClient(player, "UnboxReel", { RevealToken = token, Rarity = RARITIES[poolTier].Page, Name = d.DisplayName or gem.Id,
				Mutation = gem.Mutation, Color = d.Color:ToHex(), Secret = d.Secret, Tier = d.Tier, Income = gemIncome(gem),
				Model = Social.GemParts(gem), First = (prof.Unboxed or 0) == 0 })
		end
		if slot then
			plot.StandGems[slot] = gem
		else
			prof.ReelBackpack=prof.ReelBackpack or {}
			table.insert(prof.ReelBackpack,gem)
		end
		plot.Benches[i] = nil
		Social.Onboard(player,4)
		if slot then Social.TryGroupOffer(player,true) end
		Social.RecordGem(prof,gem,"pull")
		markFound(player, gem.Id, tell)
		markMutations(player, gem, tell)
		Social.CountOpening()
		questProgress(player, "Unbox")
		local prof = profile[player]
		if prof then
			prof.Unboxed = (prof.Unboxed or 0) + 1
			-- One time: the 5th crate ever opened earns a free Epic crate that opens in 10 seconds
			if prof.Unboxed == 5 and not prof.StarterEpic then
				prof.StarterEpic = true
				table.insert(prof.PendingCrates, 1, { Rarity = 4, Seconds = 10 })
				tell("FREE EPIC CRATE! It lands on your next free workbench")
			end
		end
		if titleHooks.onBigAction then
			titleHooks.onBigAction(player, state.Rarity == BLOOD_TIER and "BloodCrate" or state.Rarity == SNOW.Tier and "SnowCrate"
				or state.Rarity == SNOW.HN.Tier and "HighNoonCrate" or "Unbox")
		end

		if slot then
			showStandGem(plot, slot)
		end
		updateBench(plot, i)
		refreshSign(plot)
		Social.FillMythics(plot)
	end)
end

------------------------------------------------------------------
-- BUILD A BASE
------------------------------------------------------------------
local function buildPlot(index)
	-- Place the base on a ring, facing the island center.
	-- In "local" coordinates: -Z is the front (door side, toward the center).
	local angle = (index - 1) * (2 * math.pi / PLOT_COUNT)
	local position = Vector3.new(math.cos(angle) * PLOT_RADIUS, 0, math.sin(angle) * PLOT_RADIUS)
	local base = CFrame.lookAt(position, Vector3.new(0, 0, 0))
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end

	local W, D, H = 80, 64, 14       -- width, depth, wall height
	local wallY = 1 + H / 2
	local gap = 10                   -- door width
	local segW = (W - gap) / 2
	local wallColor = Color3.fromRGB(95, 110, 140)
	local stoneColor = Color3.fromRGB(70, 70, 78)

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model.Parent = world

	local plot = {
		Index = index,
		Model = model,
		Owner = nil,
		BaseCFrame = base,
		Width = W,
		Depth = D,
		Prompts = {},
		Trims = {},
		Walls = {},
		Lanterns = {}, PathLamps = {},
		StandParts = {},
		StandCaps = {},
		StandVisuals = {},
		SellPrompts = {},
		StealPrompts = {},
		PaidStealPrompts = {},
		BenchParts = {},
		BenchLabels = {},
		BenchPrompts = {},
		BenchStealPrompts = {},
		BenchPaidPrompts = {},
		BenchInstantPrompts = {},
		BenchCrates = {},
	}
	resetPlotState(plot)

	local function prompt(parent, text, hold, audience)
		local p = makePrompt(parent, text, hold, audience)
		if audience == "Others" and text:find("Steal", 1, true) then p:SetAttribute("IsSteal", true) end
		if audience == "Others" then
			-- Steal prompts always show when you're close, even if another E prompt is nearby
			p.Exclusivity = Enum.ProximityPromptExclusivity.AlwaysShow
		end
		table.insert(plot.Prompts, p)
		return p
	end

	-- Foundation and floor
	makePart({ Name = "Foundation", Size = Vector3.new(W + 8, 0.8, D + 8), CFrame = at(0, 0.4, 0),
		Color = stoneColor, Material = Enum.Material.Slate, Parent = model })
	plot.Floor = makePart({ Name = "Floor", Size = Vector3.new(W, 1, D), CFrame = at(0, 0.5, 0),
		Color = Color3.fromRGB(160, 125, 90), Material = Enum.Material.WoodPlanks, Parent = model })
	plot.Carpet = makePart({ Name = "Carpet", Size = Vector3.new(6, 0.1, D - 14), CFrame = at(0, 1.05, -7),
		Color = Color3.fromRGB(150, 30, 40), Material = Enum.Material.Fabric, Parent = model })

	-- Walls with a trim on top (trim turns gold when the base is claimed)
	local function wall(name, size, cf)
		table.insert(plot.Walls, makePart({ Name = name, Size = size, CFrame = cf, Color = wallColor, Material = Enum.Material.Brick, Parent = model }))
		local trim = makePart({ Name = name .. "Trim", Size = Vector3.new(size.X + 0.8, 1, size.Z + 0.8),
			CFrame = cf * CFrame.new(0, size.Y / 2 + 0.5, 0), Material = Enum.Material.SmoothPlastic, Parent = model })
		table.insert(plot.Trims, trim)
	end
	wall("BackWall", Vector3.new(W, H, 1), at(0, wallY, D / 2))
	wall("LeftWall", Vector3.new(1, H, D), at(-W / 2, wallY, 0))
	wall("RightWall", Vector3.new(1, H, D), at(W / 2, wallY, 0))
	wall("FrontWallL", Vector3.new(segW, H, 1), at(-(gap / 2 + segW / 2), wallY, -D / 2))
	wall("FrontWallR", Vector3.new(segW, H, 1), at(gap / 2 + segW / 2, wallY, -D / 2))

	-- Corner towers with lanterns
	for _, corner in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		local cx, cz = corner[1] * W / 2, corner[2] * D / 2
		plot.Towers = plot.Towers or {}
		table.insert(plot.Towers, makePart({ Name = "Tower", Size = Vector3.new(4, H + 5, 4), CFrame = at(cx, (H + 5) / 2 + 1, cz),
			Color = stoneColor, Material = Enum.Material.Cobblestone, Parent = model }))
		local lantern = makePart({ Name = "Lantern", Size = Vector3.new(2, 2, 2), CFrame = at(cx, H + 7, cz),
			Color = Color3.fromRGB(255, 200, 120), Material = Enum.Material.Neon, Parent = model })
		addLight(lantern, Color3.fromRGB(255, 200, 120), 24)
		table.insert(plot.Lanterns, lantern)
	end
	-- Towers grow with the base: with Floor 2/3 open they run up to the top floor
	-- (otherwise their tops poke through the upper floor in the corners)
	plot.UpdateTowers = function(topFloor)
		local floorBase = 1 + (topFloor - 1) * FLOOR_HEIGHT -- same as floorTop()
		local height = (floorBase - 1) + H + 5
		for k, tower in ipairs(plot.Towers) do
			local corner = ({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } })[k]
			local cx, cz = corner[1] * W / 2, corner[2] * D / 2
			tower.Size = Vector3.new(4, height, 4)
			tower.CFrame = at(cx, 1 + height / 2, cz)
			if plot.Lanterns[k] then
				plot.Lanterns[k].CFrame = at(cx, floorBase + H + 6, cz)
			end
		end
	end

	-- Archway over the door
	for _, side in ipairs({ -1, 1 }) do
		-- sits on the outside of the wall only (it used to poke through to the inside face)
		makePart({ Name = "ArchPillar", Size = Vector3.new(2, H + 3, 2), CFrame = at(side * (gap / 2 + 1), (H + 3) / 2 + 1, -D / 2 - 1.05),
			Color = stoneColor, Material = Enum.Material.Cobblestone, Parent = model })
	end
	local arch = makePart({ Name = "ArchTop", Size = Vector3.new(gap + 6, 2, 2.4), CFrame = at(0, H + 4, -D / 2 - 1.25),
		Material = Enum.Material.SmoothPlastic, Parent = model })
	table.insert(plot.Trims, arch)

	plot.Door = makePart({ Name = "Door", Size = Vector3.new(gap, H, 1), CFrame = at(0, wallY, -D / 2),
		Color = Color3.fromRGB(110, 70, 40), Material = Enum.Material.Wood, Parent = model })

	-- Owner-only door collision (see ownerGroupFor)
	local doorGroup = "Door" .. index
	if not PhysicsService:IsCollisionGroupRegistered(doorGroup) then
		PhysicsService:RegisterCollisionGroup(doorGroup)
	end
	plot.Door.CollisionGroup = doorGroup

	-- Sign above the door
	-- in front of the wall, so a second floor doesn't hide it
	local sign = makePart({ Name = "Sign", Size = Vector3.new(1, 1, 1), CFrame = at(0, H + 6, -D / 2 - 4),
		Transparency = 1, CanCollide = false, Parent = model })
	plot.SignLabel = addLabel(sign, "", 320, 100, 2)
	sign.BillboardGui.MaxDistance = 160

	-- Path to the center plaza, with lamp posts
	local pathStart = D / 2 + 4
	local pathEnd = PLOT_RADIUS - 22
	plot.PathPart = makePart({ Name = "Path", Size = Vector3.new(10, 0.3, pathEnd - pathStart), CFrame = at(0, 0.15, -(pathStart + pathEnd) / 2),
		Color = Color3.fromRGB(140, 135, 125), Material = Enum.Material.Cobblestone, Parent = model })
	for z = pathStart + 12, pathEnd - 5, 30 do
		for _, side in ipairs({ -1, 1 }) do
			makePart({ Name = "LampPost", Size = Vector3.new(0.6, 9, 0.6), CFrame = at(side * 7, 4.5, -z),
				Color = Color3.fromRGB(40, 40, 45), Material = Enum.Material.Metal, Parent = model })
			table.insert(plot.PathLamps, at(side*7,9,-z)*CFrame.Angles(0,side*.38,0))
		end
	end

	-- Bushes outside the front
	for _, x in ipairs({ -W / 2 + 6, -gap / 2 - 8, gap / 2 + 8, W / 2 - 6 }) do
		makePart({ Name = "Bush", Shape = Enum.PartType.Ball, Size = Vector3.new(5, 5, 5), CFrame = at(x, 2, -D / 2 - 6),
			Color = Color3.fromRGB(50, 120, 55), Material = Enum.Material.Grass, Parent = model })
	end

	-- Outside: claim pad and door button
	plot.ClaimPad = makePart({ Name = "ClaimPad", Size = Vector3.new(6, 0.4, 6), CFrame = at(-11, 0.4, -D / 2 - 12),
		Color = GREEN, Material = Enum.Material.Neon, Parent = model })
	addLabel(plot.ClaimPad, "CLAIM BASE")

	local doorBtnOut = makePart({ Name = "DoorButtonOutside", Size = Vector3.new(4, 0.4, 4), CFrame = at(11, 0.4, -D / 2 - 12),
		Color = RED, Material = Enum.Material.Neon, Parent = model })

	-- Inside: door button and collect pad
	local doorBtnIn = makePart({ Name = "DoorButtonInside", Size = Vector3.new(4, 0.4, 4), CFrame = at(10, 1.2, -D / 2 + 5),
		Color = RED, Material = Enum.Material.Neon, Parent = model })
	plot.DoorLabels = { addLabel(doorBtnOut, ""), addLabel(doorBtnIn, "") }

	-- Like sign outside: visitors can like the base once a day
	makePart({ Name = "LikePost", Size = Vector3.new(0.5, 4, 0.5), CFrame = at(-24, 2, -D / 2 - 5),
		Color = Color3.fromRGB(90, 65, 45), Material = Enum.Material.Wood, Parent = model })
	local likeBoard = makePart({ Name = "LikeSign", Size = Vector3.new(6, 3, 0.4), CFrame = at(-24, 5, -D / 2 - 5),
		Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.WoodPlanks, Parent = model })
	-- text printed on the sign's face (towards the plaza)
	local likeGui = Instance.new("SurfaceGui")
	likeGui.Face = Enum.NormalId.Front
	likeGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	likeGui.PixelsPerStud = 50
	likeGui.LightInfluence = 0.3
	likeGui.MaxDistance = 90
	likeGui.Parent = likeBoard
	plot.LikeLabel = Instance.new("TextLabel")
	plot.LikeLabel.Size = UDim2.fromScale(1, 1)
	plot.LikeLabel.BackgroundTransparency = 1
	plot.LikeLabel.TextColor3 = Color3.fromRGB(255, 235, 190)
	plot.LikeLabel.TextStrokeTransparency = 0.4
	plot.LikeLabel.Font = Enum.Font.GothamBlack
	plot.LikeLabel.TextScaled = true
	plot.LikeLabel.Text = ""
	plot.LikeLabel.Parent = likeGui
	local likePad = Instance.new("UIPadding")
	likePad.PaddingLeft = UDim.new(0, 12)
	likePad.PaddingRight = UDim.new(0, 12)
	likePad.PaddingTop = UDim.new(0, 10)
	likePad.PaddingBottom = UDim.new(0, 10)
	likePad.Parent = plot.LikeLabel
	plot.LikePrompt = prompt(likeBoard, "Like base", 0.5, "Others")
	plot.LikePrompt.Triggered:Connect(function(player)
		local owner = plot.Owner
		if not owner or owner == player then return end
		local prof, ownerProf = profile[player], profile[owner]
		if not prof or not ownerProf then return end
		prof.LikedDay = prof.LikedDay or {}
		local key = tostring(owner.UserId)
		if prof.LikedDay[key] == today() then
			shopEvent:FireClient(player, "Notify", "You already liked this base today")
			return
		end
		prof.LikedDay[key] = today()
		ownerProf.Likes = (ownerProf.Likes or 0) + 1
		plot.LikeLabel.Text = Social.BaseLikeText(owner.DisplayName, ownerProf.Likes)
		shopEvent:FireClient(player, "Notify", "You liked " .. owner.DisplayName .. "'s base!")
		shopEvent:FireClient(owner, "Notify", player.DisplayName .. " liked your base!")
	end)

	local collectPad = makePart({ Name = "CollectPad", Size = Vector3.new(7, 0.4, 7), CFrame = at(28, 1.2, -16),
		Color = Color3.fromRGB(255, 210, 60), Material = Enum.Material.Neon, Parent = model })
	addLabel(collectPad, "COLLECT CASH")

	-- Display stands: two rows either side of the carpet
	-- { x, z, floor height } (floor height 1 = ground floor)
	local floor2, floor3, floor4 = 1 + FLOOR_HEIGHT, 1 + FLOOR_HEIGHT * 2, 1 + FLOOR_HEIGHT * 3
	local standSpots = {
		{ -9, 8 }, { 9, 8 }, { -21, 8 }, { 21, 8 },
		{ -9, -8 }, { 9, -8 }, { -21, -8 }, { 21, -8 },
		{ -9, 8, floor2 }, { 9, 8, floor2 }, { -21, 8, floor2 }, { 21, 8, floor2 }, { -9, -8, floor2 }, { 9, -8, floor2 }, { -21, -8, floor2 }, { 21, -8, floor2 },
		{ -9, 8, floor3 }, { 9, 8, floor3 }, { -21, 8, floor3 }, { 21, 8, floor3 }, { -9, -8, floor3 }, { 9, -8, floor3 }, { -21, -8, floor3 }, { 21, -8, floor3 },
		{ -9, 8, floor4 }, { 9, 8, floor4 }, { -21, 8, floor4 }, { 21, 8, floor4 }, { -9, -8, floor4 }, { 9, -8, floor4 }, { -21, -8, floor4 }, { 21, -8, floor4 },
	}
	for i, spot in ipairs(standSpots) do
		local stand = makePart({ Name = "Stand" .. i, Size = Vector3.new(4, 3, 4), CFrame = at(spot[1], (spot[3] or 1) + 1.5, spot[2]),
			Color = Color3.fromRGB(60, 60, 70), Material = Enum.Material.Marble, Parent = model })
		plot.StandCaps[i] = makePart({ Name = "StandCap" .. i, Size = Vector3.new(4.6, 0.5, 4.6), CFrame = at(spot[1], (spot[3] or 1) + 3.25, spot[2]),
			Color = GOLD, Material = Enum.Material.Metal, Parent = model })
		plot.StandParts[i] = stand

		local sell = prompt(stand, "Sell", 1, "Owner")
		local stash = prompt(stand, "Pick up", 0.5, "Owner")
		stash.KeyboardKeyCode = Enum.KeyCode.R
		stash.GamepadKeyCode = Enum.KeyCode.ButtonX
		stash.MaxActivationDistance = 8
		stash.UIOffset = Vector2.new(0, 80) -- sits under the Sell prompt instead of on top of it
		plot.StashPrompts = plot.StashPrompts or {}
		plot.StashPrompts[i] = stash
		stash.Triggered:Connect(function(player)
			local gem = plot.StandGems[i]
			if not gem or SNOW.Unrevealed[gem] or player ~= plot.Owner then return end
			if not backpackRoom(player) then
				shopEvent:FireClient(player, "Notify", "Your backpack is full (" .. BACKPACK_MAX .. ")")
				return
			end
			local prof = profile[player]
			prof.Backpack = prof.Backpack or {}
			table.insert(prof.Backpack, gem)
			plot.StandGems[i] = nil
			showStandGem(plot, i)
			refreshSign(plot)
		end)

		-- Hold a gem from your backpack (hotbar) and press E on an empty stand to put it there
		local place = prompt(stand, "Place", 0.3, "Owner")
		place.MaxActivationDistance = 8
		plot.PlacePrompts = plot.PlacePrompts or {}
		plot.PlacePrompts[i] = place
		place.Triggered:Connect(function(player)
			if player ~= plot.Owner or plot.StandGems[i] or i > plot.Stands then return end
			local character = player.Character
			local held = character and character:FindFirstChildOfClass("Tool")
			local uid = held and held:GetAttribute("GemUid")
			local prof = profile[player]
			if not uid or not prof or not prof.Backpack then return end
			for k, gem in ipairs(prof.Backpack) do
				if gem.Uid == uid then
					table.remove(prof.Backpack, k)
					held:Destroy()
					plot.StandGems[i] = gem
					Social.TryGroupOffer(player,true)
					showStandGem(plot, i)
					updateStandPrompts(plot, i)
					refreshSign(plot)
					return
				end
			end
		end)
		local steal = prompt(stand, "Steal", STEAL_HOLD, "Others")
		local paid = prompt(stand, "Instant Steal (" .. STEAL_GEM_PRICE .. " R$)", 0.5, "Others")
		paid.UIOffset = Vector2.new(0, 80)
		paid.KeyboardKeyCode = Enum.KeyCode.F
		paid.GamepadKeyCode = Enum.KeyCode.ButtonY
		for _, p in ipairs({ sell, steal, paid }) do
			p.MaxActivationDistance = 8
		end
		plot.SellPrompts[i] = sell
		plot.StealPrompts[i] = steal
		plot.PaidStealPrompts[i] = paid

		sell.Triggered:Connect(function(player)
			local gem = plot.StandGems[i]
			if not gem or SNOW.Unrevealed[gem] or player ~= plot.Owner then return end
			if gem.Fav then
				shopEvent:FireClient(player, "Notify", "That gem is favorited. Pick it up and unfavorite it to sell")
				return
			end
			local cash = getStat(player, "Cash")
			if not cash then return end
			local earned = Social.SellPrice(player,gem)
			local function commit()
				if plot.Owner~=player or plot.StandGems[i]~=gem or SNOW.Unrevealed[gem] then return false end
				Social.RecordSale(player,gem)
				cash.Value += earned
				questProgress(player, "Sell")
				playSound(plot.StandParts[i], SOUNDS.Collect, 0.5)
				plot.StandGems[i] = nil
				showStandGem(plot, i)
				refreshSign(plot)
				return true
			end
			if not Social.CheckSale(player,gem,earned,commit) then commit() end
		end)
		steal.Triggered:Connect(function(player)
			freeStealGem(player, plot, i)
		end)
		paid.Triggered:Connect(function(player)
			requestPaidSteal(player, plot, "Gem", i)
		end)
	end

	-- Keep slot order stable. The ground floor benches (1, 2 and 5) share one row inside the door.
	-- Upstairs, benches precede the pads.
	for i, spot in ipairs({ { -12, 1, -26 }, { -23, 1, -26 }, { -16, floor2 }, { -16, floor3 }, { -34, 1, -26 }, { 16, floor2 }, { 0, floor2 }, { 16, floor3 }, { 0, floor3 },
		{ -16, floor4 }, { 16, floor4 }, { 0, floor4 } }) do
		local bench = makePart({ Name = "Workbench" .. i, Size = Vector3.new(9, 3, 5), CFrame = at(spot[1], spot[2] + 1.5, spot[3] or (spot[2]==1 and D/2-7 or D/2-15)),
			Color = Color3.fromRGB(120, 80, 45), Material = Enum.Material.WoodPlanks, Parent = model })
		plot.BenchParts[i] = bench
		plot.BenchLabels[i] = addLabel(bench, "", 200, 50, 7.5) -- high enough to clear the crate on top

		local own = prompt(bench, "Place crate", 0.2, "Owner")
		local steal = prompt(bench, "Steal crate", STEAL_HOLD, "Others")
		steal.MaxActivationDistance = 12 -- reachable from anywhere around the workbench, even standing on it
		local paid = prompt(bench, "Instant Steal (" .. STEAL_CRATE_PRICE .. " R$)", 0.5, "Others")
		paid.UIOffset = Vector2.new(0, 80)
		paid.KeyboardKeyCode = Enum.KeyCode.F
		paid.GamepadKeyCode = Enum.KeyCode.ButtonY
		plot.BenchPrompts[i] = own
		plot.BenchStealPrompts[i] = steal
		plot.BenchPaidPrompts[i] = paid

		local instant = prompt(bench, "Instant Unbox (" .. INSTANT_UNBOX_PRICE .. " R$)", 0.3, "Owner")
		plot.BenchInstantPrompts[i] = instant

		-- Changed your mind? Hold C to throw the crate away and free the workbench
		local cancel = prompt(bench, "Remove crate", 1, "Owner")
		cancel.KeyboardKeyCode = Enum.KeyCode.C
		cancel.GamepadKeyCode = Enum.KeyCode.ButtonB
		cancel.UIOffset = Vector2.new(0, 80) -- under the main prompt, not on top of it
		plot.BenchCancelPrompts = plot.BenchCancelPrompts or {}
		plot.BenchCancelPrompts[i] = cancel
		cancel.Triggered:Connect(function(player)
			local state = plot.Benches[i]
			if player ~= plot.Owner or not state or state.StoreTicket then return end
			plot.Benches[i] = nil
			updateBench(plot, i)
			shopEvent:FireClient(player, "Notify", SNOW.CrateName(RARITIES[state.Rarity]) .. " removed")
		end)

		instant.Triggered:Connect(function(player)
			local state = plot.Benches[i]
			if player ~= plot.Owner or not state or state.EndsAt <= os.time() then return end
			if state.Opening or not saveAllowed[player] then return end
			if not firstFreeStand(plot) and not backpackRoom(player) then
				shopEvent:FireClient(player,"Notify","Free a stand or backpack slot first.")
				return
			end
			-- Use a saved credit first (from a purchase that couldn't be applied)
			local prof = profile[player]
			local price=SNOW.InstantPrice(state)
			local tier=prof and prof.InstantTiers and (prof.InstantTiers[tostring(price)] or 0)>0
			if tier or (prof and (prof.InstantUnboxCredits or 0)>0) then
				if (prof.InstantUnboxCredits or 0)>0 then prof.InstantUnboxCredits-=1 else prof.InstantTiers[tostring(price)]-=1 end
				player:SetAttribute("InstantUnboxCredits",prof.InstantUnboxCredits or 0)
				state.EndsAt = os.time()
				updateBench(plot, i)
				onBench(plot, i, player)
				return
			end
			local id=SNOW.InstantProducts[price]
			pendingInstant[player] = { Plot = plot, Slot = i, Target = state, ProductId=id }
			MarketplaceService:PromptProductPurchase(player,id)
		end)

		own.Triggered:Connect(function(player)
			onBench(plot, i, player)
		end)
		steal.Triggered:Connect(function(player)
			freeStealCrate(player, plot, i)
		end)
		paid.Triggered:Connect(function(player)
			requestPaidSteal(player, plot, "Crate", i)
		end)
	end

	-- Upper floors (Prestige 3, 6 and 8): a deck on top of the base, railings and lift pads
	plot.Floors = {}
	local function floorTop(f)
		return 1 + (f - 1) * FLOOR_HEIGHT
	end
	local function liftPad(name, cf, color, text)
		local pad = makePart({ Name = name, Size = Vector3.new(5, 0.4, 5), CFrame = cf,
			Color = color, Material = Enum.Material.Neon, Parent = model })
		addLabel(pad, text)
		return pad
	end
	for f = 2, 4 do
		local top = floorTop(f)
		local parts = {}
		local function add(p)
			table.insert(parts, p)
			return p
		end
		-- The deck is this floor's floor AND the roof of the floor below. Floors 3 and 4 have a
		-- ladder hole by the right wall (x 33..40.5, 6 studs wide), covered by a hatch while locked.
		-- Floor 2 has no hole: you get there by the stairs outside.
		local deckColor = Color3.fromRGB(150, 120, 90)
		local function deckPiece(name, x1, x2, z1, z2)
			return makePart({ Name = name, Size = Vector3.new(x2 - x1, 1, z2 - z1), CFrame = at((x1 + x2) / 2, top - 0.5, (z1 + z2) / 2),
				Color = deckColor, Material = Enum.Material.WoodPlanks, Parent = model })
		end
		local deck, deckExtras, hatch
		local below = floorTop(f - 1)
		local wallH = FLOOR_HEIGHT - 1
		if f == 2 then
			deck = deckPiece("UpperFloor" .. f, -W / 2 - 0.5, W / 2 + 0.5, -D / 2 - 0.5, D / 2 + 0.5)
			deckExtras = {}
			-- Stairs outside the right wall, from the ground up to a landing and a door into Floor 2
			plot.Stairs = plot.Stairs or {}
			-- 8 wide (x 40.5..48.5), starting at z -24 so it stays clear of the front corner tower
			-- (x 38..42, z -34..-30); 20 steps up to a landing at z 4..14
			-- starts 0.4 out from the wall, clear of the trim strip along the top of the ground floor wall
			local SW, SZ, SX0 = 8, -24, W / 2 + 0.9
			local sx = SX0 + SW / 2
			local rise, landZ = top / 20, SZ + 33
			local steel, silver = Color3.fromRGB(49, 59, 73), Color3.fromRGB(159, 173, 187)
			local function metal(name, size, cf, color, visual)
				local part = add(makePart({Name=name, Size=size, CFrame=cf, Color=color,
					Material=Enum.Material.Metal, Parent=model}))
				if visual then
					part:SetAttribute("StairDetail", true)
					part.CanCollide = false
					part.CanTouch = false
					part.CanQuery = false
				end
				return part
			end
			local function beam(name, a, b, width, height, color, visual)
				local center = a.Position:Lerp(b.Position, 0.5)
				return metal(name, Vector3.new(width, height, (b.Position-a.Position).Magnitude),
					CFrame.lookAt(center, b.Position), color, visual)
			end
			-- A thin hidden collider keeps movement smooth between the open treads.
			local walk = beam("StairWalk", at(sx, rise/2, SZ), at(sx, top, SZ+28), SW, 0.2, steel)
			walk.CFrame *= CFrame.new(0,-0.1,0)
			walk:SetAttribute("ShownTransparency", 1)
			walk.Transparency = 1
			walk.CastShadow = false
			for k = 1,20 do
				local z = SZ + (k-0.5)*1.4
				local h = k*rise
				metal("SteelTread", Vector3.new(SW,0.22,1.38), at(sx,h-0.17,z), silver, true)
				local cap = metal("Stair",Vector3.new(SW-0.24,0.07,1.28),at(sx,h-0.035,z),steel,true)
				table.insert(plot.Stairs,cap)
			end
			for _, x in ipairs({SX0+0.38,SX0+SW-0.38}) do
				beam("Stringer",at(x,0,SZ),at(x,top,SZ+28),0.38,0.62,steel,true)
			end
			local landing = metal("StairLanding", Vector3.new(SW,0.45,10),at(sx,top-0.225,landZ),steel)
			table.insert(plot.Stairs,landing)
			local railX = SX0+SW-0.22
			for _, z in ipairs({landZ-4.6,landZ+4.6}) do
				metal("LandingPost",Vector3.new(0.55,top-0.45,0.55),at(railX-0.18,(top-0.45)/2,z),steel)
			end
			for k=0,5 do
				metal("RailPost",Vector3.new(0.18,3.55,0.18),at(railX,top*k/5+1.75,SZ+28*k/5),steel,true)
			end
			for _,x in ipairs({railX,sx,SX0+0.2}) do
				metal("RailPost",Vector3.new(0.18,3.55,0.18),at(x,top+1.75,landZ+4.8),steel,true)
			end
			metal("RailPost",Vector3.new(0.18,3.55,0.18),at(railX,top+1.75,landZ),steel,true)
			for _,y in ipairs({1.25,2.25,3.5}) do
				local w = y==3.5 and 0.23 or 0.1
				beam("StairRail",at(railX,y,SZ),at(railX,top+y,SZ+28),w,w,silver)
				metal("StairRail",Vector3.new(w,w,10),at(railX,top+y,landZ),silver)
				metal("StairRail",Vector3.new(SW,w,w),at(sx,top+y,landZ+4.8),silver)
			end
			-- Floor 2 door (z 5..13 in the right wall): locks together with the front door
			plot.Door2 = makePart({ Name = "Door2", Size = Vector3.new(1, wallH - 3, 8), CFrame = at(W / 2, top + (wallH - 3) / 2, landZ),
				Color = Color3.fromRGB(110, 70, 40), Material = Enum.Material.Wood, Parent = model })
			plot.Door2.CollisionGroup = "Door" .. index
		else
			-- the 3->4 ladder sits 7 studs along from the 2->3 one, so you can get off at Floor 3
			local lz = f == 3 and -4 or -11
			deck = deckPiece("UpperFloor" .. f, -W / 2 - 0.5, 33, -D / 2 - 0.5, D / 2 + 0.5)
			deckExtras = {
				deckPiece("UpperFloor" .. f .. "_Front", 33, W / 2 + 0.5, -D / 2 - 0.5, lz - 3),
				deckPiece("UpperFloor" .. f .. "_Back", 33, W / 2 + 0.5, lz + 3, D / 2 + 0.5),
				-- the hole stops at the wall: this strip keeps the floor edge closed from outside
				deckPiece("UpperFloor" .. f .. "_Edge", W / 2 - 0.5, W / 2 + 0.5, lz - 3, lz + 3),
			}
			hatch = deckPiece("LadderHatch" .. f, 33, W / 2 - 0.5, lz - 3, lz + 3)
			-- Ladder up from the floor below: a climbable truss against the hole's inner edge that ends
			-- level with this floor, so you climb up and walk straight over the top onto the floor
			add(makePart({ Name = "Ladder", ClassName = "TrussPart", Size = Vector3.new(2, FLOOR_HEIGHT, 2), CFrame = at(34, below + FLOOR_HEIGHT / 2, lz),
				Color = Color3.fromRGB(90, 90, 100), Material = Enum.Material.Metal, Parent = model }))
		end
		-- Full-height walls so nobody can jump in, with a window strip. Floor 2's right wall
		-- leaves a gap for its door.
		local walls = {
			{ Vector3.new(W, wallH, 1), at(0, top + wallH / 2, D / 2) },
			{ Vector3.new(W, wallH, 1), at(0, top + wallH / 2, -D / 2) },
			{ Vector3.new(1, wallH, D), at(-W / 2, top + wallH / 2, 0) },
		}
		if f == 2 then
			-- door gap z 5..13 (matches the landing)
			table.insert(walls, { Vector3.new(1, wallH, 37), at(W / 2, top + wallH / 2, -D / 2 + 18.5) }) -- z -32..5
			table.insert(walls, { Vector3.new(1, wallH, 19), at(W / 2, top + wallH / 2, D / 2 - 9.5) })   -- z 13..32
			table.insert(walls, { Vector3.new(1, 3, 8), at(W / 2, top + wallH - 1.5, 9), NoWindow = true }) -- above the door
		else
			table.insert(walls, { Vector3.new(1, wallH, D), at(W / 2, top + wallH / 2, 0) })
		end
		for _, w in ipairs(walls) do
			local size,cf=w[1],w[2]
			local alongX=size.X>size.Z
			local width=math.max(size.X,size.Z)
			local function piece(x,y,span,height,glass)
				local depth=glass and .32 or 1
				local p=add(makePart({Name=glass and "Window" or "UpperWall",
					Size=alongX and Vector3.new(span,height,depth) or Vector3.new(depth,height,span),
					CFrame=cf*CFrame.new(alongX and x or 0,y,alongX and 0 or x),
					Color=glass and Color3.fromRGB(164,219,247) or wallColor,
					Material=glass and Enum.Material.Glass or Enum.Material.Brick,
					Transparency=glass and .42 or 0,Parent=model}))
				if glass then p:SetAttribute("ShownTransparency",.42) else table.insert(plot.Walls,p) end
			end
			if w.NoWindow then
				piece(0,0,width,size.Y)
			else
				-- Full-width sill and lintel, then mullions and recessed panes in the opening.
				local bottom,upper=-2,2
				piece(0,(bottom-wallH/2)/2,width,wallH/2+bottom)
				piece(0,(upper+wallH/2)/2,width,wallH/2-upper)
				local count=math.max(1,math.floor(width/15))
				local span=(width-8-(count-1))/count
				for _,side in ipairs({-1,1}) do piece(side*(width/2-2),0,4,4) end
				for j=0,count-1 do
					local left=-width/2+4+j*(span+1)
					piece(left+span/2,0,span,4,true)
					if j<count-1 then piece(left+span+.5,0,1,4) end
				end
			end
		end
		plot.Floors[f] = { Parts = parts, Deck = deck, DeckExtras = deckExtras, Hatch = hatch, Top = top }
	end
	-- Roof over the top floor (shown once Floor 4 is unlocked)
	plot.TopRoof = makePart({ Name = "TopRoof", Size = Vector3.new(W + 1, 1, D + 1), CFrame = at(0, floorTop(5) - 0.5, 0),
		Color = stoneColor, Material = Enum.Material.Slate, Parent = model })

	-- Faster Unboxing pads, one per upper floor (+5% each, kept through prestige)
	plot.FloorSpeedPads = {}
	for f, price in pairs(FLOOR_SPEED.Prices) do
		local pad = makePart({ Name = "Buy_FloorSpeed" .. f, Size = Vector3.new(5, 0.4, 5), CFrame = at(-3, floorTop(f) + 0.2, D / 2 - 7),
			Color = Color3.fromRGB(255, 170, 60), Material = Enum.Material.Neon, Parent = model })
		addLabel(pad, "Faster Unboxing +5%\n" .. formatNumber(price) .. " Gems")
		plot.FloorSpeedPads[f] = pad
		pad.Touched:Connect(function(hit)
			local player = getPlayerFromHit(hit)
			local prof = player and profile[player]
			if not pad.CanTouch or not prof or (prof.FloorSpeed and prof.FloorSpeed[tostring(f)]) then return end
			if tryBuy(plot, player, "Gems", price, pad) then
				prof.FloorSpeed = prof.FloorSpeed or {}
				prof.FloorSpeed[tostring(f)] = true
				shopEvent:FireClient(player, "Notify", "Crates now open 5% faster! (kept forever)")
				refresh(plot)
			end
		end)
	end

	-- Buy pads for the Gems workbench on Floor 2 (#6), Floor 3 (#8) and Floor 4 (#11)
	plot.BenchBuyPads = {}
	for _, info in ipairs({ { 6, 2 }, { 8, 3 }, { 11, 4 } }) do
		local i, f = info[1], info[2]
		local buyPad = makePart({ Name = "Buy_Workbench" .. i, Size = Vector3.new(5, 0.4, 5), CFrame = at(16, floorTop(f) + 0.2, D / 2 - 7),
			Color = Color3.fromRGB(80, 200, 255), Material = Enum.Material.Neon, Parent = model })
		addLabel(buyPad, "Workbench\n" .. formatNumber(BENCHES.Price[i]) .. " Gems")
		plot.BenchBuyPads[i] = buyPad
		buyPad.Touched:Connect(function(hit)
			if not buyPad.CanTouch or plot.Upgrades["Bench" .. i] then return end
			if tryBuy(plot, getPlayerFromHit(hit), "Gems", BENCHES.Price[i], buyPad) then
				plot.Upgrades["Bench" .. i] = true
				refresh(plot)
			end
		end)
	end

	-- AUTO OPEN (Floor 2): finished crates open on their own while a stand is free. Kept through prestige.
	do
		local pad = makePart({ Name = "Buy_AutoOpen", Size = Vector3.new(5, 0.4, 5), CFrame = at(6, floorTop(2) + 0.2, D / 2 - 7),
			Color = Color3.fromRGB(80, 200, 255), Material = Enum.Material.Neon, Parent = model })
		addLabel(pad, "Auto Open\n" .. formatNumber(Social.AUTO_OPEN_PRICE) .. " Gems")
		plot.AutoOpenPad = pad
		pad.Touched:Connect(function(hit)
			local player = getPlayerFromHit(hit)
			local prof = player and profile[player]
			if not pad.CanTouch or not prof or prof.AutoOpen then return end
			if tryBuy(plot, player, "Gems", Social.AUTO_OPEN_PRICE, pad) then
				prof.AutoOpen = true
				player:SetAttribute("AutoOpenOn",true)
				shopEvent:FireClient(player, "Notify", "Auto Open unlocked! Finished crates open by themselves")
			end
		end)
	end

	-- Upgrade rows centred at the back, at the end of the carpet.
	local function makeButton(name, x, text)
		local button = makePart({ Name = name, Size = Vector3.new(5, 0.4, 5), CFrame = at(x, 1.2, 22),
			Color = GREEN, Material = Enum.Material.Neon, Parent = model })
		return button, addLabel(button, text or "")
	end
	plot.StandButton, plot.StandButtonLabel = makeButton("Buy_Stand", 0)
	plot.BenchButton = makeButton("Buy_Workbench2", -8, "Workbench #2\n" .. WORKBENCH2_PRICE .. " Gems")
	local fasterPct = math.floor(FAST_UNBOX_BONUS * 100 + 0.5)
	local plusPct = math.floor(FAST_UNBOX_PLUS_BONUS * 100 + 0.5)
	plot.FastButton = makeButton("Buy_FastUnbox", 8, "Faster Unboxing (" .. fasterPct .. "%)\n" .. formatNumber(FAST_UNBOX_PRICE) .. " Gems")
	plot.BenchButton.Color = Color3.fromRGB(80, 200, 255)
	plot.FastButton.Color = Color3.fromRGB(80, 200, 255)

	-- Robux versions of the same two upgrades (hidden until product IDs are set)
	local function makeRobuxButton(name, x, text, upgrade, productId)
		local button = makePart({ Name = name, Size = Vector3.new(5, 0.4, 5), CFrame = at(x, 1.2, 28),
			Color = Color3.fromRGB(0, 176, 111), Material = Enum.Material.Neon, Parent = model })
		addLabel(button, text)
		button.Touched:Connect(function(hit)
			if not button.CanTouch or productId == 0 or plot.Upgrades[upgrade] then return end
			local player = getPlayerFromHit(hit)
			if not player or player ~= plot.Owner then return end
			if onCooldown(button, 5) then return end
			MarketplaceService:PromptProductPurchase(player, productId)
		end)
		return button
	end
	plot.RobuxBenchButton = makeRobuxButton("Robux_Workbench2", -8,
		"Workbench #2\n" .. WORKBENCH2_ROBUX_PRICE .. " R$", "Workbench2Paid", WORKBENCH2_PRODUCT_ID)
	plot.RobuxFastButton = makeRobuxButton("Robux_FastUnbox", 8,
		"Faster Unboxing+ (+" .. plusPct .. "%)\n" .. FAST_UNBOX_ROBUX_PRICE .. " R$", "FastUnboxPlus", FAST_UNBOX_PRODUCT_ID)

	plot.StandButton.Touched:Connect(function(hit)
		if not plot.StandButton.CanTouch then return end
		local price = STAND_PRICES[plot.Stands - START_STANDS + 1]
		if not price then return end
		local needed = STAND_PRESTIGE[plot.Stands + 1]
		if needed and plot.Owner and prestigeOf(plot.Owner) < needed then
			flash(plot.StandButton, RED) -- needs a higher prestige
			return
		end
		if tryBuy(plot, getPlayerFromHit(hit), "Gems", price, plot.StandButton) then
			plot.Stands += 1
			refresh(plot)
		end
	end)

	plot.BenchButton.Touched:Connect(function(hit)
		if not plot.BenchButton.CanTouch or plot.Upgrades.Workbench2 or plot.Upgrades.Workbench2Paid then return end
		if tryBuy(plot, getPlayerFromHit(hit), "Gems", WORKBENCH2_PRICE, plot.BenchButton) then
			plot.Upgrades.Workbench2 = true
			refresh(plot)
		end
	end)

	plot.FastButton.Touched:Connect(function(hit)
		if not plot.FastButton.CanTouch or plot.Upgrades.FastUnbox then return end
		if tryBuy(plot, getPlayerFromHit(hit), "Gems", FAST_UNBOX_PRICE, plot.FastButton) then
			plot.Upgrades.FastUnbox = true
			refresh(plot)
		end
	end)

	-- Where the owner spawns: just outside the door, facing the base
	plot.SpawnCFrame = at(0, 4, -D / 2 - 10) * CFrame.Angles(0, math.rad(180), 0)

	-- Claiming (done automatically when you join; the green pad is a backup)
	function plot.Claim(player)
		if plot.Owner or plotOf[player] or not dataLoaded[player] then
			return false
		end

		resetPlotState(plot)
		local saved = savedPlot[player]
		if saved then
			plot.Stands = math.clamp(saved.Stands or START_STANDS, START_STANDS, START_STANDS + #STAND_PRICES)
			for key, value in pairs(saved.Upgrades or {}) do
				plot.Upgrades[key] = value
			end
			for _, g in ipairs(saved.StandGems or {}) do
				local id = LEGACY_IDS[g.Id] or g.Id
				if GEMS[id] and g.Slot and g.Slot >= 1 and g.Slot <= #plot.StandParts then
					plot.StandGems[g.Slot] = { Id = id, RunOnly=g.RunOnly, Mutation = g.Mutation }
				end
			end
			for _, b in ipairs(saved.Benches or {}) do
				if RARITIES[b.Rarity] and b.Slot and b.Slot >= 1 and b.Slot <= #plot.BenchParts then
					plot.Benches[b.Slot] = { Rarity = b.Rarity, EndsAt = b.EndsAt or 0, RewardPaid=b.RewardPaid, Duration=b.Duration or RARITIES[b.Rarity].UnboxTime }
				end
			end
		end

		plot.Owner = player
		plotOf[player] = plot
		Social.Prestigium(player,plot,false)
		local user=profile[player]
		if user and user.AutoOpen then player:SetAttribute("AutoOpenOn",user.AutoOpenOn~=false) else player:SetAttribute("AutoOpenOn",nil) end
		player:SetAttribute("PlotIndex", plot.Index)
		applyOwnerGroup(player)
		updateDoor(plot)
		-- First base ever? Offer the free starter color pick
		if cosmetics[player] and not cosmetics[player].Picked and not cosmetics[player].StarterOffered then
			cosmetics[player].StarterOffered = true
			shopEvent:FireClient(player, "StarterPick")
		end
		refresh(plot)
		return true
	end

	-- CRATE STASH: 2 pallets that hold crates while your workbenches are busy (+1 for Gems, +1 for Robux).
	-- Take a crate back out (E) and carry it to a workbench yourself.
	-- Others can steal from it while your door is open. Saved, and kept through prestige.
	plot.StashCrates, plot.StashParts, plot.StashPromptSets = {}, {}, {}
	local stashSpots = { { 32, 1 }, { 32, -5 }, { 32, 7 }, { 32, 13 } }
	local function stashOf()
		local prof = plot.Owner and profile[plot.Owner]
		if not prof then return nil end
		prof.Stash = prof.Stash or { 0, 0 }
		for k = #prof.Stash + 1, #stashSpots do prof.Stash[k] = 0 end
		return prof.Stash
	end
	-- pallet 3 = bought with Gems (prof.StashGems), pallet 4 = bought with Robux (prof.StashRobux)
	local function stashUnlocked(k)
		if k <= 2 then return true end
		local prof = plot.Owner and profile[plot.Owner]
		if not prof then return false end
		if k == 3 then return prof.StashGems == true end
		return prof.StashRobux == true
	end
	plot.StashOf = stashOf
	plot.SetStash=function(i,tier,paid)
		if plot.StoreStash then plot.StoreStash[i]=nil end
		local p=profile[plot.Owner]
		p.StashPaid=p.StashPaid or {}
		p.StashPaid[tostring(i)]=tier~=0 and paid==true or nil
		stashOf()[i]=tier
	end
	plot.StashPaid=function(i)
		local p=profile[plot.Owner]
		return p and p.StashPaid and p.StashPaid[tostring(i)]==true or false
	end
	plot.CanStash=stashUnlocked
	plot.FreeStash = function()
		local stash = stashOf()
		if stash then
			for k, value in ipairs(stash) do
				if value == 0 and stashUnlocked(k) then return k end
			end
		end
	end
	plot.UpdateStash = function()
		local stash = stashOf()
		local queued=plot.Owner and plot.Owner:GetAttribute("MythicQueued") or 0
		if plot.StashTitle then plot.StashTitle.Text=queued>0 and ("CRATE STASH\n"..queued.." Store Mythic queued") or "CRATE STASH" end
		for k = 1, #stashSpots do
			local unlocked = stashUnlocked(k)
			local pallet = plot.StashParts[k]
			pallet.Transparency = unlocked and 0 or 0.6
			local buy = plot.StashPromptSets[k].Buy
			if buy then
				buy:SetAttribute("Active", plot.Owner ~= nil and not unlocked)
			end
			local rarity = unlocked and stash and stash[k] or 0
			local reserved=plot.StoreStash and plot.StoreStash[k]
			local visual = plot.StashCrates[k]
			if visual and visual:GetAttribute("Rarity") ~= rarity then
				visual:Destroy()
				visual = nil
				plot.StashCrates[k] = nil
			end
			if rarity ~= 0 and RARITIES[rarity] and not visual then
				visual = makeCratePart(rarity, plot.Model)
				visual.Name = "StashCrate"
				visual.CanCollide = false
				visual.CFrame = plot.StashParts[k].CFrame * CFrame.new(0, 1.8, 0)
				visual:SetAttribute("Rarity", rarity)
				if reserved then
					local title=visual:FindFirstChildWhichIsA("TextLabel",true)
					if title then title.Text="Store Mythic • Auto-loads" end
				end
				plot.StashCrates[k] = visual
			end
			local set = plot.StashPromptSets[k]
			local has = rarity ~= 0
			set.Put:SetAttribute("Active", plot.Owner ~= nil and unlocked and not has)
			set.Take:SetAttribute("Active", plot.Owner ~= nil and has and not reserved)
			set.Steal:SetAttribute("Active", plot.Owner ~= nil and has and not reserved)
			set.Paid:SetAttribute("Active", plot.Owner ~= nil and has and not reserved)
			if has then set.Paid.ObjectText = SNOW.CrateName(RARITIES[rarity]) end
			if has then
				set.Take.ObjectText = SNOW.CrateName(RARITIES[rarity])
				set.Steal.ObjectText = SNOW.CrateName(RARITIES[rarity])
			end
		end
	end
	local stashSign = makePart({ Name = "StashSign", Size = Vector3.new(1, 1, 1), CFrame = at(32, 9.5, 4), -- above the crates' own labels
		Transparency = 1, CanCollide = false, Parent = model })
	plot.StashTitle=addLabel(stashSign, "CRATE STASH", 190, 46, 0)
	for k, spot in ipairs(stashSpots) do
		local pallet = makePart({ Name = "StashPallet" .. k, Size = Vector3.new(4.5, 0.6, 4.5), CFrame = at(spot[1], 1.3, spot[2]),
			Color = Color3.fromRGB(150, 110, 65), Material = Enum.Material.WoodPlanks, Parent = model })
		plot.StashParts[k] = pallet
		local put = prompt(pallet, "Stash crate", 0.3, "Owner")
		local take = prompt(pallet, "Take crate", 0.3, "Owner")
		local steal = prompt(pallet, "Steal crate", STEAL_HOLD, "Others")
		for _, p in ipairs({ put, take, steal }) do
			p.MaxActivationDistance = 8
		end
		local paid = prompt(pallet, "Instant Steal (" .. STEAL_CRATE_PRICE .. " R$)", 0.5, "Others")
		paid.KeyboardKeyCode = Enum.KeyCode.F
		paid.GamepadKeyCode = Enum.KeyCode.ButtonY
		paid.MaxActivationDistance = 8
		paid.UIOffset = Vector2.new(0, 80)
		paid.Triggered:Connect(function(player) requestPaidSteal(player, plot, "Crate", k, true) end)
		plot.StashPromptSets[k] = { Put = put, Take = take, Steal = steal, Paid = paid }

		-- Locked pallets 3 (Gems) and 4 (Robux)
		if k >= 3 then
			local robux = k == 4
			local buy = prompt(pallet, robux and ("Unlock (" .. Social.STASH_ROBUX_PRICE .. " R$)")
				or ("Unlock (" .. formatNumber(Social.STASH_GEMS_PRICE) .. " Gems)"), 0.5, "Owner")
			buy.ObjectText = "Stash slot " .. k
			buy.MaxActivationDistance = 8
			plot.StashPromptSets[k].Buy = buy
			buy.Triggered:Connect(function(player)
				local prof = profile[player]
				if player ~= plot.Owner or not prof or stashUnlocked(k) then return end
				if robux then
					if Social.STASH_PRODUCT_ID == 0 then
						shopEvent:FireClient(player, "Notify", "Not for sale yet")
					else
						MarketplaceService:PromptProductPurchase(player, Social.STASH_PRODUCT_ID)
					end
				elseif tryBuy(plot, player, "Gems", Social.STASH_GEMS_PRICE, pallet) then
					prof.StashGems = true
					plot.UpdateStash()
				end
			end)
		end

		put.Triggered:Connect(function(player)
			local stash = stashOf()
			local carry = carrying[player]
			if player ~= plot.Owner or not stash or stash[k] ~= 0 or not carry or carry.Kind ~= "Crate" then return end
			if carry.HiddenDrop then SNOW.RevealHome(player,plot,carry) return end
			endCarry(player)
			plot.SetStash(k,carry.Rarity,carry.RewardPaid)
			if carry.FromPlot then
				-- a stolen crate made it home
				refreshSign(carry.FromPlot)
				Social.TellVictim(carry, player.DisplayName .. " stole your " .. Social.LootName(carry) .. "!")
				local prof = profile[player]
				if prof then prof.Steals = (prof.Steals or 0) + 1 end
				questProgress(player, "Steal")
			end
			plot.UpdateStash()
		end)
		take.Triggered:Connect(function(player)
			local stash = stashOf()
			if player ~= plot.Owner or not stash or stash[k] == 0 or (plot.StoreStash and plot.StoreStash[k]) or carrying[player] or not getRoot(player) then return end
			local rarity = stash[k]
			local paid=plot.StashPaid(k)
			plot.SetStash(k,0)
			plot.UpdateStash()
			startCarry(player, { Kind = "Crate", RewardPaid=paid, Rarity = rarity }, makeCratePart(rarity, nil))
		end)
		steal.Triggered:Connect(function(thief)
			local stash = stashOf()
			if not stash or stash[k] == 0 or (plot.StoreStash and plot.StoreStash[k]) or carrying[thief] or not canStealFrom(thief, plot) or not getRoot(thief) then return end
			Social.Onboard(thief,7)
			local rarity = stash[k]
			local paid=plot.StashPaid(k)
			plot.SetStash(k,0)
			plot.UpdateStash()
			startCarry(thief, { Kind = "Crate", RewardPaid=paid, Rarity = rarity, FromPlot = plot, FromSlot = 0, FromStash = k,
				VictimId = plot.Owner.UserId }, makeCratePart(rarity, nil))
		end)
	end

	plot.ClaimPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or onCooldown(player, 1) then return end
		plot.Claim(player)
	end)

	-- Collecting cash (owner only)
	collectPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or player ~= plot.Owner or plot.Stored < 1 then return end
		local cash = getStat(player, "Cash")
		if not cash then return end
		local amount = math.floor(plot.Stored) -- keep the leftover cents
		-- Moving pad earnings into the wallet is not a second gain.
		plot.PadTransfer += amount
		cash.Value += amount
		plot.Stored -= amount
		Social.Onboard(player,6)
		local prof=profile[player]
		if prof and not prof.TutorialDone then
			prof.TutorialDone=true
			player:SetAttribute("TutorialDone",true)
			Social.TryGroupOffer(player,false)
		end
		questProgress(player, "Collect", amount)
		playSound(collectPad, SOUNDS.Collect, 0.7)
		refreshSign(plot)
	end)

	-- Door buttons (owner only)
	local function onDoorButton(hit)
		local player = getPlayerFromHit(hit)
		if not player or player ~= plot.Owner then return end
		if onCooldown(plot, 1) then return end
		if isLocked(plot) then
			-- Unlock early; the cooldown starts now
			plot.LockedUntil = 0
			plot.LockCooldownUntil = os.time() + LOCK_COOLDOWN
			updateDoor(plot)
		else
			lockDoor(plot)
		end
	end
	doorBtnOut.Touched:Connect(onDoorButton)
	doorBtnIn.Touched:Connect(onDoorButton)

	updateDoor(plot)
	refresh(plot)
	return plot
end

for i = 1, PLOT_COUNT do
	plots[i] = buildPlot(i)
end

-- GEM TOOLS: every gem in your backpack is also an item in your Roblox hotbar.
-- Hold one and press E on an empty stand to place it (the Place prompt above).
do
	local HttpService = game:GetService("HttpService")

	local function refreshPlacePrompts(player)
		local plot = plotOf[player]
		if not plot then return end
		for i = 1, #plot.StandParts do
			updateStandPrompts(plot, i)
		end
	end

	local function makeGemTool(player, gem)
		local def = GEMS[gem.Id]
		local tool = Instance.new("Tool")
		tool.Name = (gem.Fav and "★ " or "") .. gemName(gem)
		tool:SetAttribute("Fav", gem.Fav == true)
		-- shown when you hover the item in your hotbar / inventory
		tool.ToolTip = "$" .. formatNumber(gemIncome(gem,prestigeOf(player))) .. "/s  |  Sells for $" .. formatNumber(Social.SellPrice(player,gem)) .. (gem.RunOnly and "  |  Until next prestige" or "")
		tool.CanBeDropped = false
		tool:SetAttribute("GemUid", gem.Uid)
		tool:SetAttribute("GemId", gem.Id)
		tool:SetAttribute("CanCatalyze",require(script.Parent.CollectorService).canCatalyze(gem))
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.Size = Vector3.new(1, 1, 1)
		handle.Color = def.Color
		handle.Material = def.Look == "Rock" and Enum.Material.Slate or Enum.Material.Glass
		handle.Shape = def.Look == "Rock" and Enum.PartType.Ball or Enum.PartType.Block
		handle.CanCollide = false
		handle.Massless = true
		handle.Parent = tool
		require(script.Parent.GemModels).Apply(handle, gem.Id, 0.9)
		if def.Look ~= "Rock" then
			local light = Instance.new("PointLight")
			light.Color = def.Color
			light.Range = 5
			light.Brightness = 1
			light.Parent = handle
		end
		tool.Equipped:Connect(function() refreshPlacePrompts(player) end)
		tool.Unequipped:Connect(function() refreshPlacePrompts(player) end)
		return tool
	end

	-- Keeps the hotbar in step with the backpack (unboxing, selling, prestige, respawning...)
	local function syncGemTools(player)
		local prof = profile[player]
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not prof or not backpack then return end
		local wanted = {}
		for _, gem in ipairs(prof.Backpack or {}) do
			if GEMS[gem.Id] then
				-- every gem gets its own id; a repeated id (should never happen) gets a fresh one
				if not gem.Uid or wanted[gem.Uid] then
					gem.Uid = HttpService:GenerateGUID(false)
				end
				wanted[gem.Uid] = gem
			end
		end
		local have = {}
		for _, container in ipairs({ backpack, player.Character }) do
			for _, tool in ipairs(container:GetChildren()) do
				local uid = tool:IsA("Tool") and tool:GetAttribute("GemUid")
				if uid then
					-- the tool must show the same gem as the backpack entry, otherwise it's rebuilt
					if wanted[uid] and not have[uid] and tool:GetAttribute("GemId") == wanted[uid].Id
						and (tool:GetAttribute("Fav") == true) == (wanted[uid].Fav == true) then
						have[uid] = true
					else
						tool:Destroy() -- sold, placed or gone
					end
				end
			end
		end
		for _, gem in ipairs(prof.Backpack or {}) do
			if gem.Uid and not have[gem.Uid] then
				have[gem.Uid] = true
				makeGemTool(player, gem).Parent = backpack
			end
		end
	end

	task.spawn(function()
		while true do
			task.wait(0.5)
			for _, player in ipairs(Players:GetPlayers()) do
				syncGemTools(player)
			end
		end
	end)
end

------------------------------------------------------------------
-- GEAR: bought at the Gear Shop stall with Cash. Cheap, but coils, the cloak and the Midas Hand only last
-- for this visit: bought again after rejoining (see the profile load). Gear in prof.PermanentGear (the
-- Starter Pack's Fusion Coil) is kept forever. Traps and Totems are used up.
------------------------------------------------------------------
do
	local GEAR = {
		-- Fixed prices (cheap: you buy them again every time you join). Cash items cheapest first, then Gem items
		{ Id = "GravityCoil", Name = "Gravity Coil", Desc = "Jump way higher while held. Lasts until you leave", Price = 1000, Currency = "Cash", Prestige = 0, Color = Color3.fromRGB(70, 120, 255) },
		{ Id = "SpeedCoil", Name = "Speed Coil", Desc = "Run 50% faster while held. Lasts until you leave", Price = 2500, Currency = "Cash", Prestige = 0, Color = Color3.fromRGB(255, 60, 60) },
		{ Id = "Trap", Name = "Korblox Trap", Desc = "Click in your base to hide a trap (2 at a time). Only you can see it; an intruder who steps on it is frozen for 4s. Used up", Price = 5000, Currency = "Cash", Prestige = 0, Consumable = true, Color = Color3.fromRGB(120, 90, 70) },
		{ Id = "FusionCoil", Name = "Fusion Coil", Desc = "Speed and Gravity in one. Lasts until you leave (kept forever from the Starter Pack)", Price = 10000, Currency = "Cash", Prestige = 0, Color = Color3.fromRGB(170, 80, 255) },
		{ Id = "Cloak", Name = "Invisibility Cloak", Desc = "Click: invisible for 6s (10s cooldown). Breaks if you grab loot. Lasts until you leave", Price = 15000, Currency = "Cash", Prestige = 0, Color = Color3.fromRGB(200, 220, 255) },
		{ Id = "MidasHand", Name = "Bluesteel Hand", Desc = "An upgraded bat: swings just like it, but knocks players further (they drop what they carry). Lasts until you leave", Price = 75000, Currency = "Cash", Prestige = 0, Color = Color3.fromRGB(120, 170, 220) },
		-- Gem items go below the Cash ones
		{ Id = "Totem", Name = "Mutation Totem", Desc = "Click inside your base: 1.5x mutation chance for 10 min. Used up", Price = 2000, Currency = "Gems", Prestige = 0, Consumable = true, Color = Color3.fromRGB(255, 120, 220) },
	}
	local function priceOf(player, g)
		return g.Price
	end
	local BY_ID = {}
	for _, g in ipairs(GEAR) do BY_ID[g.Id] = g end
	Social.GearById = BY_ID
	local SPEED = { SpeedCoil = 1.5, FusionCoil = 1.5 }
	local LOWGRAV = { GravityCoil = 0.65, FusionCoil = 0.6 } -- share of gravity cancelled
	local BASE_SPEED = NORMAL_WALKSPEED
	local lastSpeed=setmetatable({},{__mode="k"})
	local function updateSpeed(player,hum,id)
		-- Never replace a carry, steal, trap or stun speed.
		if hum.WalkSpeed~=BASE_SPEED and hum.WalkSpeed~=lastSpeed[hum] then return end
		local speed=BASE_SPEED*(SPEED[id] or 1)+titleHooks.bonus(player,"speed")
		if hum.WalkSpeed~=speed then hum.WalkSpeed=speed end
		lastSpeed[hum]=speed
	end

	local function owned(prof, id)
		prof.Gear = prof.Gear or {}
		return prof.Gear[id]
	end

	SNOW.GearList = function(player)
		local prof = profile[player]
		local list = {}
		for _, g in ipairs(GEAR) do
			local have = prof and owned(prof, g.Id)
			table.insert(list, { Id = g.Id, Name = g.Name, Desc = g.Desc, Price = priceOf(player, g), Currency = g.Currency,
				Prestige = g.Prestige, Consumable = g.Consumable, Color = g.Color:ToHex(),
				Owned = (not g.Consumable) and have == true, Count = g.Consumable and (have or 0) or nil,
				Locked = prestigeOf(player) < g.Prestige })
		end
		return list
	end

	local function makeGearTool(g)
		local tool = Instance.new("Tool")
		tool.Name = g.Name
		tool.ToolTip = g.Desc
		tool.CanBeDropped = false
		tool:SetAttribute("GearId", g.Id)
		local handle = Instance.new("Part")
		handle.Name = "Handle"
		handle.CanCollide = false
		handle.Massless = true
		handle.Color = g.Color
		if g.Id == "Trap" then
			-- the classic Korblox Battlefield Trap model and its chomp sound
			handle.Size = Vector3.new(1.8, 2.66, 0.3)
			handle.Color = Color3.new(1, 1, 1)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://59713741"
			mesh.TextureId = "rbxassetid://59711291"
			mesh.Scale = Vector3.new(2, 2, 2)
			mesh.Parent = handle
		elseif g.Id == "MidasHand" then
			-- the classic Bluesteel Midas Hand model, swing and sounds (our own knockback, see hookTool)
			handle.Size = Vector3.new(1, 0.8, 5)
			handle.Color = Color3.new(1, 1, 1)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://17384164"
			mesh.TextureId = "rbxassetid://161119143"
			mesh.Parent = handle
			for k, id in ipairs({ "rbxassetid://17385513", "rbxassetid://17385522", "rbxassetid://17385529" }) do
				local s = Instance.new("Sound")
				s.Name = "Midas" .. k
				s.SoundId = id
				s.Volume = 0.8
				s.Parent = handle
			end
			tool.Grip = CFrame.new(0, 0, -1.5, 0, 0, 1, 1, 0, 0, 0, 1, 0)
		elseif g.Id == "Cloak" then
			-- the classic Trololo Cape of Invisibility model (our own invisibility logic, see cloak())
			handle.Size = Vector3.new(1.3, 1.3, 2.4)
			handle.Color = Color3.new(1, 1, 1)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://114046169"
			mesh.TextureId = "rbxassetid://129317782"
			mesh.Scale = Vector3.new(1.3, 1.3, 1.3)
			mesh.Parent = handle
			for name, id in pairs({ WooshStart = "rbxassetid://129425637", WooshEnd = "rbxassetid://129425664" }) do
				local s = Instance.new("Sound")
				s.Name = name
				s.SoundId = id
				s.Volume = 0.7
				s.Parent = handle
			end
			tool.Grip = CFrame.new(1.5, 0.65, -1.9)
		elseif g.Id == "Totem" then
			handle.Size = Vector3.new(0.6, 2, 0.6)
			handle.Material = Enum.Material.Neon
		else
			-- the classic Roblox coil model (mesh, texture, grip and sound from the original gear);
			-- the gear's own scripts aren't used: speed/gravity are handled by the loop below
			local COIL = {
				SpeedCoil = { Tex = "rbxassetid://99170547", Sound = "rbxassetid://99173388",
					Grip = CFrame.new(0, 0, -1, -0.7071, -0.7071, 0, 0.7071, -0.7071, 0, 0, 0, 1) },
				GravityCoil = { Tex = "rbxassetid://16606141", Sound = "rbxassetid://16619553",
					Grip = CFrame.new(0, 0, 1) * CFrame.Angles(0, math.pi, 0) },
				FusionCoil = { Tex = "rbxassetid://16606141", Sound = "rbxassetid://99173388", Tint = Vector3.new(0.85, 0.5, 1.2),
					Grip = CFrame.new(0, 0, 1) * CFrame.Angles(0, math.pi, 0) },
			}
			local c = COIL[g.Id]
			handle.Size = Vector3.new(1, 1.2, 2)
			handle.Color = Color3.new(1, 1, 1)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://16606212"
			mesh.TextureId = c.Tex
			mesh.Scale = Vector3.new(0.7, 0.7, 0.7)
			if c.Tint then mesh.VertexColor = c.Tint end
			mesh.Parent = handle
			local sound = Instance.new("Sound")
			sound.Name = "CoilSound"
			sound.SoundId = c.Sound
			sound.Volume = 0.6
			sound.Parent = handle
			tool.Grip = c.Grip
			tool.Equipped:Connect(function() sound:Play() end)
		end
		handle.Parent = tool
		return tool
	end

	-- invisibility: hides the character for everyone, then puts it back
	local cloaked = {} -- [player] = { [part] = transparency }
	local function uncloak(player)
		local saved = cloaked[player]
		if not saved then return end
		cloaked[player] = nil
		player:SetAttribute("Invisible", nil) -- titles come back on every screen
		for obj, t in pairs(saved) do
			if obj.Parent then
				if obj:IsA("BillboardGui") then obj.Enabled = t else obj.Transparency = t end
			end
		end
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then hum.NameDisplayDistance = 0; hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject end
	end
	local function cloak(player)
		local char = player.Character
		if not char or cloaked[player] then return end
		local saved = {}
		for _, d in ipairs(char:GetDescendants()) do
			if (d:IsA("BasePart") or d:IsA("Decal")) and d.Name ~= "HumanoidRootPart" then
				saved[d] = d.Transparency
				d.Transparency = 1
			elseif d:IsA("BillboardGui") then
				saved[d] = d.Enabled
				d.Enabled = false
			end
		end
		cloaked[player] = saved
		player:SetAttribute("Invisible", true) -- every screen hides this player's title
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None end
		local function woosh(name)
			local tool = char:FindFirstChildOfClass("Tool") or (player:FindFirstChildOfClass("Backpack") and player.Backpack:FindFirstChild("Invisibility Cloak"))
			local s = tool and tool:FindFirstChild("Handle") and tool.Handle:FindFirstChild(name)
			if s then s:Play() end
		end
		woosh("WooshStart")
		task.delay(6, function()
			if cloaked[player] then woosh("WooshEnd") end
			uncloak(player)
		end)
	end

	local function placeTotem(player, tool)
		local prof = profile[player]
		local plot = plotOf[player]
		local root = getRoot(player)
		if not prof or not plot or not root or not plot.Floor then return end
		-- only inside your own walls (any floor), never outside or in someone else's base
		if plot.Owner ~= player or not insideBase(plot, root.Position) then
			shopEvent:FireClient(player, "Notify", "Place the totem inside your base")
			return
		end
		if (prof.TotemUntil or 0) > os.time() then
			shopEvent:FireClient(player, "Notify", "A totem is already active")
			return
		end
		if (owned(prof, "Totem") or 0) < 1 then return end
		prof.Gear.Totem -= 1
		prof.TotemUntil = os.time() + 600
		if prof.Gear.Totem <= 0 then
			prof.Gear.Totem = nil
			tool:Destroy()
		end
		-- the totem itself is drawn ONLY on the owner's screen (other players don't see it)
		local feet = root.Position - Vector3.new(0, 3, 0)
		shopEvent:FireClient(player, "TotemPlaced", { Position = feet, EndsAt = workspace:GetServerTimeNow() + 600 })
		shopEvent:FireClient(player, "Notify", "Mutation Totem placed! 1.5x mutation chance for 10 minutes")
	end

	local function hookTool(player, tool, g)
		tool.Activated:Connect(function()
			if g.Id == "Cloak" then
				if carrying[player] then
					shopEvent:FireClient(player, "Notify", "Can't go invisible while carrying loot")
				elseif not onCooldown("cloak" .. player.UserId, 10) then
					cloak(player)
				else
					shopEvent:FireClient(player, "Notify", "The cloak is recharging")
				end
			elseif g.Id == "Totem" then
				placeTotem(player, tool)
			elseif g.Id == "Trap" then
				if SNOW.PlaceTrap then SNOW.PlaceTrap(player, tool) end
			elseif g.Id == "MidasHand" then
				-- Swings exactly like the bat (same timing and reach), but knocks people much further
				if carrying[player] then return end -- no swinging while carrying
				SNOW.MidasNext = SNOW.MidasNext or {}
				local now = os.clock()
				if now < (SNOW.MidasNext[player] or 0) then return end
				SNOW.MidasNext[player] = now + 1.5 -- a miss: same as the bat
				if not getRoot(player) then return end
				-- the default sword-slash animation (same as the bat) + a random classic Midas sound
				local anim = Instance.new("StringValue")
				anim.Name = "toolanim"
				anim.Value = "Slash"
				anim.Parent = tool
				local sound = tool.Handle:FindFirstChild("Midas" .. math.random(1, 3))
				if sound then sound:Play() end
				local hit = {}
				local function check()
					local myRoot = getRoot(player)
					if not myRoot then return end
					for _, other in ipairs(Players:GetPlayers()) do
						local oroot = other ~= player and not hit[other] and getRoot(other)
						if oroot then
							local offset = oroot.Position - myRoot.Position
							local flat = offset * Vector3.new(1, 0, 1)
							if offset.Magnitude <= 8 and math.abs(offset.Y) < 6
								and (flat.Magnitude < 2.5 or flat.Unit:Dot(myRoot.CFrame.LookVector) > -0.2) then
								hit[other] = true
								SNOW.MidasNext[player] = os.clock() + STICK_COOLDOWN -- a hit: same as the bat
								if SNOW.Whack then SNOW.Whack(other, player, true) end -- strong knockdown, loot drops
							end
						end
					end
				end
				check()
				task.delay(0.15, check) -- catches players who were a step closer on the attacker's screen
			end
		end)
	end

	-- Keep each player's gear in their backpack (after respawning too)
	local function syncGear(player)
		local prof = profile[player]
		local backpack = player:FindFirstChildOfClass("Backpack")
		if not prof or not backpack or not prof.Gear then return end
		local have = {}
		for _, container in ipairs({ backpack, player.Character }) do
			if container then
				for _, tool in ipairs(container:GetChildren()) do
					local id = tool:IsA("Tool") and tool:GetAttribute("GearId")
					if id == "Trap" then
						local count = prof.Gear.Trap or 0
						if count <= 0 or have[id] then
							tool:Destroy()
						else
							have[id] = true
							local name = "Korblox Trap x" .. count
							if tool.Name ~= name then tool.Name = name end
						end
					elseif id then have[id] = true end
				end
			end
		end
		for _, g in ipairs(GEAR) do
			local v = prof.Gear[g.Id]
			if v and not g.NoTool and (v == true or v > 0) and not have[g.Id] then
				local tool = makeGearTool(g)
				hookTool(player, tool, g)
				tool.Parent = backpack
			end
		end
	end

	-- Effects of the held gear
	task.spawn(function()
		while true do
			task.wait(0.25)
			for _, player in ipairs(Players:GetPlayers()) do
				syncGear(player)
				local char = player.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				local root = char and char:FindFirstChild("HumanoidRootPart")
				if hum and root then
					local held = char:FindFirstChildOfClass("Tool")
					local id = held and held:GetAttribute("GearId")
					-- speed (only touches the normal speed, so carrying slowdowns still work)
					updateSpeed(player,hum,id)
					-- low gravity
					local force = root:FindFirstChild("GearLowGravity")
					if LOWGRAV[id] then
						if not force then
							local att = root:FindFirstChild("RootAttachment") or Instance.new("Attachment", root)
							force = Instance.new("VectorForce")
							force.Name = "GearLowGravity"
							force.Attachment0 = att
							force.RelativeTo = Enum.ActuatorRelativeTo.World
							force.ApplyAtCenterOfMass = true
							force.Parent = root
						end
						force.Force = Vector3.new(0, root.AssemblyMass * workspace.Gravity * LOWGRAV[id], 0)
					elseif force then
						force:Destroy()
					end
				end
				-- the cloak breaks when you grab loot
				if cloaked[player] and carrying[player] then uncloak(player) end
				-- totem timer for the bottom-left HUD
				local prof = profile[player]
				local left = prof and (prof.TotemUntil or 0) - os.time() or 0
				player:SetAttribute("Boost_Totem", left > 0 and math.floor(workspace:GetServerTimeNow() + left) or nil)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		cloaked[player] = nil
		-- their totem goes with them (the next owner of the base shouldn't find it)
		local plot = plotOf[player]
		local totem = plot and plot.Model and plot.Model:FindFirstChild("MutationTotem")
		if totem and totem:GetAttribute("OwnerId") == player.UserId then totem:Destroy() end
	end)

	-- Admin: give gear for free. id = a gear id (e.g. SpeedCoil) or "all"
	-- Real models for the Robux Store's item icons (the client shows them in ViewportFrames)
	do
		local icons = Instance.new("Folder")
		icons.Name = "StoreIcons"
		local function keep(name, part)
			for _, d in ipairs(part:GetDescendants()) do
				if d:IsA("BillboardGui") or d:IsA("Sound") or d:IsA("ProximityPrompt") or d:IsA("BaseScript") then d:Destroy() end
			end
			part.Anchored = true
			part.CFrame = CFrame.new()
			part.Name = name
			part.Parent = icons
		end
		for _, g in ipairs(GEAR) do
			if g.Id == "Trap" or g.Id == "FusionCoil" then
				local tool = makeGearTool(g)
				keep(g.Id, tool.Handle)
				tool:Destroy()
			end
		end
		keep("EpicCrate", makeCratePart(4, nil))
		keep("MythicCrate", makeCratePart(require(ReplicatedStorage.RobuxStore).Mythic.Rarity, nil))
		keep("Gem", makeGemPart({ Id = "Amethyst" }, CFrame.new(), nil)) -- purple reads better than a white diamond
		icons.Parent = ReplicatedStorage
	end

	SNOW.GiveGear = function(player, id)
		local prof = profile[player]
		if not prof then return {} end
		prof.Gear = prof.Gear or {}
		local given = {}
		for _, g in ipairs(GEAR) do
			if id == "all" or string.lower(g.Id) == id or string.lower(g.Name) == id then
				if g.Consumable then
					prof.Gear[g.Id] = math.min(5, (prof.Gear[g.Id] or 0) + 1)
				else
					prof.Gear[g.Id] = true
				end
				table.insert(given, g.Name)
			end
		end
		syncGear(player)
		return given
	end

	SNOW.BuyGear = function(player, id)
		local g = BY_ID[id]
		local prof = profile[player]
		local root = getRoot(player)
		if not g or not prof or not root then return { ok = false } end
		if (root.Position - SNOW.GearStallPos).Magnitude > 40 then return { ok = false, msg = "Walk up to the Gear Shop first" } end
		if prestigeOf(player) < g.Prestige then return { ok = false, msg = "Needs Prestige " .. g.Prestige } end
		if not g.Consumable and owned(prof, id) then return { ok = false, msg = "You already own this" } end
		if g.Consumable and (owned(prof, id) or 0) >= 5 then return { ok = false, msg = "You can hold up to 5" } end
		if onCooldown("gearbuy" .. player.UserId, 1) then return { ok = false } end
		local stat = getStat(player, g.Currency)
		local price = priceOf(player, g)
		if not stat or stat.Value < price then return { ok = false, msg = "Not enough " .. g.Currency } end
		stat.Value -= price
		if g.Consumable then
			prof.Gear[id] = (prof.Gear[id] or 0) + 1
		else
			prof.Gear[id] = true
		end
		syncGear(player)
		return { ok = true, msg = g.NoTool and (g.Name .. " bought! Find the red pad inside your door") or (g.Name .. " bought! It's in your hotbar") }
	end

	------------------------------------------------------------------
	-- KORBLOX TRAP: hidden in your base (only the owner sees it). Freezes an intruder for 4s.
	------------------------------------------------------------------
	local traps = {} -- [player] = { trap parts }
	local trapImmune = {} -- [player] = os.clock() until which they can't be trapped again
	local function placeTrap(player, tool)
		local prof = profile[player]
		local plot = plotOf[player]
		local root = getRoot(player)
		if not prof or not plot or not root then return end
		if plot.Owner ~= player or not insideBase(plot, root.Position) then
			shopEvent:FireClient(player, "Notify", "Place traps inside your base")
			return
		end
		traps[player] = traps[player] or {}
		for k = #traps[player], 1, -1 do
			if not traps[player][k].Parent then table.remove(traps[player], k) end
		end
		if #traps[player] >= 2 then
			shopEvent:FireClient(player, "Notify", "You already have 2 traps placed")
			return
		end
		if (owned(prof, "Trap") or 0) < 1 or onCooldown("trapplace" .. player.UserId, 1) then return end
		prof.Gear.Trap -= 1
		if prof.Gear.Trap <= 0 then prof.Gear.Trap = nil end
		tool:Destroy()
		syncGear(player)
		local feet = root.Position - Vector3.new(0, 2.9, 0)
		-- the server part is invisible to everyone; the owner's screen draws the trap (TrapPlaced)
		local trap = makePart({ Name = "KorbloxTrap", Size = Vector3.new(3.5, 1, 3.5), CFrame = CFrame.new(feet),
			Transparency = 1, CanCollide = false, CanQuery = false, Parent = plot.Model })
		local chomp = Instance.new("Sound")
		chomp.SoundId = "rbxassetid://54061314"
		chomp.Volume = 1
		chomp.Parent = trap
		trap:SetAttribute("OwnerId", player.UserId)
		local trapId = game:GetService("HttpService"):GenerateGUID(false)
		table.insert(traps[player], trap)
		shopEvent:FireClient(player, "TrapPlaced", { Id = trapId, Position = feet })
		shopEvent:FireClient(player, "Notify", "Trap hidden! (" .. #traps[player] .. "/2)")
		trap.Touched:Connect(function(hit)
			local victim = getPlayerFromHit(hit)
			if not victim or victim == player or not trap.Parent then return end
			if (trapImmune[victim] or 0) > os.clock() then return end
			local vroot = getRoot(victim)
			if not vroot then return end
			trapImmune[victim] = os.clock() + 7
			-- snap! frozen in place for 4 seconds (loot stays in their hands: go get it back)
			chomp.Parent = vroot
			chomp:Play()
			game:GetService("Debris"):AddItem(chomp, 3)
			vroot.Anchored = true
			task.delay(4, function()
				if vroot.Parent then vroot.Anchored = false end
			end)
			trap:Destroy()
			shopEvent:FireClient(player, "TrapGone", { Id = trapId })
			shopEvent:FireClient(player, "Notify", "Your trap caught " .. victim.DisplayName .. "!")
			shopEvent:FireClient(victim, "Notify", "You stepped in a trap!")
		end)
	end
	SNOW.PlaceTrap = placeTrap
	Players.PlayerRemoving:Connect(function(player)
		for _, t in ipairs(traps[player] or {}) do t:Destroy() end
		traps[player] = nil
		trapImmune[player] = nil
	end)

end

-- Every second: stands earn cash; signs, doors, prompts and timers update
task.spawn(function()
	while true do
		task.wait(1)
		for _, plot in ipairs(plots) do
			if plot.Owner then
				-- Credit whole dollars as they accrue, even if the player leaves before collecting.
				local before = math.floor(plot.Stored)
				plot.Stored += plotIncome(plot)
				local earned = math.floor(plot.Stored) - before
				local ownerProfile = profile[plot.Owner]
				if ownerProfile and earned > 0 then
					ownerProfile.TotalEarned = (ownerProfile.TotalEarned or 0) + earned
				end
				-- Shop prices use your recent best income from every gem you own (stands + backpack),
				-- slowly drifting down (~1%/min). Emptying stands or gifting gems away doesn't make shop items cheaper.
				local pprof = profile[plot.Owner]
				if pprof then
					local owned = QUEST_POOL.ownedIncome(plot, pprof)
					pprof.PriceIncome = math.max(owned, (pprof.PriceIncome or 0) * 0.99983)
				end
				refreshSign(plot)
				updateDoor(plot)
				for i = 1, #plot.StandParts do
					updateStandPrompts(plot, i)
				end
				for i = 1, #plot.BenchParts do
					updateBench(plot, i)
				end
				if processPending then
					processPending(plot)
				end
			end
			if plot.UpdateStash then
				plot.UpdateStash() -- also clears the stash when a base is left
			end
			-- AUTO OPEN upgrade: finished crates open by themselves while a stand is free
			local owner = plot.Owner
			local oprof = owner and profile[owner]
			if plot.AutoOpenPad then
				setShown(plot.AutoOpenPad, owner ~= nil and floorUnlocked(plot, 2) and not (oprof and oprof.AutoOpen))
			end
			if oprof and oprof.AutoOpen and oprof.AutoOpenOn ~= false then
				for i = 1, #plot.BenchParts do
					local state = plot.Benches[i]
					if state and not state.Opening and os.time() >= state.EndsAt and firstFreeStand(plot) then
						onBench(plot, i, owner, true)
						break -- one per second so each opening is visible
					end
				end
			end
		end
	end
end)

-- Several times a second: catch thieves and deliver stolen gems
task.spawn(function()
	while true do
		task.wait(0.2)
		for player, carry in pairs(carrying) do
			local root = getRoot(player)
			if root and carry.HiddenDrop then
				local home=plotOf[player]
				if home and insideBase(home,root.Position) then SNOW.RevealHome(player,home,carry) end
			elseif root and carry.FromPlot then
				-- Owner caught the thief? Loot snaps back.
				local victim = carry.FromPlot.Owner
				local victimRoot = victim and victim.UserId == carry.VictimId and getRoot(victim)
				if CATCH_DISTANCE > 0 and victimRoot and (victimRoot.Position - root.Position).Magnitude <= CATCH_DISTANCE then
					dropCarry(player)
					continue
				end

				-- Thief made it home with a gem? First free stand, or the backpack if the stands are full.
				local myPlot = plotOf[player]
				if carry.Kind == "Gem" and myPlot and insideBase(myPlot, root.Position) then
					carry.Gem.Fav = nil -- a stolen gem isn't the thief's favorite
					local slot = firstFreeStand(myPlot)
					if not slot and backpackRoom(player) then
						endCarry(player)
						local prof = profile[player]
						prof.Backpack = prof.Backpack or {}
						Social.RecordGem(prof,carry.Gem,"steal")
						table.insert(prof.Backpack, carry.Gem)
						prof.Steals = (prof.Steals or 0) + 1
						questProgress(player, "Steal")
						shopEvent:FireClient(player, "Notify", gemName(carry.Gem) .. " went to your Backpack (stands are full)")
						Social.TellVictim(carry, player.DisplayName .. " stole your " .. Social.LootName(carry) .. "!")
						refreshSign(carry.FromPlot)
					elseif slot then
						endCarry(player)
						myPlot.StandGems[slot] = carry.Gem
						Social.TryGroupOffer(player,true)
						Social.RecordGem(profile[player],carry.Gem,"steal")
						local prof = profile[player]
						if prof then
							prof.Steals = (prof.Steals or 0) + 1
						end
						questProgress(player, "Steal")
						Social.TellVictim(carry, player.DisplayName .. " stole your " .. Social.LootName(carry) .. "!")
						showStandGem(myPlot, slot)
						refreshSign(myPlot)
						refreshSign(carry.FromPlot)
					end
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- CRATES
------------------------------------------------------------------
-- free = true: no price (a crate that was already bought and got dropped)
-- free = a number: price multiplier (Crate Rain uses 0.5 = half price)
local function spawnCrateAt(rarity, position, free, manualDrop, hiddenDrop, rewardPaid, collectorBonus)
	local r = RARITIES[rarity]
	local price = (free == true and 0) or math.floor((r.Price or 0) * (type(free) == "number" and free or 1))
	local crate = makeCratePart(rarity, nil)
	crate:SetAttribute("PickupPrice",price)
	crate.CFrame = CFrame.new(position)
	crate.Anchored = false
	crate.CollisionGroup = "Crates"
	for _,part in ipairs(crate:GetDescendants()) do
		if part:IsA("BasePart") then part.CollisionGroup = "Crates" end
	end
	if r.Name == "Divine" then
		local shine = Instance.new("Sparkles")
		shine.SparkleColor = Color3.fromRGB(255,230,135)
		shine.Parent = crate
	end
	if collectorBonus then crate:SetAttribute("CollectorBonus",true) end
	crate.Parent = cratesFolder
	if position.Y > 30 then
		-- From the sky: fall slowly enough to watch, with a gentle spin (effects: CrateDrops)
		local hold = Instance.new("Attachment")
		hold.Name = "SoftFall"
		hold.Parent = crate
		local lift = Instance.new("VectorForce")
		lift.Attachment0 = hold
		lift.ApplyAtCenterOfMass = true
		lift.RelativeTo = Enum.ActuatorRelativeTo.World
		lift.Force = Vector3.new(0, crate.AssemblyMass * workspace.Gravity * 0.68, 0)
		lift.Parent = hold
		crate.AssemblyAngularVelocity = Vector3.new(0, 2.5, 0)
		task.spawn(function()
			local limit = os.clock() + 5
			repeat task.wait(0.05) until not crate.Parent or os.clock() > limit or crate.AssemblyLinearVelocity.Y > -4 and crate.Position.Y < position.Y - 10
			hold:Destroy()
		end)
	end
	if price > 0 then
		local tag = addLabel(crate, "$" .. formatNumber(price), 110, 26, 4.5)
		tag.TextColor3 = Color3.fromRGB(110, 255, 120)
	end

	local pickup = makePrompt(crate, price > 0 and ("Buy $" .. formatNumber(price)) or "Pick up", price > 0 and 0.5 or 0.2)
	pickup.ObjectText = SNOW.CrateName(r)
	pickup.Triggered:Connect(function(player)
		if carrying[player] or crate:GetAttribute("Taken") then return end
		if not plotOf[player] then return end -- need a base to carry crates to
		if not getRoot(player) then return end

		if price > 0 then
			local cash = getStat(player, "Cash")
			if not cash or cash.Value < price then
				shopEvent:FireClient(player, "Notify", "You need $" .. formatNumber(price) .. " for this crate")
				return
			end
			cash.Value -= price
		end
		crate:SetAttribute("Taken", true)
		pickup:Destroy()
		startCarry(player, { Kind = "Crate", Rarity = rarity, RewardPaid=price>0 or rewardPaid==true, Paid = price, HiddenDrop = prestigeOf(player)>=1 and hiddenDrop or nil }, crate) -- Paid: refunded if knocked out of your hands
		if not manualDrop then questProgress(player, "Pickup") end
	end)

	task.delay(collectorBonus and 60 or CRATE_DESPAWN, function()
		if crate.Parent == cratesFolder and not crate:GetAttribute("Taken") then
			crate:Destroy()
		end
	end)
	return crate
end

-- A voluntary drop transfers the crate, not a second purchase or a refund.
shopEvent.OnServerEvent:Connect(function(player, action, held)
	if action ~= "DropCrate" then return end
	local carry = carrying[player]
	if not carry or carry.Kind ~= "Crate" or carry.Part ~= held or held.Parent ~= player.Character then return end
	local root = getRoot(player)
	if not root or onCooldown(held, 0.6) then return end
	if carry.FromPlot then
		dropCarry(player)
		shopEvent:FireClient(player, "Notify", "Stolen crate returned to its owner")
		return
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = {player.Character, cratesFolder}
	params.RespectCanCollide = true
	local forward = root.CFrame.LookVector * 5
	local origin = root.Position + Vector3.new(0, 0.5, 0)
	local hit = workspace:Blockcast(CFrame.new(origin), Vector3.new(3, 3, 3), forward, params)
	local position = origin + forward.Unit * (hit and math.max(0, hit.Distance - 0.15) or 5)
	local floor = workspace:Raycast(position, Vector3.new(0,-12,0), params)
	if not floor or floor.Normal.Y < 0.55 then
		shopEvent:FireClient(player, "Notify", "Move to level ground to drop your crate")
		return
	end
	local dropped = spawnCrateAt(carry.Rarity, floor.Position + Vector3.new(0,2,0), true, true, carry.HiddenDrop,carry.RewardPaid)
	if dropped then endCarry(player) end
end)

-- Crates land anywhere on the island (not just the middle), but only on open ground:
-- never on a roof, stall, obby or tree top, and never inside someone's base.
local crateRayParams = RaycastParams.new()
crateRayParams.FilterType = Enum.RaycastFilterType.Exclude
local function randomCratePosition(forPickup)
	local maxR = ISLAND_SIZE / 2 - 40 -- stay off the very edge (crates can roll when they land)
	local ignore = { cratesFolder }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(ignore, p.Character) end
	end
	crateRayParams.FilterDescendantsInstances = ignore
	for _ = 1, 25 do
		local angle = math.random() * 2 * math.pi
		local distance = 15 + math.sqrt(math.random()) * (maxR - 15) -- sqrt: spread evenly over the whole area
		local x, z = math.cos(angle) * distance, math.sin(angle) * distance
		local ground = Vector3.new(x, 0, z)
		local inBase = false
		for _, plot in ipairs(plots) do
			if plot.BaseCFrame then
				local rel = plot.BaseCFrame:PointToObjectSpace(ground)
				if math.abs(rel.X) <= plot.Width / 2 + 8 and math.abs(rel.Z) <= plot.Depth / 2 + 8 then
					inBase = true
					break
				end
			end
		end
		if not inBase then
			-- what's straight below? Only accept low ground (grass, plaza, paths), nothing on top of things
			local hit = workspace:Raycast(Vector3.new(x, 250, z), Vector3.new(0, -300, 0), crateRayParams)
			if hit and hit.Position.Y < 2.5 then
				if forPickup then
					if hit.Position.Y>=-.1 and hit.Normal.Y>.95 then return hit.Position end
					continue
				end
				return Vector3.new(x, 80, z)
			end
		end
	end
	if forPickup then return nil end
	-- fallback: somewhere near the plaza
	local angle = math.random() * 2 * math.pi
	return Vector3.new(math.cos(angle) * 20, 80, math.sin(angle) * 20)
end

-- World spawn logic follows the dig site builder below.

-- Small plaza pickups use independent slots, outside the crate population.
do
	local folder=Instance.new("Folder",world)
	folder.Name="GroundPickups"
	local live={}
	local limits=DataStoreService:GetDataStore(game:GetService("RunService"):IsStudio() and "GroundGems_Test_v1" or "GroundGems_v1")
	local capped=setmetatable({},{__mode="k"})
	local function reserveGem(player)
		local day=today()
		if capped[player]==day then return false end
		-- An atomic daily counter also covers fast rejoins into another server.
		local ok,entry=pcall(function()
			return limits:UpdateAsync(tostring(player.UserId),function(old)
				local used=old and old.day==day and old.count or 0
				if used>=50 or (old and old.day>day) then return nil end
				return {day=day,count=used+1}
			end)
		end)
		if not ok then warn("Ground Gem check failed",entry) return false end
		if not entry or entry.count>=50 then capped[player]=day end
		return entry~=nil
	end

	local function pay(player,gem)
		local plot=plotOf[player]
		local wallet=getStat(player,gem and "Gems" or "Cash")
		if not plot or not wallet or not saveAllowed[player] then return end
		if gem and not reserveGem(player) then return end
		if not player.Parent or not saveAllowed[player] or not wallet.Parent then return end
		local amount=gem and 1 or math.max(25,math.floor(plotIncome(plot)*10))
		wallet.Value+=amount
		return gem and "+1 Gem" or "+$"..formatMoney(amount)
	end

	local function spot()
		for _=1,6 do
			local ground=randomCratePosition(true)
			if not ground then break end
			local center=ground+Vector3.new(0,1.6,0)
			local clear=true
			for part in pairs(live) do
				if (part.Position-center).Magnitude<13 then clear=false break end
			end
			if clear and #workspace:GetPartBoundsInBox(CFrame.new(center),Vector3.new(5,2.6,5))==0 then return center end
		end
	end

	local function spawnSlot(gem)
		if not folder.Parent then return end
		local pos=spot()
		if not pos then task.delay(3,spawnSlot,gem) return end
		local color=gem and Color3.fromRGB(57,232,255) or Color3.fromRGB(255,209,59)
		local box=makePart({Name=gem and "GemPickup" or "CashPickup",Size=Vector3.new(3,3,3),Position=pos,
			CanCollide=false,CanQuery=false,Transparency=1,Parent=folder})
		live[box]=true
		local function piece(size,cf,tint,material,shape)
			return makePart({Name="Token",Size=size,CFrame=cf,Color=tint,Material=material,Shape=shape,
				CanCollide=false,CanTouch=false,CanQuery=false,Parent=box})
		end
		if gem then
			local token=piece(Vector3.one*2.3,CFrame.new(pos),color,Enum.Material.Glass)
			if token then require(script.Parent.GemModels).Apply(token,"GroundGem",1) end
		else
			for i=0,2 do
				local cf=CFrame.new(pos+Vector3.new(i==1 and .18 or 0,i*.32-.6,0))*CFrame.Angles(0,0,math.pi/2)
				piece(Vector3.new(.32,1.85,1.85),cf,i==1 and Color3.fromRGB(232,142,24) or color,Enum.Material.Metal,Enum.PartType.Cylinder)
			end
		end
		local mark=addLabel(box,gem and "◆" or "$",32,34,1.6)
		mark.TextColor3=color
		mark.Parent.MaxDistance=50
		local busy=false
		box.Touched:Connect(function(hit)
			if busy or not live[box] then return end
			local player=getPlayerFromHit(hit)
			local root=player and getRoot(player)
			local hum=root and player.Character:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health<=0 or (root.Position-pos).Magnitude>6 then return end
			busy=true
			local reward=pay(player,gem)
			if not reward then busy=false return end
			live[box]=nil
			box:Destroy()
			task.delay(20,spawnSlot,gem)
			if not root.Parent then return end
			playSound(root,SOUNDS.Collect,.45,gem and 1.25 or 1)
			local text=addLabel(root,reward,150,38,3)
			text.TextColor3=color
			local tag=text.Parent
			game:GetService("TweenService"):Create(tag,TweenInfo.new(.85),{StudsOffset=Vector3.new(0,5.5,0)}):Play()
			game:GetService("Debris"):AddItem(tag,1)
		end)
	end
	task.defer(function()
		for slot=1,12 do spawnSlot(slot<=2) end
	end)
end

------------------------------------------------------------------
-- LATE-GAME CRATES
-- Ancient: a dig site (mound with a glowing X) appears somewhere; hold E to dig the crate up.
-- Divine crates sparkle while falling.
-- Both can appear at any prestige.
-- (Wrapped in do...end so these don't count towards the script's 200 top-level locals.)
------------------------------------------------------------------
do

local ANCIENT_TIER, DIVINE_TIER
for i, r in ipairs(RARITIES) do
	if r.Name == "Ancient" then ANCIENT_TIER = i elseif r.Name == "Divine" then DIVINE_TIER = i end
end
local ANCIENT_LIFETIME = 240
local DIG_TIME = 4                  -- seconds to hold E



local digSite = nil
local function spawnDigSite()
	local r = RARITIES[ANCIENT_TIER]
	local pos = randomCratePosition()
	local hit = workspace:Raycast(Vector3.new(pos.X, 250, pos.Z), Vector3.new(0, -300, 0), crateRayParams)
	local ground = Vector3.new(pos.X, hit and hit.Position.Y or 0, pos.Z)
	local mound = makePart({ Name = "DigSite", Size = Vector3.new(7, 2.2, 7), CFrame = CFrame.new(ground),
		Color = Color3.fromRGB(120, 85, 55), Material = Enum.Material.Ground, CanCollide = false })
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = mound
	for _, a in ipairs({ 45, -45 }) do -- the X marks the spot
		makePart({ Name = "X", Size = Vector3.new(4.5, 0.25, 0.8), CFrame = CFrame.new(ground + Vector3.new(0, 1.05, 0)) * CFrame.Angles(0, math.rad(a), 0),
			Color = Color3.fromRGB(255, 200, 70), Material = Enum.Material.Neon, CanCollide = false, CanQuery = false, Parent = mound })
	end
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 215, 110))
	sparkle.LightEmission = 1
	sparkle.Rate = 6
	sparkle.Lifetime = NumberRange.new(1, 1.6)
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.SpreadAngle = Vector2.new(40, 40)
	sparkle.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.6), NumberSequenceKeypoint.new(1, 0) })
	sparkle.Parent = mound
	addLight(mound, Color3.fromRGB(255, 200, 90), 12)
	local label = addLabel(mound, "Ancient Crate\nburied here", 150, 40, 4)
	label.TextColor3 = r.Color
	local tag = addLabel(mound, "$" .. formatNumber(r.Price), 110, 26, 6.5)
	tag.TextColor3 = Color3.fromRGB(110, 255, 120)

	local prompt = makePrompt(mound, "Dig up $" .. formatNumber(r.Price), DIG_TIME)
	prompt.ObjectText = "Ancient Crate"
	prompt.Triggered:Connect(function(player)
		if carrying[player] or not mound.Parent then return end
		if not plotOf[player] or not getRoot(player) then return end

		local cash = getStat(player, "Cash")
		if not cash or cash.Value < r.Price then
			shopEvent:FireClient(player, "Notify", "You need $" .. formatNumber(r.Price) .. " to dig this up")
			return
		end
		cash.Value -= r.Price
		mound:Destroy()
		digSite = nil
		startCarry(player, { Kind = "Crate", Rarity = ANCIENT_TIER, RewardPaid=r.Price>0, Paid = r.Price }, makeCratePart(ANCIENT_TIER, nil))
		questProgress(player, "Pickup")
	end)
	mound.Parent = cratesFolder
	digSite = mound
	task.delay(ANCIENT_LIFETIME, function()
		if mound.Parent then mound:Destroy() end
		if digSite == mound then digSite = nil end
	end)
end

SNOW.WorldPool={}
local pity={}
local ordinary,total={},0
local function priorWeight(id)
	local r=RARITIES[id]
	return r.Weight>0 and r.Weight or (r.Name=="Ancient" and .08 or .015)
end
for id,r in ipairs(RARITIES) do
	if not r.Event and not r.Merchant then table.insert(ordinary,id) end
end
local rates={.003,.0008,.00015}
local minutes={30,60,120}
for i,id in ipairs(ordinary) do
	local rank=i-#ordinary+3
	if rank>0 then
		table.insert(pity,{id=id,interval=minutes[rank]*60,due=time()+minutes[rank]*60})
		table.insert(SNOW.WorldPool,{id=id,chance=rates[rank]})
	else
		total+=priorWeight(id)
	end
end
for i=1,#ordinary-3 do
	local id=ordinary[i]
	table.insert(SNOW.WorldPool,{id=id,chance=.99605*priorWeight(id)/total})
end
-- Extra world drops never consume pity or replace scheduled crates.
function SNOW.CollectorDrop()
	return SNOW.BonusDrop(2)
end
function SNOW.BonusDrop(multiplier)
	local totalWeight=0
	for _,tier in ipairs(SNOW.WorldPool) do
		totalWeight+=tier.chance*(tier.id==1 and 1 or multiplier)
	end
	local draw=math.random()*totalWeight
	for _,tier in ipairs(SNOW.WorldPool) do
		draw-=tier.chance*(tier.id==1 and 1 or multiplier)
		if draw<0 then
			return spawnCrateAt(tier.id,randomCratePosition(),nil,false,SNOW.HiddenDrop(tier.id),nil,true)
		end
	end
end

function SNOW.WorldDrop(now)
	local rarity
	-- Oldest deadline wins. Never replace an existing crate or exceed the cap.
	local due
	for _,entry in ipairs(pity) do
		if entry.due<=now and (not due or entry.due<=due.due) then due=entry end
	end
	if due then
		rarity=due.id
	elseif bloodMoonActive and math.random()<BLOOD_CRATE_CHANCE then
		rarity=BLOOD_TIER
	elseif SNOW.Active and math.random()<SNOW.CrateChance then
		rarity=SNOW.Tier
	elseif SNOW.HN.Active and math.random()<SNOW.HN.CrateChance then
		rarity=SNOW.HN.Tier
	elseif SNOW.Xmas.active() and math.random()<SNOW.Xmas.WorldChance then
		rarity=SNOW.Xmas.Tier
	else
		rarity=rollCrateRarity()
	end
	if rarity==ANCIENT_TIER and digSite and digSite.Parent then rarity=1 end
	if rarity==ANCIENT_TIER then
		spawnDigSite()
	else
		if rarity==DIVINE_TIER then announceEvent:FireAllClients("", "A sparkling Divine Crate is dropping!", "Divine") end
		spawnCrateAt(rarity,randomCratePosition(),nil,false,SNOW.HiddenDrop(rarity))
	end
	for _,entry in ipairs(pity) do
		if entry.id==rarity then entry.due=now+entry.interval end
	end
	return rarity
end
end -- late-game crates

------------------------------------------------------------------
-- BLOOD MOON: red sky, Blood Crates, and the Bloody mutation
------------------------------------------------------------------
local Lighting = game:GetService("Lighting")
local savedLighting = nil

local function setBloodSky(on)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if on then
		savedLighting = {
			ClockTime = Lighting.ClockTime, Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
			FogColor = Lighting.FogColor, FogStart = Lighting.FogStart, FogEnd = Lighting.FogEnd,
			Brightness = Lighting.Brightness,
		}
		-- A huge moon, lots of stars and dark red clouds
		if sky then
			savedLighting.MoonSize = sky.MoonAngularSize
			savedLighting.StarCount = sky.StarCount
			sky.MoonAngularSize = 45
			sky.StarCount = 5000
		end
		if clouds then
			savedLighting.CloudColor = clouds.Color
			savedLighting.CloudCover = clouds.Cover
			clouds.Color = Color3.fromRGB(90, 10, 15)
			clouds.Cover = 0.7
		end
		Lighting.Brightness = 1.6
		if atmosphere then
			savedLighting.AtmoColor = atmosphere.Color
			savedLighting.AtmoDecay = atmosphere.Decay
			savedLighting.AtmoDensity = atmosphere.Density
			savedLighting.AtmoHaze = atmosphere.Haze
			savedLighting.AtmoGlare = atmosphere.Glare
			atmosphere.Color = Color3.fromRGB(140, 25, 30)
			atmosphere.Decay = Color3.fromRGB(45, 0, 5)
			atmosphere.Density = 0.33
			atmosphere.Haze = 1.4
			atmosphere.Glare = 0.6
		end
		Lighting.ClockTime = 0
		Lighting.Ambient = Color3.fromRGB(90, 35, 40)
		Lighting.OutdoorAmbient = Color3.fromRGB(140, 60, 65)
		Lighting.FogColor = Color3.fromRGB(45, 0, 5)
		Lighting.FogStart = 60
		Lighting.FogEnd = 600
		local tint = Lighting:FindFirstChild("BloodMoonTint") or Instance.new("ColorCorrectionEffect")
		tint.Name = "BloodMoonTint"
		tint.TintColor = Color3.fromRGB(255, 195, 195) -- also turns the moon blood red
		tint.Saturation = 0.05
		tint.Contrast = 0.12
		tint.Parent = Lighting
	elseif savedLighting then
		Lighting.ClockTime = savedLighting.ClockTime
		Lighting.Ambient = savedLighting.Ambient
		Lighting.OutdoorAmbient = savedLighting.OutdoorAmbient
		Lighting.FogColor = savedLighting.FogColor
		Lighting.FogStart = savedLighting.FogStart
		Lighting.FogEnd = savedLighting.FogEnd
		Lighting.Brightness = savedLighting.Brightness
		if atmosphere and savedLighting.AtmoColor then
			atmosphere.Color = savedLighting.AtmoColor
			atmosphere.Decay = savedLighting.AtmoDecay
			atmosphere.Density = savedLighting.AtmoDensity
			atmosphere.Haze = savedLighting.AtmoHaze
			atmosphere.Glare = savedLighting.AtmoGlare
		end
		if sky and savedLighting.MoonSize then
			sky.MoonAngularSize = savedLighting.MoonSize
			sky.StarCount = savedLighting.StarCount
		end
		if clouds and savedLighting.CloudColor then
			clouds.Color = savedLighting.CloudColor
			clouds.Cover = savedLighting.CloudCover
		end
		local tint = Lighting:FindFirstChild("BloodMoonTint")
		if tint then
			tint:Destroy()
		end
		savedLighting = nil
	end
end

-- During the Blood Moon, gems already on stands can turn Bloody too (like weather in Grow a Garden)
local STAND_MUTATE_EVERY = 60     -- seconds between rolls
local STAND_MUTATE_CHANCE = 0.025  -- chance per gem per roll (Mutation King multiplies this)
local STAND_MUTATION = "Bloody"

local function mutateStandGems(mutationName, chance)
	mutationName = mutationName or STAND_MUTATION
	chance = chance or STAND_MUTATE_CHANCE
	for _, plot in pairs(plots) do
		local owner = plot.Owner
		if owner then
			for i, gem in pairs(plot.StandGems) do
				local def = gem and GEMS[gem.Id]
				if def and i <= plot.Stands then
					local list = gem.Mutation and gem.Mutation:split(" ") or {}
					if not table.find(list, mutationName)
						and math.random() < chance * mutationMultFor(owner) then
						table.insert(list, mutationName)
						gem.Mutation = table.concat(list, " ")
						markMutations(owner, gem)
						showStandGem(plot, i)
						local SOURCE = {
							Festive = { "Christmas", Color3.fromRGB(35,230,110) },
							Frozen = { "The Snowstorm", Color3.fromRGB(150, 220, 255) },
							Scorched = { "High Noon", Color3.fromRGB(255, 140, 40) },
							Golden = { "High Noon", Color3.fromRGB(255, 200, 40) },
							Zombified = { "The Graveyard", Color3.fromRGB(110, 210, 80) },
							Wet = { "The Rain", Color3.fromRGB(90, 150, 230) },
							Rainbow = { "The Rain", Color3.fromRGB(255, 120, 200) },
						}
						local src = SOURCE[mutationName] or { "The Blood Moon", Color3.fromRGB(200, 0, 0) }
						flash(plot.StandCaps[i], src[2])
						local name=def.DisplayName or gem.Id
						shopEvent:FireClient(owner,"Notify",mutationName=="Festive" and (name.." is feeling festive!")
							or (src[1].." turned your "..name.." "..mutationName.."!"))
						-- no chat message here: only the owner's own notice (it was cluttering chat)
					end
				end
			end
		end
	end
end

local function startBloodMoon()
	if Social.AnyEventActive() then return end
	bloodMoonActive = true
	workspace:SetAttribute("BloodMoonEndsAt", workspace:GetServerTimeNow() + BLOOD_MOON_DURATION)
	setBloodSky(true)
	SNOW.Decor.Blood(true)
	announceEvent:FireAllClients("", "The Blood Moon rises! Blood Moon Crates are falling and gems can turn Bloody", "BloodMoon")
	for _ = 1, 3 do
		spawnCrateAt(BLOOD_TIER, randomCratePosition())
	end
	task.spawn(function()
		while true do
			task.wait(STAND_MUTATE_EVERY)
			if not bloodMoonActive then break end
			mutateStandGems()
		end
	end)
	task.delay(BLOOD_MOON_DURATION, function()
		bloodMoonActive = false
		workspace:SetAttribute("BloodMoonEndsAt", nil)
		setBloodSky(false)
		SNOW.Decor.Blood(false)
		announceEvent:FireAllClients("", "The Blood Moon fades... until next time", "BloodMoonEnd")
	end)
end

------------------------------------------------------------------
-- SNOWSTORM: cold sky with falling snow (client), Snow Crates, the Frozen mutation
------------------------------------------------------------------
local function setSnowSky(on)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if on then
		SNOW.Saved = {
			ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
		}
		if atmosphere then
			SNOW.Saved.Atmo = { atmosphere.Color, atmosphere.Decay, atmosphere.Density, atmosphere.Haze, atmosphere.Glare }
			atmosphere.Color = Color3.fromRGB(215, 225, 240)
			atmosphere.Decay = Color3.fromRGB(150, 165, 190)
			atmosphere.Density = 0.45
			atmosphere.Haze = 2.5
			atmosphere.Glare = 0
		end
		if clouds then
			SNOW.Saved.Clouds = { clouds.Cover, clouds.Density, clouds.Color }
			clouds.Cover = 0.9
			clouds.Density = 0.8
			clouds.Color = Color3.fromRGB(200, 205, 215)
		end
		Lighting.ClockTime = 13
		Lighting.Brightness = 1.8
		Lighting.Ambient = Color3.fromRGB(110, 120, 140)
		Lighting.OutdoorAmbient = Color3.fromRGB(165, 175, 200)
		local tint = Lighting:FindFirstChild("SnowTint") or Instance.new("ColorCorrectionEffect")
		tint.Name = "SnowTint"
		tint.TintColor = Color3.fromRGB(225, 240, 255)
		tint.Saturation = -0.15
		tint.Brightness = 0.03
		tint.Parent = Lighting
	elseif SNOW.Saved then
		local s = SNOW.Saved
		Lighting.ClockTime = s.ClockTime
		Lighting.Brightness = s.Brightness
		Lighting.Ambient = s.Ambient
		Lighting.OutdoorAmbient = s.OutdoorAmbient
		if atmosphere and s.Atmo then
			atmosphere.Color, atmosphere.Decay, atmosphere.Density, atmosphere.Haze, atmosphere.Glare = table.unpack(s.Atmo)
		end
		if clouds and s.Clouds then
			clouds.Cover, clouds.Density, clouds.Color = table.unpack(s.Clouds)
		end
		local tint = Lighting:FindFirstChild("SnowTint")
		if tint then tint:Destroy() end
		SNOW.Saved = nil
	end
end

local function startSnowstorm()
	if Social.AnyEventActive() then return end
	SNOW.Active = true
	workspace:SetAttribute("SnowstormEndsAt", workspace:GetServerTimeNow() + SNOW.Duration)
	setSnowSky(true)
	SNOW.Decor.Snow(true)
	announceEvent:FireAllClients("", "A Snowstorm rolls in! Snow Crates are falling and gems can turn Frozen", "Snowstorm")
	for _ = 1, 3 do
		spawnCrateAt(SNOW.Tier, randomCratePosition())
	end
	task.spawn(function()
		while true do
			task.wait(STAND_MUTATE_EVERY)
			if not SNOW.Active then break end
			mutateStandGems("Frozen", SNOW.StandChance)
		end
	end)
	task.delay(SNOW.Duration, function()
		SNOW.Active = false
		workspace:SetAttribute("SnowstormEndsAt", nil)
		setSnowSky(false)
		SNOW.Decor.Snow(false)
		announceEvent:FireAllClients("", "The Snowstorm clears up", "SnowstormEnd")
	end)
end
SNOW.Start = startSnowstorm

-- Sky presets for the newer events. Saves the lighting and puts it back afterwards.
SNOW.Sky = function(preset, on)
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local clouds = workspace.Terrain:FindFirstChildOfClass("Clouds")
	if on then
		local p = preset == "Rain" and {
			Clock = 14, Brightness = 1.3, Ambient = Color3.fromRGB(100, 108, 120), Outdoor = Color3.fromRGB(135, 145, 160),
			Atmo = { Color3.fromRGB(170, 180, 195), Color3.fromRGB(100, 110, 125), 0.42, 2.2, 0 },
			Clouds = { 0.95, 0.85, Color3.fromRGB(120, 125, 135) },
			Tint = Color3.fromRGB(225, 232, 245), Saturation = -0.2, Contrast = 0.05,
		} or preset == "HighNoon" and {
			Clock = 12, Brightness = 3.2, Ambient = Color3.fromRGB(150, 120, 90), Outdoor = Color3.fromRGB(210, 175, 130),
			Atmo = { Color3.fromRGB(255, 215, 160), Color3.fromRGB(210, 140, 70), 0.33, 1.8, 1.2 },
			Clouds = { 0.15, 0.4, Color3.fromRGB(255, 240, 220) },
			Tint = Color3.fromRGB(255, 236, 210), Saturation = 0.12, Contrast = 0.08,
		} or {
			Clock = 0.5, Brightness = 2, Ambient = Color3.fromRGB(85, 110, 85), Outdoor = Color3.fromRGB(130, 165, 130),
			Atmo = { Color3.fromRGB(120, 155, 110), Color3.fromRGB(40, 65, 40), 0.38, 2, 0 },
			Clouds = { 0.8, 0.7, Color3.fromRGB(60, 75, 60) },
			Tint = Color3.fromRGB(205, 240, 200), Saturation = -0.3, Contrast = 0.1,
		}
		SNOW.SkySaved = {
			ClockTime = Lighting.ClockTime, Brightness = Lighting.Brightness,
			Ambient = Lighting.Ambient, OutdoorAmbient = Lighting.OutdoorAmbient,
		}
		if atmosphere then
			SNOW.SkySaved.Atmo = { atmosphere.Color, atmosphere.Decay, atmosphere.Density, atmosphere.Haze, atmosphere.Glare }
			atmosphere.Color, atmosphere.Decay, atmosphere.Density, atmosphere.Haze, atmosphere.Glare = table.unpack(p.Atmo)
		end
		if clouds then
			SNOW.SkySaved.Clouds = { clouds.Cover, clouds.Density, clouds.Color }
			clouds.Cover, clouds.Density, clouds.Color = table.unpack(p.Clouds)
		end
		Lighting.ClockTime = p.Clock
		Lighting.Brightness = p.Brightness
		Lighting.Ambient = p.Ambient
		Lighting.OutdoorAmbient = p.Outdoor
		local tint = Lighting:FindFirstChild("EventTint") or Instance.new("ColorCorrectionEffect")
		tint.Name = "EventTint"
		tint.TintColor = p.Tint
		tint.Saturation = p.Saturation
		tint.Contrast = p.Contrast
		tint.Parent = Lighting
	elseif SNOW.SkySaved then
		local s = SNOW.SkySaved
		Lighting.ClockTime, Lighting.Brightness = s.ClockTime, s.Brightness
		Lighting.Ambient, Lighting.OutdoorAmbient = s.Ambient, s.OutdoorAmbient
		if atmosphere and s.Atmo then
			atmosphere.Color, atmosphere.Decay, atmosphere.Density, atmosphere.Haze, atmosphere.Glare = table.unpack(s.Atmo)
		end
		if clouds and s.Clouds then
			clouds.Cover, clouds.Density, clouds.Color = table.unpack(s.Clouds)
		end
		local tint = Lighting:FindFirstChild("EventTint")
		if tint then tint:Destroy() end
		SNOW.SkySaved = nil
	end
end

-- HIGH NOON: blazing sun, desert plaza, High Noon Crates, Scorched (and a little Golden)
SNOW.HN.Start = function()
	local HN = SNOW.HN
	if Social.AnyEventActive() then return end
	HN.Active = true
	workspace:SetAttribute("HighNoonEndsAt", workspace:GetServerTimeNow() + HN.Duration)
	SNOW.Sky("HighNoon", true)
	SNOW.Decor.HighNoon(true)
	announceEvent:FireAllClients("", "It's High Noon! High Noon Crates are falling and gems can get Scorched", "HighNoon")
	for _ = 1, 3 do
		spawnCrateAt(HN.Tier, randomCratePosition())
	end
	task.spawn(function()
		while true do
			task.wait(STAND_MUTATE_EVERY)
			if not HN.Active then break end
			mutateStandGems("Scorched", HN.StandChance)
			mutateStandGems("Golden", HN.GoldenStandChance)
		end
	end)
	task.delay(HN.Duration, function()
		HN.Active = false
		workspace:SetAttribute("HighNoonEndsAt", nil)
		SNOW.Sky("HighNoon", false)
		SNOW.Decor.HighNoon(false)
		announceEvent:FireAllClients("", "The sun sets on High Noon", "HighNoonEnd")
	end)
end

-- RAIN: grey sky and rain (drawn on each screen by WeatherFX), Wet + a tiny bit of Rainbow
SNOW.Rain.Start = function()
	local R = SNOW.Rain
	if Social.AnyEventActive() then return end
	R.Active = true
	workspace:SetAttribute("RainEndsAt", workspace:GetServerTimeNow() + R.Duration)
	SNOW.Sky("Rain", true)
	announceEvent:FireAllClients("", "It's raining! Gems can get Wet (and maybe even Rainbow)", "Rain")
	task.spawn(function()
		while true do
			task.wait(STAND_MUTATE_EVERY)
			if not R.Active then break end
			mutateStandGems("Wet", R.StandChance)
			mutateStandGems("Rainbow", R.RainbowStandChance)
		end
	end)
	task.delay(R.Duration, function()
		R.Active = false
		workspace:SetAttribute("RainEndsAt", nil)
		SNOW.Sky("Rain", false)
		announceEvent:FireAllClients("", "The rain stops", "RainEnd")
	end)
end

-- GRAVEYARD (ADMIN ABUSE): only an admin can start it
SNOW.Grave.Start = function()
	local G = SNOW.Grave
	if Social.AnyEventActive() then return end
	G.Active = true
	workspace:SetAttribute("GraveyardEndsAt", workspace:GetServerTimeNow() + G.Duration)
	SNOW.Sky("Graveyard", true)
	SNOW.Decor.Grave(true)
	announceEvent:FireAllClients("", "ADMIN ABUSE! The Graveyard rises: 1.5x cash, faster unboxing, quick restocks and Zombified gems", "Graveyard")
	if Social.RestockSoon then Social.RestockSoon() end
	task.spawn(function()
		while true do
			task.wait(STAND_MUTATE_EVERY)
			if not G.Active then break end
			mutateStandGems("Zombified", G.StandChance)
		end
	end)
	task.delay(G.Duration, function()
		G.Active = false
		workspace:SetAttribute("GraveyardEndsAt", nil)
		SNOW.Sky("Graveyard", false)
		SNOW.Decor.Grave(false)
		announceEvent:FireAllClients("", "The dead go back to sleep... for now", "GraveyardEnd")
	end)
end

Social.AnyEventActive = function()
	return bloodMoonActive or SNOW.Active or SNOW.HN.Active or SNOW.Grave.Active or SNOW.Rain.Active
end
SNOW.Starters = { Snowstorm = startSnowstorm, BloodMoon = startBloodMoon, HighNoon = SNOW.HN.Start, Graveyard = SNOW.Grave.Start, Rain = SNOW.Rain.Start }

--[[ FUTURE PLANS (Dec 2026)
	No mutation cap, ever: unlimited stacking + insane gems/secrets is the point of the game.
	Prestige: keep the x6 cost curve. Each new crate tier unlocks at a higher prestige (P6/P7+) as the next push.
	New mutations: most event ones x1.2-x2; big ones (x5+) only for rare/limited events. Mark one-offs Limited = true.
	Planned events (target odds: Snowstorm 38, Blood Moon 22, small 18, High Noon 16, big rare 6):
	  - BIG RARE event: x4-5 mutation, ~6 min, 0.5-1%/min on stands, best event crate (~$350-400/s avg), Mega/Ultra secret.
	  - SMALL event: crate a bit under Blood Moon (~$200/s avg), own x1.5 mutation (18% from crate, 3%/min stands),
	    plus Shiny (+3% crates, 1%/min stands) and Rainbow (+0.5% crates, 0.15-0.2%/min stands). Way to slowly finish Rare Hunter.
	WEATHER (separate system, own timer every 20-40 min for 5-8 min, can overlap events, no crate/title/timer):
	  - Rain: Wet x1.2 (2%/min stands, 3% crates) + Shiny (+2% crates, 0.5%/min stands). Rain particles near players,
	    grey clouds, rain sound. Later: weather-only shop items (Puddle Path, Rain Lanterns, umbrella).
	  - Later: Snow Flurries, Fog, Sandstorm.
	SHOP LOOKS: patterned styles instead of one solid material, e.g. striped/checkered towers, banded walls,
	  brick-and-trim towers, mosaic floors (built from a few parts or textures). Keep the expensive Glass Floor (4K Gems).
]]
-- Event roller: one is picked at random by weight. The Graveyard is admin-only, so it's not here.
-- Snowstorm 36%, Rain 36% (the common ones), Blood Moon 16%, High Noon 12% (a bit rarer than the Blood Moon)
local EVENTS = { { startSnowstorm, 36 }, { SNOW.Rain.Start, 36 }, { startBloodMoon, 16 }, { SNOW.HN.Start, 12 } }

-- Remember when the last event (timed, summoned or admin) ended
SNOW.LastEventEnded = 0
task.spawn(function()
	local wasActive = false
	while true do
		task.wait(1)
		local active = Social.AnyEventActive()
		if wasActive and not active then SNOW.LastEventEnded = os.clock() end
		wasActive = active
	end
end)
local EVENT_MIN_GAP = 20 * 60 -- a timed event never starts less than 20 min after any event ended

task.spawn(function()
	-- NextEventAt drives the "Next event" timer on screen (it doesn't say which event)
	workspace:SetAttribute("NextEventAt", workspace:GetServerTimeNow() + EVENT_FIRST)
	-- the event starts exactly when the on-screen timer (NextEventAt) reaches 0
	local function waitForTimer()
		while workspace:GetServerTimeNow() < (workspace:GetAttribute("NextEventAt") or 0) do
			task.wait(1)
		end
	end
	waitForTimer()
	while true do
		-- Events only start from this timer (or a summon/admin). If a summoned event is still
		-- running when the timer hits zero, wait for it to end so two never overlap...
		while Social.AnyEventActive() do task.wait(5) end
		-- ...and give everyone a break after it: at least 20 min since the last event ended
		while true do
			local left = SNOW.LastEventEnded + EVENT_MIN_GAP - os.clock()
			if SNOW.LastEventEnded == 0 or left <= 0 then break end
			workspace:SetAttribute("NextEventAt", workspace:GetServerTimeNow() + left)
			task.wait(math.min(left, 5))
			while Social.AnyEventActive() do task.wait(5) end
		end
		do
			local total = 0
			-- Shift eight points from Rain during Christmas, preserving the rarer events.
			local snow=SNOW.Xmas.active() and 44 or 36
			EVENTS[1][2],EVENTS[2][2]=snow,72-snow
			for _, e in ipairs(EVENTS) do total += e[2] end
			local roll = math.random() * total
			for _, e in ipairs(EVENTS) do
				roll -= e[2]
				if roll <= 0 then e[1]() break end
			end
		end
		local waitTime = math.random(EVENT_EVERY_MIN, EVENT_EVERY_MAX)
		workspace:SetAttribute("NextEventAt", workspace:GetServerTimeNow() + waitTime)
		waitForTimer()
	end
end)

-- For testing: switch the Command Bar to Server and run
--   workspace:SetAttribute("StartBloodMoon", true)
workspace:GetAttributeChangedSignal("StartBloodMoon"):Connect(function()
	if workspace:GetAttribute("StartBloodMoon") then
		workspace:SetAttribute("StartBloodMoon", nil)
		startBloodMoon()
	end
end)

------------------------------------------------------------------
-- STICK: whack carriers. Stolen loot goes home, field crates fall off.
------------------------------------------------------------------

local whack
SNOW.Whack = function(...) return whack(...) end -- used by the Midas Hand (Gear Shop)
whack = function(target, attacker, strong) -- strong = Midas Hand: knocked much further
	local KNOCK_TIME, KNOCK_IMMUNE = 1.5, 4
	local root = getRoot(target)

	-- Knock them down (the victim's own client does the falling, so it looks smooth)
	local now = os.clock()
	if now >= (target:GetAttribute("KnockImmuneUntil") or 0) then
		target:SetAttribute("KnockImmuneUntil", now + KNOCK_TIME + KNOCK_IMMUNE)
		local attackerRoot = attacker and getRoot(attacker)
		local push = (root and attackerRoot) and (root.Position - attackerRoot.Position) * Vector3.new(1, 0, 1) or Vector3.zero
		shopEvent:FireClient(target, "Knockdown", { Time = KNOCK_TIME, Push = push.Magnitude > 0 and push.Unit or Vector3.zero,
			Power = strong and 55 or nil, Lift = strong and 30 or nil })
		if root then playSound(root, SOUNDS.Swing, 0.8) end
		-- The server also tips them over, so it works even if their screen is busy (e.g. carrying)
		local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid.PlatformStand = true
			task.delay(KNOCK_TIME, function()
				if humanoid.Parent then humanoid.PlatformStand = false end
			end)
		end
	end

	local carry = carrying[target]
	if not carry then return end -- empty-handed players just fall over

	if carry.FromPlot then
		dropCarry(target) -- stolen loot snaps back to its owner's base
		if attacker then
			questProgress(attacker, "Catch")
		end
	else
		endCarry(target)
		if root and carry.Kind == "Crate" then
			local paid = carry.Paid or 0
			if paid > 0 then
				-- You get your money back, and the dropped crate costs the same again for whoever grabs it
				local cash = getStat(target, "Cash")
				if cash then cash.Value += paid end
				shopEvent:FireClient(target, "Notify", "You dropped the crate. $" .. formatNumber(paid) .. " refunded")
				local fullPrice = RARITIES[carry.Rarity].Price or 0
				spawnCrateAt(carry.Rarity, root.Position - root.CFrame.LookVector * 4 + Vector3.new(0, 3, 0), fullPrice > 0 and paid / fullPrice or true,false,carry.HiddenDrop,carry.RewardPaid)
			else
				spawnCrateAt(carry.Rarity, root.Position - root.CFrame.LookVector * 4 + Vector3.new(0, 3, 0), true,false,carry.HiddenDrop,carry.RewardPaid)
			end
		end
	end

	-- Short slow-down so the attacker can grab the dropped crate
	local token = os.clock()
	stunToken[target] = token
	Social.RestoreSpeed(target)
	task.delay(STUN_TIME, function()
		if stunToken[target] ~= token then return end
		stunToken[target] = nil
		Social.RestoreSpeed(target)
	end)
end

local function makeStick()
	-- Uses the bat model in ServerStorage.StickTemplate (scripts removed).
	-- Falls back to a plain stick if that's missing.
	local template = game:GetService("ServerStorage"):FindFirstChild("StickTemplate")
	local tool
	if template then
		tool = template:Clone()
	else
		tool = Instance.new("Tool")
		tool.GripPos = Vector3.new(0, 0, -1.6)
		makePart({
			Name = "Handle",
			Size = Vector3.new(0.5, 0.5, 4.5),
			Color = Color3.fromRGB(110, 75, 40),
			Material = Enum.Material.Wood,
			Anchored = false,
			CanCollide = false,
			Massless = true,
			Parent = tool,
		})
	end
	tool.Name = "Bat"
	tool.TextureId = "" -- plain text in the hotbar, no icon
	tool.ToolTip = "Knock people down. Thieves drop their loot"
	tool.CanBeDropped = false

	-- Hits work like the classic Roblox sword: anyone the bat touches during the swing gets hit.
	-- A short range check backs it up for lag. A miss costs 1.5s, a hit the full cooldown.
	local HIT_RANGE, MISS_COOLDOWN, SWING_TIME = 7, 1.5, 0.45
	local nextSwing = 0
	local swingHit = nil -- [player] = true for players already hit this swing (nil = not swinging)
	local swinger = nil
	local function touchHit(part)
		if not swingHit or not swinger then return end
		local character = part:FindFirstAncestorOfClass("Model")
		local other = character and Players:GetPlayerFromCharacter(character)
		if other and other ~= swinger and not swingHit[other] then
			swingHit[other] = true
			nextSwing = os.clock() + STICK_COOLDOWN
			whack(other, swinger)
		end
	end
	for _, part in ipairs(tool:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanTouch = true
			part.Touched:Connect(touchHit)
		end
	end
	tool.Activated:Connect(function()
		local player = Players:GetPlayerFromCharacter(tool.Parent)
		if not player then return end
		if carrying[player] then return end -- no swinging while carrying a crate or loot
		local now = os.clock()
		if now < nextSwing then return end
		nextSwing = now + MISS_COOLDOWN
		swinger = player
		local thisSwing = {}
		swingHit = thisSwing
		task.delay(SWING_TIME, function()
			if swingHit == thisSwing then swingHit = nil end
		end)

		-- Plays the default sword-slash animation
		local anim = Instance.new("StringValue")
		anim.Name = "toolanim"
		anim.Value = "Slash"
		anim.Parent = tool
		playSound(tool:FindFirstChild("Handle"), SOUNDS.Swing, 0.5)

		local root = getRoot(player)
		if not root then return end
		local hit = thisSwing -- shared with the touch hits, so nobody is hit twice
		local function check()
			local myRoot = getRoot(player)
			if not myRoot then return end
			for _, other in ipairs(Players:GetPlayers()) do
				local otherRoot = other ~= player and not hit[other] and getRoot(other)
				if otherRoot then
					local offset = otherRoot.Position - myRoot.Position
					local flat = offset * Vector3.new(1, 0, 1)
					-- in range, roughly in front (wide arc), and not far above/below
					if offset.Magnitude <= HIT_RANGE and math.abs(offset.Y) < 6
						and (flat.Magnitude < 2.5 or flat.Unit:Dot(myRoot.CFrame.LookVector) > -0.2) then
						hit[other] = true
						nextSwing = os.clock() + STICK_COOLDOWN
						whack(other, player)
					end
				end
			end
		end
		check()
		task.delay(0.15, check) -- catches players who were a step closer on the attacker's screen
	end)
	return tool
end

local function giveStick(player)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack or backpack:FindFirstChild("Bat") then return end
	if player.Character and player.Character:FindFirstChild("Bat") then return end
	makeStick().Parent = backpack
end

task.spawn(function()
	local function crateCap(players,eventMax)
		local normal=players>=6 and 11 or players==5 and 10 or MAX_CRATES
		return normal+(eventMax and math.max(0,eventMax-6) or 0)
	end
	SNOW.WorldDrop(time())
	SNOW.WorldDrop(time())
	while true do
		-- Fuller servers get crates faster: 1 player = normal, 6 players = twice as fast
		local extraPlayers = math.max(0, #Players:GetPlayers() - 1)
		local crowd = 1 + 0.2 * extraPlayers
		local every = bloodMoonActive and BLOOD_CRATE_EVERY or SNOW.Active and SNOW.CrateEvery
			or SNOW.HN.Active and SNOW.HN.CrateEvery or CRATE_EVERY
		task.wait(every / crowd)
		local eventMax = bloodMoonActive and BLOOD_MAX_CRATES or SNOW.Active and SNOW.MaxCrates or SNOW.HN.Active and SNOW.HN.MaxCrates
		-- Recheck population after waiting so joins and departures affect this drop.
		local maxCrates = crateCap(#Players:GetPlayers(), eventMax)
		local active=0
		for _,crate in ipairs(cratesFolder:GetChildren()) do
			if not crate:GetAttribute("Taken") and not crate:GetAttribute("RainDrop")
				and not crate:GetAttribute("CollectorBonus") then active+=1 end
		end
		if #Players:GetPlayers()>0 and active<maxCrates then SNOW.WorldDrop(time()) end
	end
end)

------------------------------------------------------------------
-- PERKS: group reward, VIP, daily spin, and items waiting for space
------------------------------------------------------------------
local function notify(player, text)
	shopEvent:FireClient(player, "Notify", text)
end

local function formatDuration(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

-- Gives the VIP gem once, the first time a player has VIP
local function checkVipGem(player)
	local prof = profile[player]
	if prof and isVip(player) and not prof.VipGemGiven then
		prof.VipGemGiven = true
		table.insert(prof.PendingGems, { Id = "VipGem" })
		notify(player, "VIP unlocked! Your VIP Gem goes on your next free stand.")
	end
end

-- Gems won or gifted go on a free stand, or into the backpack if the stands are full.
-- Crates wait here until a workbench is free.
-- The profile owns each unopened pack crate once. Bench and stash slots
-- reference those tickets only while the owner is in this server.
function Social.FillMythics(plot)
	local player=plot.Owner
	local prof=player and profile[player]
	local orders=prof and prof.StoreMythics
	if not orders or #orders==0 then
		if player and player:GetAttribute("MythicQueued")~=0 then player:SetAttribute("MythicQueued",0) end
		return 0,0,0
	end
	local used,stored={},{}
	local benches,stash=0,0
	local changed=false
	plot.StoreStash=plot.StoreStash or {}
	for i,state in pairs(plot.Benches) do
		if state.StoreTicket then
			if benchUnlocked(plot,i) then
				used[state.StoreTicket]=true
				benches+=1
			else
				plot.Benches[i]=nil
				updateBench(plot,i)
			end
		end
	end
	for k,ticket in pairs(plot.StoreStash) do
		if plot.CanStash(k) then
			stored[ticket]=k
			stash+=1
		else
			plot.SetStash(k,0)
			changed=true
		end
	end
	for _,ticket in ipairs(orders) do
		if not used[ticket] then
			local i=firstFreeBench(plot)
			if not i then break end
			if stored[ticket] then
				plot.SetStash(stored[ticket],0)
				stored[ticket]=nil
				stash-=1
				changed=true
			end
			plot.Benches[i]={Rarity=ticket.Tier,StoreTicket=ticket,RewardPaid=true,Duration=0,EndsAt=0}
			used[ticket]=true
			benches+=1
			updateBench(plot,i)
		end
	end
	for _,ticket in ipairs(orders) do
		if not used[ticket] and not stored[ticket] then
			local k=plot.FreeStash()
			if not k then break end
			plot.SetStash(k,ticket.Tier,true)
			plot.StoreStash[k]=ticket
			stash+=1
			changed=true
		end
	end
	local queued=#orders-benches-stash
	if player:GetAttribute("MythicQueued")~=queued then player:SetAttribute("MythicQueued",queued) end
	if changed then plot.UpdateStash() end
	return benches,stash,queued
end

function Social.PackReceipt(player,receipt,item,pack)
	local prof,plot=profile[player],plotOf[player]
	if not prof or not plot or plot.Owner~=player or not saveAllowed[player] or not receipt.PurchaseId then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local id=tostring(receipt.PurchaseId)
	prof.StoreMythicReceipts=prof.StoreMythicReceipts or {}
	prof.StoreMythics=prof.StoreMythics or {}
	local fresh=not prof.StoreMythicReceipts[id]
	if fresh then
		local ticket={
			Tier=pack.Rarity,Luck=luckFor(player),Mutation=mutationMultFor(player)*pack.MutationMult,
			Secret=pack.SecretMult,Index=Social.IndexBonus(player,pack.Rarity),
			Gems=SNOW.gemReward(player,RARITIES[pack.Rarity].GemReward)
		}
		for _=1,item.Count do table.insert(prof.StoreMythics,table.clone(ticket)) end
		prof.StoreMythicReceipts[id]=true
		prof.StoreMythicRevision=(prof.StoreMythicRevision or 0)+1
		prof.RobuxSpent=(prof.RobuxSpent or 0)+(receipt.CurrencySpent or 0)
		prof.ProductRobux=(prof.ProductRobux or 0)+(receipt.CurrencySpent or 0)
	end
	local ready,stash,queued=Social.FillMythics(plot)
	if fresh then
		shopEvent:FireClient(player,"Notify",string.format("Store Mythics  •  %d ready  •  %d stashed  •  %d queued",ready,stash,queued))
	end
	if not Social.SaveFavorite(player) then return Enum.ProductPurchaseDecision.NotProcessedYet end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

processPending = function(plot)
	local prof = plot.Owner and profile[plot.Owner]
	if not prof then return end
	if #prof.PendingGems > 0 then
		local slot = firstFreeStand(plot)
		if slot then
			local gem = table.remove(prof.PendingGems, 1)
			if GEMS[gem.Id] then
				plot.StandGems[slot] = { Id = gem.Id, RunOnly=gem.RunOnly, Mutation = gem.Mutation }
				showStandGem(plot, slot)
				refreshSign(plot)
			end
		elseif backpackRoom(plot.Owner) then
			local gem = table.remove(prof.PendingGems, 1)
			if GEMS[gem.Id] then
				prof.Backpack = prof.Backpack or {}
				Social.RecordGem(prof,gem)
				table.insert(prof.Backpack, { Id = gem.Id, RunOnly=gem.RunOnly, Mutation = gem.Mutation })
				shopEvent:FireClient(plot.Owner, "Notify", gemName(gem) .. " went to your Backpack (stands are full)")
			end
		end
	end
	Social.FillMythics(plot)
	if #prof.PendingCrates > 0 then
		local slot = firstFreeBench(plot)
		if slot then
			-- an entry is a rarity number, or { Rarity = n, Seconds = s } for a crate with its own
			-- unbox time (the Starter Pack's 30-second Epic crate)
			local entry = table.remove(prof.PendingCrates, 1)
			local rarity = type(entry) == "table" and entry.Rarity or entry
			if RARITIES[rarity] then
				local seconds = type(entry) == "table" and entry.Seconds or unboxTime(plot, rarity)
				plot.Benches[slot] = { Rarity = rarity, RewardPaid=type(entry)=="table" and entry.RewardPaid==true, Duration=seconds, EndsAt = os.time() + seconds }
				updateBench(plot, slot)
			end
		elseif plot.FreeStash then
			local free=plot.FreeStash()
			if free then
				for index,entry in ipairs(prof.PendingCrates) do
					if type(entry)=="table" and (entry.AdminGift or entry.Wheel or entry.LoginReward) and RARITIES[entry.Rarity] then
						plot.SetStash(free,entry.Rarity,entry.RewardPaid)
						table.remove(prof.PendingCrates,index)
						plot.UpdateStash()
						notify(plot.Owner,SNOW.CrateName(RARITIES[entry.Rarity]) .. " went to your stash")
						break
					end
				end
			end
		end
	end
end

-- Both login and a confirmed in-game join use this non-yielding grant.
function Social.GroupReward(player)
	local p=profile[player]
	local gems=getStat(player,"Gems")
	if not p or not gems or not saveAllowed[player] then return {ok=false,msg="Rewards are unavailable right now."} end
	groupMember[player]=true
	player:SetAttribute("GroupOfferReady",nil)
	if p.GroupRewardClaimed then return {ok=true,msg="Already claimed - you still get 3% faster unboxing!"} end
	local amount=SNOW.gemReward(player,GROUP_REWARD_CASH)
	p.GroupRewardClaimed=true
	gems.Value+=amount
	table.insert(p.PendingCrates,GROUP_REWARD_CRATE)
	local msg="Thanks for joining! +"..amount.." Gems, a "..RARITIES[GROUP_REWARD_CRATE].Name.." Crate and 3% faster unboxing"
	notify(player,msg)
	task.defer(Social.SaveFavorite,player)
	return {ok=true,msg=msg}
end

-- Runs after a player's save loads: VIP gamepass and group checks
local function checkPerks(player)
	local prof = profile[player]
	if not prof then return end
	if VIP_GAMEPASS_ID ~= 0 then
		local ok, owns = pcall(function()
			return MarketplaceService:UserOwnsGamePassAsync(player.UserId, VIP_GAMEPASS_ID)
		end)
		if ok and owns then
			vipPass[player] = true
		end
	end
	passOwned[player] = passOwned[player] or {}
	for _, pass in ipairs(GAMEPASSES) do
		if pass.Id ~= 0 and passOwned[player][pass.Key] == nil then
			local ok, owns = pcall(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id)
			end)
			if not player.Parent then return end
			if ok and owns then
				passOwned[player][pass.Key] = true
			end
		end
	end
	if GROUP_ID ~= 0 then
		local ok, inGroup = pcall(function()
			return player:IsInGroupAsync(GROUP_ID)
		end)
		if ok and inGroup and profile[player]==prof then Social.GroupReward(player) end
	end
	checkVipGem(player)
end

-- Separate diagnostic history. This must never decide whether a purchase is granted.
do
	local studio=game:GetService("RunService"):IsStudio()
	local db=DataStoreService:GetDataStore(studio and "GemPurchaseHistory_Test_v1" or "GemPurchaseHistory_v1")
	local shards=4
	local function newer(a,b)
		return (a.ms or a.time*1000)>(b.ms or b.time*1000)
	end
	function Social.MergePurchase(rows,entry)
		rows=rows or {}
		for i,old in ipairs(rows) do
			if old.key==entry.key and (not old.uid or old.uid==entry.uid) then
				if old.status=="Granted" or old.status=="Pass bought"
					or (entry.status~="Granted" and newer(old,entry)) then return rows end
				table.remove(rows,i)
				break
			end
		end
		table.insert(rows,entry)
		table.sort(rows,newer)
		while #rows>100 do table.remove(rows) end
		return rows
	end
	local function write(key,entry,owners)
		for attempt=1,3 do
			local ok=pcall(function()
				db:UpdateAsync(key,function(rows)
					return Social.MergePurchase(rows,entry),owners
				end)
			end)
			if ok then return end
			task.wait(attempt)
		end
		warn("Purchase history write failed",key,entry.key)
	end
	function Social.LogPurchase(uid,entry)
		entry.ms=DateTime.now().UnixTimestampMillis
		entry.time=math.floor(entry.ms/1000)
		entry.uid=uid
		local player=Players:GetPlayerByUserId(uid)
		entry.username=player and player.Name
		if entry.status=="Pass bought" then
			if entry.product==VIP_GAMEPASS_ID then entry.item="VIP" end
			for _,pass in ipairs(GAMEPASSES) do
				if entry.product==pass.Id then entry.item=pass.Name end
			end
		elseif GIFT_PRODUCTS[entry.product] then
			entry.item="Gift: "..PASS_BY_KEY[GIFT_PRODUCTS[entry.product]].Name
		end
		task.spawn(write,"u_"..uid,entry,{uid})
		-- Partition by buyer so all retries hit the same shard. Keep writes independent.
		task.spawn(function()
			local row=table.clone(entry)
			if not row.username then
				local ok,name=pcall(Players.GetNameFromUserIdAsync,Players,uid)
				if ok then row.username=name end
			end
			write("recent_"..(uid%shards),row,{})
		end)
	end
	function Social.ReadPurchases(uid)
		local ok,rows=pcall(function()
			local options=Instance.new("DataStoreGetOptions")
			options.UseCache=false
			if uid then return db:GetAsync("u_"..uid,options) end
			local combined={}
			for i=0,shards-1 do
				local part=db:GetAsync("recent_"..i,options)
				for _,row in ipairs(part or {}) do table.insert(combined,row) end
			end
			table.sort(combined,newer)
			while #combined>100 do table.remove(combined) end
			return combined
		end)
		if not ok then return {ok=false,msg="History unavailable. Please try again."} end
		return {ok=true,rows=rows or {}}
	end
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
	if not purchased or passId == 0 then return end
	Social.LogPurchase(player.UserId,{key="Pass-"..passId,product=passId,status="Pass bought"})
	-- Count Robux spent for the Top Donators board
	task.spawn(function()
		local ok, info = pcall(function()
			return MarketplaceService:GetProductInfo(passId, Enum.InfoType.GamePass)
		end)
		local prof = profile[player]
		if ok and info and prof then
			prof.RobuxSpent = (prof.RobuxSpent or 0) + (info.PriceInRobux or 0)
		end
	end)
	if passId == VIP_GAMEPASS_ID then
		vipPass[player] = true
		checkVipGem(player)
	end
	for _, pass in ipairs(GAMEPASSES) do
		if pass.Id == passId then
			passOwned[player] = passOwned[player] or {}
			passOwned[player][pass.Key] = true
			notify(player, pass.Name .. " unlocked: " .. pass.Desc .. "!")
			local plot = plotOf[player]
			if plot then
				refreshSign(plot)
				refresh(plot) -- e.g. shows the Extra Workbench right away
			end
		end
	end
end)

-- Paid random items (like the Robux re-spin) aren't allowed in some countries.
-- Roblox's PolicyService tells us per player; if the check fails we assume "not allowed".
local paidRandomRestricted = {}
local function canBuyPaidRandom(player)
	if paidRandomRestricted[player] == nil then
		local ok, info = pcall(function()
			return PolicyService:GetPolicyInfoForPlayerAsync(player)
		end)
		paidRandomRestricted[player] = not ok or info == nil or info.ArePaidRandomItemsRestricted == true
	end
	return not paidRandomRestricted[player]
end

------------------------------------------------------------------
-- PRESTIGE
------------------------------------------------------------------
-- Which required gems for the next prestige are on the player's stands?
local function prestigeRequirements(player)
	local nextLevel = prestigeOf(player) + 1
	local list = PRESTIGE_REQUIREMENTS[nextLevel] or PRESTIGE_REQUIREMENTS[#PRESTIGE_REQUIREMENTS]
	local plot = plotOf[player]
	-- Count what's on the stands AND in the backpack/hand (mutated gems count too)
	local onStands = {}
	if plot then
		for i = 1, plot.Stands do
			local gem = plot.StandGems[i]
			if gem then
				onStands[gem.Id] = (onStands[gem.Id] or 0) + 1
			end
		end
	end
	local prof = profile[player]
	for _, gem in ipairs(prof and prof.Backpack or {}) do
		onStands[gem.Id] = (onStands[gem.Id] or 0) + 1
	end
	local result, allMet = {}, true
	for _, id in ipairs(list) do
		local have = (onStands[id] or 0) > 0
		if have then
			onStands[id] -= 1 -- the same gem can't count twice
		else
			allMet = false
		end
		local def = GEMS[id]
		table.insert(result, { Name = def and (def.DisplayName or id) or id, Have = have, Color=def and def.Color and def.Color:ToHex() })
	end
	return result, allMet
end

function Social.PrestigeCash(level)
	return 1000 + math.max(0, level - 2) * 500
end

local function prestigeInfo(player)
	local level = prestigeOf(player)
	local nextLevel = level + 1
	local slotNames = {}
	for _, slot in ipairs(SHOP_SLOTS) do
		slotNames[slot.Id] = slot.Name
	end
	local unlocks = { "+" .. SNOW.gemReward(player, PRESTIGE_GEM_REWARD * nextLevel) .. " Gems",
		"$" .. formatNumber(Social.PrestigeCash(nextLevel)) .. " starting cash" }
	if nextLevel==4 then table.insert(unlocks,"Prestigium • $125/s, returns each prestige") end
	for floor, needed in pairs(FLOOR_PRESTIGE) do
		if needed == nextLevel then
			table.insert(unlocks, "Floor " .. floor .. " (a free workbench + room for 8 more stands)")
		end
	end
	local newStands = {}
	for standNumber, needed in pairs(STAND_PRESTIGE) do
		if needed == nextLevel then
			table.insert(newStands, standNumber)
		end
	end
	if #newStands == 1 then
		table.insert(unlocks, "Display Stand #" .. newStands[1])
	elseif #newStands > 1 then
		table.insert(unlocks, #newStands .. " more display stands")
	end
	for _, item in ipairs(SHOP_ITEMS) do
		if item.Prestige == nextLevel then
			table.insert(unlocks, item.Name .. " (" .. (slotNames[item.Slot] or item.Slot) .. ")")
		end
	end
	return {
		Level = level,
		Mult = prestigeMult(level),
		NextMult = prestigeMult(nextLevel),
		NextCost = prestigeCost(level),
		AvailableCash=getStat(player,"Cash").Value+math.floor(plotOf[player] and plotOf[player].Stored or 0),
		Unlocks = unlocks,
		Requirements = (prestigeRequirements(player)),
	}
end

------------------------------------------------------------------
-- CASH SHOP: crate stock that restocks (like Grow a Garden), boost potions, Gems exchange
------------------------------------------------------------------
------------------------------------------------------------------
-- OBBY: a floating obstacle course above the plaza. Finish it for Gems once per hour.
------------------------------------------------------------------
do
	local OBBY_REWARD = 25
	local OBBY_COOLDOWN = 60 * 60
	local BASE = Vector3.new(0, 140, 0)
	local obby = Instance.new("Model")
	obby.Name = "Obby"
	obby.Parent = world

	local startPos = BASE + Vector3.new(-30, 0, -30)
	local checkpoint = {} -- [player] = where they restart after a kill brick
	-- Ninja title: finish the obby this many times in a row without falling or touching red
	local NINJA_STREAK = 30
	local running = {} -- [player] = true while on a clean run (from the pad to the finish)
	local function failRun(player, why)
		if not running[player] then return end
		running[player] = nil
		local prof = profile[player]
		if prof then
			prof.ObbyStreak = 0 -- hidden: players aren't told about the streak
		end
	end

	local function platform(pos, size, color, material)
		return makePart({ Name = "ObbyPlatform", Size = size, CFrame = CFrame.new(pos), Color = color or Color3.fromRGB(240, 240, 245),
			Material = material or Enum.Material.SmoothPlastic, Parent = obby })
	end

	local function sendTo(player, pos)
		local root = getRoot(player)
		if root then
			root.CFrame = CFrame.new(pos + Vector3.new(0, 4, 0))
			root.AssemblyLinearVelocity = Vector3.zero
		end
	end

	-- Start platform with a sign
	local start = platform(startPos, Vector3.new(12, 1, 12), Color3.fromRGB(90, 200, 110), Enum.Material.Neon)
	addLabel(start, "OBBY\n+" .. OBBY_REWARD .. " Gems every hour", 260, 80, 5)

	-- The course: a zig-zag that climbs and keeps moving forward, so no platform is ever
	-- above another (tall avatars used to bump their heads on the spiral's next lap).
	-- Platforms shrink and gaps grow as you go.
	local DIRS = { Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(1, 0, 0), Vector3.new(0, 0, -1) }
	local pos = startPos
	-- No checkpoints: one mistake and you start over
	local STEPS = 26
	for i = 1, STEPS do
		local dir = DIRS[math.floor((i - 1) / 4) % 4 + 1]
		local hard = i / STEPS
		local s = i <= 5 and 4 or (i <= 13 and 2.8 or 2)
		-- edge-to-edge gap: 4 studs at the start, up to ~8 near the end (a normal jump clears ~9)
		local edgeGap = 4 + hard * 3.5 + (i % 3) * 0.3
		local rise = (i % 2 == 0) and 1.5 or 0.5
		pos = pos + dir * (edgeGap + s) + Vector3.new(0, rise, 0)
		if i % 3 == 0 and i > 3 then
			-- half the platform is a kill brick: land on the white side
			platform(pos - dir:Cross(Vector3.yAxis) * (s / 2), Vector3.new(s, 1, s), nil, nil)
			local lava = platform(pos + dir:Cross(Vector3.yAxis) * (s / 2), Vector3.new(s, 1.05, s), Color3.fromRGB(255, 40, 40), Enum.Material.Neon)
			lava.Name = "KillBrick"
		else
			platform(pos, Vector3.new(s, 1, s), i % 2 == 0 and Color3.fromRGB(240, 240, 245) or Color3.fromRGB(255, 210, 90), nil)
		end
	end

	-- Finish
	local finish = platform(pos + DIRS[1] * 9 + Vector3.new(0, 1, 0), Vector3.new(10, 1, 10), Color3.fromRGB(255, 200, 40), Enum.Material.Neon)
	addLabel(finish, "FINISH!", 180, 50, 4)

	-- Kill bricks send you back to the start (or your checkpoint)
	for _, part in ipairs(obby:GetChildren()) do
		if part.Name == "KillBrick" then
			part.Touched:Connect(function(hit)
				local player = getPlayerFromHit(hit)
				if player and not onCooldown("obbykill" .. player.UserId, 1) then
					failRun(player, "Touched red!")
					sendTo(player, checkpoint[player] or startPos)
				end
			end)
		end
	end

	finish.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or onCooldown("obbyfinish" .. player.UserId, 3) then return end
		local prof = profile[player]
		if not prof then return end
		checkpoint[player] = nil
		prof.ObbyTotal = (prof.ObbyTotal or 0) + 1
		-- clean run? count it toward the Ninja title
		if running[player] then
			running[player] = nil
			prof.ObbyStreak = (prof.ObbyStreak or 0) + 1
			if prof.ObbyStreak >= NINJA_STREAK and titleHooks.unlock then
				titleHooks.unlock(player, "Ninja")
			end
		end
		local left = (prof.LastObby or 0) + OBBY_COOLDOWN - os.time()
		if left > 0 then
			notify(player, "You finished the obby! Next reward in " .. formatDuration(left))
		else
			prof.LastObby = os.time()
			local gems = getStat(player, "Gems")
			if gems then gems.Value += SNOW.gemReward(player, OBBY_REWARD) end
			notify(player, "Obby complete! +" .. SNOW.gemReward(player, OBBY_REWARD) .. " Gems")
		end
		-- back home
		local plot = plotOf[player]
		local root = getRoot(player)
		if plot and root then
			task.wait(1.5)
			root.CFrame = plot.SpawnCFrame
		end
	end)

	-- Entrance pad in front of the leaderboard board (the board stands at 150 degrees, facing the plaza)
	local a = math.rad(150)
	local boardBase = CFrame.lookAt(Vector3.new(math.cos(a) * MARKET_RADIUS, 0, math.sin(a) * MARKET_RADIUS), Vector3.zero)
	local pad = makePart({ Name = "ObbyPad", Size = Vector3.new(4.5, 0.4, 4.5), CFrame = boardBase * CFrame.new(0, 0.3, -5.5),
		Color = Color3.fromRGB(90, 200, 110), Material = Enum.Material.Neon, Parent = world })
	addLabel(pad, "OBBY\n+" .. OBBY_REWARD .. " Gems / 1h", 150, 45, 2.5)
	pad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or onCooldown("obbypad" .. player.UserId, 2) then return end
		if carrying[player] then
			notify(player, "Put down what you're carrying first")
			return
		end
		checkpoint[player] = nil
		running[player] = true
		sendTo(player, startPos)
	end)

	-- Falling off, dying or leaving ends a clean run
	task.spawn(function()
		while true do
			task.wait(0.5)
			for player in pairs(running) do
				local root = getRoot(player)
				if not root or root.Position.Y < BASE.Y - 15 then
					failRun(player, "You fell!")
				end
			end
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		checkpoint[player] = nil
		running[player] = nil
	end)
end

------------------------------------------------------------------
-- ACHIEVEMENTS: long-term goals that pay Gems (Menu > Achievements)
------------------------------------------------------------------
do
	local ACHIEVEMENTS = {
		{ Id = "Unbox10",    Name = "First Steps",   Desc = "Unbox 10 crates",                Stat = "Unboxed",       Goal = 10,    Reward = 10 },
		{ Id = "Unbox100",   Name = "Crate Cracker", Desc = "Unbox 100 crates",               Stat = "Unboxed",       Goal = 100,   Reward = 40 },
		{ Id = "Unbox1000",  Name = "Crate Master",  Desc = "Unbox 1,000 crates",             Stat = "Unboxed",       Goal = 1000,  Reward = 150 },
		{ Id = "Unbox5000",  Name = "Crate Legend",  Desc = "Unbox 2,500 crates",             Stat = "Unboxed",       Goal = 2500,  Reward = 400 },
		{ Id = "Steal1",     Name = "Sticky Fingers", Desc = "Steal 1 gem or crate",          Stat = "Steals",        Goal = 1,     Reward = 10 },
		{ Id = "Steal25",    Name = "Master Thief",  Desc = "Steal 25 times",                 Stat = "Steals",        Goal = 25,    Reward = 75 },
		{ Id = "Steal100",   Name = "Phantom",       Desc = "Steal 100 times",                Stat = "Steals",        Goal = 100,   Reward = 250 },
		-- PeakCash = the most Cash you've held at once (not a lifetime total)
		{ Id = "Earn1M",     Name = "Millionaire",   Desc = "Have $1M at once",               Stat = "PeakCash",      Goal = 1e6,   Reward = 25 },
		{ Id = "Earn1B",     Name = "Billionaire",   Desc = "Have $1B at once",               Stat = "PeakCash",      Goal = 1e9,   Reward = 150 },
		{ Id = "Earn1T",     Name = "Trillionaire",  Desc = "Have $1T at once",               Stat = "PeakCash",      Goal = 1e12,  Reward = 500 },
		{ Id = "Prestige1",  Name = "Fresh Start",   Desc = "Reach Prestige 1",               Stat = "Prestige",      Goal = 1,     Reward = 25 },
		{ Id = "Prestige3",  Name = "Climber",       Desc = "Reach Prestige 3",               Stat = "Prestige",      Goal = 3,     Reward = 100 },
		{ Id = "Prestige6",  Name = "Summit",        Desc = "Reach Prestige 6",               Stat = "Prestige",      Goal = 6,     Reward = 400 },
		-- Found counts normal gems only (secrets don't count, they're too rare to plan around)
		{ Id = "Index10",    Name = "Collector",     Desc = "Find 10 different gems",         Stat = "Found",         Goal = 10,    Reward = 20 },
		{ Id = "Index30",    Name = "Curator",       Desc = "Find 30 different gems",         Stat = "Found",         Goal = 30,    Reward = 120 },
		{ Id = "Index50",    Name = "Gemologist",    Desc = "Find 50 different gems",         Stat = "Found",         Goal = 50,    Reward = 400 },
		{ Id = "Obby1",      Name = "Parkour",       Desc = "Finish the obby",                Stat = "ObbyTotal",     Goal = 1,     Reward = 15 },
		{ Id = "Obby25",     Name = "Free Runner",   Desc = "Finish the obby 25 times",       Stat = "ObbyTotal",     Goal = 25,    Reward = 100 },
		{ Id="Likes10", Name="First Fan", Desc="Get a like on your base", Stat="Likes", Goal=1, Reward=25 },
		{ Id = "Mut3",       Name = "Stacked",       Desc = "Get a gem with 3 mutations",     Stat = "BestMutations", Goal = 3,     Reward = 50 },
		{ Id = "Mut6",       Name = "Overloaded",    Desc = "Get a gem with all 6 mutations", Stat = "BestMutations", Goal = 6,     Reward = 250 },
	}

	local function statOf(prof, stat)
		if stat == "Found" then
			local n = 0
			for id in pairs(prof.Found or {}) do
				local def = GEMS[id]
				if def and not def.Exclusive and not def.Secret then n += 1 end
			end
			return n
		end
		return prof[stat] or 0
	end

	local function checkAchievements(player)
		local prof = profile[player]
		if not prof or not saveAllowed[player] then return end
		-- gems already on your stands count too (mutations found, best stack)
		local plot = plotOf[player]
		if plot then
			for _, gem in pairs(plot.StandGems) do
				markMutations(player, gem)
			end
		end
		local cash = getStat(player, "Cash")
		if cash then
			prof.PeakCash = math.max(prof.PeakCash or 0, cash.Value)
		end
		prof.Achievements = prof.Achievements or {}
		for _, a in ipairs(ACHIEVEMENTS) do
			if not prof.Achievements[a.Id] and statOf(prof, a.Stat) >= a.Goal then
				prof.Achievements[a.Id] = true
				local gems = getStat(player, "Gems")
				if gems then gems.Value += SNOW.gemReward(player, a.Reward) end
				notify(player, "Achievement: " .. a.Name .. "! +" .. SNOW.gemReward(player, a.Reward) .. " Gems")
			end
		end
	end

	titleHooks.achievementList = function(player)
		local prof = profile[player]
		if not prof then return { ok = false } end
		local list, done = {}, 0
		for _, a in ipairs(ACHIEVEMENTS) do
			local got = prof.Achievements and prof.Achievements[a.Id] == true
			if got then done += 1 end
			table.insert(list, { Name = a.Name, Desc = a.Desc, Goal = a.Goal, Reward = SNOW.gemReward(player, a.Reward),
				Progress = math.min(statOf(prof, a.Stat), a.Goal), Done = got })
		end
		return { ok = true, list = list, done = done, total = #ACHIEVEMENTS }
	end

	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in ipairs(Players:GetPlayers()) do
				checkAchievements(player)
			end
		end
	end)
end

------------------------------------------------------------------
-- FRIENDS BOOST: +5% income per friend in the server, up to +25%
------------------------------------------------------------------
do
	local pairCache = {}
	local function areFriends(a, b)
		local key = math.min(a.UserId, b.UserId) .. "_" .. math.max(a.UserId, b.UserId)
		if pairCache[key] == nil then
			local ok, result = pcall(function()
				return a:IsFriendsWith(b.UserId)
			end)
			pairCache[key] = ok and result == true
		end
		return pairCache[key]
	end
	Social.AreFriends = areFriends
	local function recount()
		task.spawn(Social.RefreshDoors)
		local everyone = Players:GetPlayers()
		for _, p in ipairs(everyone) do
			local count = 0
			for _, o in ipairs(everyone) do
				if o ~= p and o.Parent and areFriends(p, o) then
					count += 1
				end
			end
			if Social.Friends[p] ~= count then
				Social.Friends[p] = count
			end
			-- Friendly title: the server is full and everyone else is your friend
			if #everyone >= PLOT_COUNT and count >= #everyone - 1 and titleHooks.hasTitle
				and not titleHooks.hasTitle(p, "Friendly") then
				titleHooks.unlock(p, "Friendly")
			end
			-- shown in the bottom-left corner of their screen (no pop-up notices)
			p:SetAttribute("FriendsBoost", math.min(25, count * 5))
			p:SetAttribute("FriendsHere", count)
		end
	end
	Players.PlayerAdded:Connect(function()
		task.wait(5)
		recount()
	end)
	Players.PlayerRemoving:Connect(function(player)
		Social.Friends[player] = nil
		task.defer(recount)
	end)
end

local CashShop = {}
do
local RESTOCK_EVERY = 120 -- seconds between restocks (2 minutes)
-- Price in Cash. Chance = chance it shows up each restock, Amount = how many each player can buy.
-- ProductId: a Developer Product to buy it with Robux (button hidden while 0). Robux crates go to your next free workbench.
local CRATE_STOCK = {
	-- about 3x the field price: here you pick the rarity and nobody can grab it first
	{ Rarity = 1, Price = 500,        Chance = 1,    Amount = { 3, 6 }, RobuxPrice = 9,   ProductId = 3744906390 },
	{ Rarity = 2, Price = 750,        Chance = 0.8,  Amount = { 2, 4 }, RobuxPrice = 19,  ProductId = 3744906410 },
	{ Rarity = 3, Price = 7500,       Chance = 0.5,  Amount = { 1, 3 }, RobuxPrice = 39,  ProductId = 3744906431 },
	{ Rarity = 4, Price = 75000,      Chance = 0.25, Amount = { 1, 2 }, RobuxPrice = 79,  ProductId = 3744906455 },
	{ Rarity = 5, Price = 750000,     Chance = 0.08, Amount = { 1, 1 }, RobuxPrice = 149, ProductId = 3744906477 },
	{ Rarity = 6, Price = 7500000,    Chance = 0.02, Amount = { 1, 1 }, RobuxPrice = 249, ProductId = 3744906490 },
	{ Rarity = 9, Price = 75000000,   Chance = 0.01, Amount = { 1, 1 }, RobuxPrice = 449, ProductId = 3744906510 },
	-- Late-game crates use the same 3x shop markup as Celestial.
	{ Rarity = 11, Price = 3000000000,   Chance = 0.008, Amount = { 1, 1 }, RobuxPrice = 799,  ProductId = 3744906532 },
	{ Rarity = 12, Price = 15000000000, Chance = 0.004, Amount = { 1, 1 }, RobuxPrice = 1299, ProductId = 3744906560 },
}
local CRATE_PRODUCTS = {} -- [productId] = index in CRATE_STOCK
for i, c in ipairs(CRATE_STOCK) do
	if c.ProductId ~= 0 then
		CRATE_PRODUCTS[c.ProductId] = i
	end
end

-- Potions: price = this many seconds of your income (never below MinPrice). Durations stack up to 1 hour.
local BOOSTS = {
	{ Id = "Luck",  Name = "Luck Potion",  Desc = "1.5x luck on crates",  Seconds = 600, IncomeSeconds = 600, MinPrice = 50000 },
	{ Id = "Speed", Name = "Speed Potion", Desc = "25% faster unboxing", Seconds = 600, IncomeSeconds = 600, MinPrice = 50000 },
	-- Fixed price: 10% chance of the Lucky mutation (x1.5) on every crate you open
	{ Id = "Clover", Name = "Lucky Charm", Desc = "Chance of the Lucky mutation", Seconds = 1800, FixedPrice = 500000 },
}
local BOOST_MAX = 3600

-- Gems exchange: 1 Gem costs this many seconds of your income (never below the minimum)
local GEM_PACKS = { 10, 50, 250 }
local GEM_INCOME_SECONDS = 60
local GEM_MIN_PRICE = 5000

local stockBought={}
local function stockLeft(player,i)
	local now=os.time()
	local p=profile[player]
	local b=(p and p.PersonalStock) or stockBought[player]
	if not b or now>=b.NextAt then
		local interval=SNOW.Grave.Active and SNOW.Grave.RestockEvery or RESTOCK_EVERY
		local epoch=math.floor(now/interval)
		local random=Random.new((player.UserId*7919+epoch)%2147483647)
		b={Amounts={},NextAt=(epoch+1)*interval}
		local best
		for j,c in ipairs(CRATE_STOCK) do
			b.Amounts[j]=random:NextNumber()<c.Chance and random:NextInteger(c.Amount[1],c.Amount[2]) or 0
			if b.Amounts[j]>0 and c.Rarity>=5 then best=c.Rarity end
		end
		if best then announceEvent:FireClient(player,"",RARITIES[best].Name.." Crates in your Cash Shop!", "Stock") end
		task.defer(function() if player.Parent then shopEvent:FireClient(player,"CashShopRestock") end end)
	end
	stockBought[player]=b
	if p then p.PersonalStock=b end
	b.Bought=b.Bought or {}
	return math.max(0,(b.Amounts[i] or 0)-(b.Bought[tostring(i)] or 0)),b.Bought
end
task.spawn(function()
	while task.wait(1) do
		for _,p in Players:GetPlayers() do if dataLoaded[p] and profile[p] then stockLeft(p,1) end end
	end
end)
Social.RestockSoon=function()
	for _,b in pairs(stockBought) do b.NextAt=math.min(b.NextAt,os.time()+SNOW.Grave.RestockEvery) end
end

local function incomeOf(player)
	local plot = plotOf[player]
	local prof = profile[player]
	return math.max(plot and plotIncome(plot,true) or 0, prof and prof.PriceIncome or 0)
end
local function boostPrice(player, boost)
	if boost.FixedPrice then return boost.FixedPrice end
	return math.max(boost.MinPrice, math.floor(incomeOf(player) * boost.IncomeSeconds))
end
local function gemPrice(player, amount)
	return math.max(GEM_MIN_PRICE, math.floor(incomeOf(player) * GEM_INCOME_SECONDS)) * amount
end
local function nearCashShop(player)
	local root = getRoot(player)
	return root ~= nil and (root.Position - cashShopPosition).Magnitude <= 25
end

local pendingCrateBuy = {} -- [player] = index they're buying with Robux

local summonInfo -- defined below with the summons
local function cashShopInfo(player)
	local prof = profile[player]
	local crates = {}
	for i, c in ipairs(CRATE_STOCK) do
		local r = RARITIES[c.Rarity]
		table.insert(crates, {
			Name = r.Name .. " Crate",
			Color = r.Color:ToHex(),
			Price = c.Price,
			Left = (stockLeft(player, i)),
			RobuxPrice = c.ProductId ~= 0 and c.RobuxPrice or nil,
			ProductId = c.ProductId,
		})
	end
	local boosts = {}
	for _, b in ipairs(BOOSTS) do
		local ends = prof and prof.Boosts and prof.Boosts[b.Id] or 0
		table.insert(boosts, { Id = b.Id, Name = b.Name, Desc = b.Desc, Minutes = b.Seconds / 60,
			Price = boostPrice(player, b), Left = math.max(0, ends - os.time()) })
	end
	local packs = {}
	for _, amount in ipairs(GEM_PACKS) do
		table.insert(packs, { Amount = amount, Price = gemPrice(player, amount) })
	end
	return { ok = true, crates = crates, boosts = boosts, packs = packs, summons = summonInfo and summonInfo() or nil, restockIn = math.max(0, stockBought[player].NextAt - os.time()) }
end

local function buyStockCrate(player, i)
	local c = CRATE_STOCK[i]
	if not c then return { ok = false } end
	if not nearCashShop(player) then return { ok = false, message = "Walk up to the Cash Shop first" } end
	if not plotOf[player] then return { ok = false, message = "You need a base first" } end
	if carrying[player] then return { ok = false, message = "Your hands are full!" } end
	local left, bought = stockLeft(player, i)
	if left <= 0 then return { ok = false, message = "Out of stock! Restocks soon" } end
	local cash = getStat(player, "Cash")
	if not cash or cash.Value < c.Price then return { ok = false, message = "Not enough Cash" } end
	local root = getRoot(player)
	if not root then return { ok = false } end
	cash.Value -= c.Price
	bought[tostring(i)] = (bought[tostring(i)] or 0) + 1
	local crate = makeCratePart(c.Rarity, nil)
	crate.CFrame = root.CFrame * CFrame.new(0, 4, 0)
	crate:SetAttribute("Taken", true)
	crate.Parent = cratesFolder
	startCarry(player, { Kind = "Crate", RewardPaid=true, Rarity = c.Rarity }, crate)
	return { ok = true, message = "Bought a " .. RARITIES[c.Rarity].Name .. " Crate! Carry it home - watch out for thieves" }
end

local function buyStockCrateRobux(player, i, preview)
	if not nearCashShop(player) or not saveAllowed[player] then return {ok=false,message="Walk up to the Cash Shop first"} end
	if not plotOf[player] then return {ok=false,message="Claim a base first"} end
	if not canBuyPaidRandom(player) then return {ok=false,message="Robux crates unavailable for this account"} end
	local c = CRATE_STOCK[i]
	if not c then return { ok = false } end
	if c.ProductId == 0 then return { ok = false, message = "Robux buying isn't set up yet" } end

	if preview then return Social.CrateOdds(player, c.Rarity) end
	pendingCrateBuy[player] = i
	MarketplaceService:PromptProductPurchase(player, c.ProductId)
	return { ok = true }
end

-- Called from ProcessReceipt
local function grantRobuxCrate(player, i)
	local prof = profile[player]
	if not prof then return false end
	local c = CRATE_STOCK[i]
	pendingCrateBuy[player] = nil
	table.insert(prof.PendingCrates, {Rarity=c.Rarity,RewardPaid=true})
	notify(player, "Bought a " .. RARITIES[c.Rarity].Name .. " Crate! It goes on your next free workbench")
	return true
end

local function buyBoost(player, id)
	if not nearCashShop(player) then return { ok = false, message = "Walk up to the Cash Shop first" } end
	local boost
	for _, b in ipairs(BOOSTS) do
		if b.Id == id then boost = b end
	end
	local prof = profile[player]
	if not boost or not prof then return { ok = false } end
	prof.Boosts = prof.Boosts or {}
	local now = os.time()
	local ends = math.max(prof.Boosts[id] or 0, now)
	if ends - now + boost.Seconds > BOOST_MAX then
		return { ok = false, message = "You can stack up to 1 hour" }
	end
	local price = boostPrice(player, boost)
	local cash = getStat(player, "Cash")
	if not cash or cash.Value < price then return { ok = false, message = "Not enough Cash" } end
	cash.Value -= price
	prof.Boosts[id] = ends + boost.Seconds
	return { ok = true, message = boost.Name .. " active! (" .. math.ceil((prof.Boosts[id] - now) / 60) .. " min)" }
end

-- Summon an event for the whole server (late-game Cash sink)
-- Price = Cash option (with a shared cooldown). RobuxPrice + ProductId = Robux option
-- (hidden until the Developer Product ID is set; Robux skips the cooldown).
local SUMMONS = {
	{ Id = "CrateRain", Name = "Crate Rain", RobuxPrice = 99, ProductId = 0 },  -- Robux only: 25 half-price crates fall all over the island
	-- Events (Blood Moon included) can't be bought. They only start on the normal event timer.
	-- Paid boosts apply to everyone in this server for 30 minutes.
	{ Id = "ServerLuck", Name = "Server Luck x2", RobuxPrice = 49, ProductId = 3744907281 },
	{ Id = "ServerMutation", Name = "Server Mutation x2", RobuxPrice = 49, ProductId = 3744907494 },
	{ Id = "ServerSpeed", Name = "Server Unboxing x2", RobuxPrice = 49, ProductId = 3744907510 },
}
local SERVER_BOOST_SECONDS = 30 * 60
local lastSummon = {} -- [summon id or "Event"] = os.clock() of the last summon
local function eventRunning()
	return Social.AnyEventActive()
end
local function waitLeft(s)
	local key = s.IsEvent and "Event" or s.Id
	return math.max(0, math.ceil((lastSummon[key] or -math.huge) + (s.Cooldown or 0) - os.clock()))
end
summonInfo = function()
	local list = {}
	for _, s in ipairs(SUMMONS) do
		local robux = (s.RobuxPrice and s.ProductId ~= 0) and s.RobuxPrice or nil
		if s.Price or robux then
			local running = s.IsEvent and eventRunning()
			local wait = s.Price and waitLeft(s) or 0
			table.insert(list, { Id = s.Id, Name = s.Name, Price = s.Price, RobuxPrice = robux, ProductId = s.ProductId,
				RobuxBlocked = running and "Event running" or nil,
				Blocked = running and "An event is running" or (wait > 0 and ("Ready in " .. math.ceil(wait / 60) .. " min")) or nil })
		end
	end
	return list
end

-- Crate Rain has its own pool. Keep buried and timed world spawns independent.
function SNOW.RainTier(draw)
	-- Reserve 0.1% Divine and 0.5% Ancient per landing.
	if draw < .001 then return 12 end
	if draw < .006 then return 11 end
	draw=(draw-.006)/.994
	local seasonal=bloodMoonActive and BLOOD_TIER or SNOW.Active and SNOW.Tier or SNOW.HN.Active and SNOW.HN.Tier
	if seasonal then
		if draw<.1 then return seasonal end
		draw=(draw-.1)/.9
	end
	local boost = { [3]=2,[4]=4,[5]=6,[6]=9,[9]=10 }
	local total=0
	for i,r in ipairs(RARITIES) do total+=r.Weight*(boost[i] or 1) end
	local roll=draw*total
	for i,r in ipairs(RARITIES) do
		roll-=r.Weight*(boost[i] or 1)
		if roll<0 then return i end
	end
	return 1
end
local function startCrateRain()
	announceEvent:FireAllClients("", "Crate Rain! Crates are falling all over the island!", "CrateRain")
	task.spawn(function()
		for _ = 1, 25 do
			local tier=SNOW.RainTier(math.random())
			-- anywhere open on the island, never on a base
			local crate=spawnCrateAt(tier, randomCratePosition(),.5,false,SNOW.HiddenDrop(tier))
			crate:SetAttribute("RainDrop",true)
			task.wait(1)
		end
	end)
end

-- Server luck: 2x luck for everyone, time stacks (shown by a timer on screen)
local function addServerLuck(seconds)
	Social.ServerLuckUntil = math.max(Social.ServerLuckUntil, os.time()) + seconds
	workspace:SetAttribute("ServerLuckEndsAt", workspace:GetServerTimeNow() + (Social.ServerLuckUntil - os.time()))
end
Social.AddServerLuck = addServerLuck

-- Shared by purchases, admin boosts and milestones. Extend an existing boost
-- without resetting the unboxing speed accounting window.
function Social.ExtendBoost(key,seconds)
	if key=="ServerLuck" then addServerLuck(seconds) return end
	if key~="ServerSpeed" and key~="ServerMutation" then return end
	local now=os.time()
	local field=key.."Until"
	if key=="ServerSpeed" and (Social[field] or 0)<=now then Social.ServerSpeedStart=now end
	Social[field]=math.max(now,Social[field] or 0)+seconds
	workspace:SetAttribute(key.."EndsAt",workspace:GetServerTimeNow()+Social[field]-now)
end

-- Live server only. Population changes never award a boost by themselves.
do
	local progress=0
	local boosts={{"ServerLuck","Luck"},{"ServerMutation","Mutation Chance"},{"ServerSpeed","Unboxing Speed"}}
	-- Keep the live counter intact while an admin tests the normal reward path.
	local tester,savedProgress
	local function stopTest()
		if not tester then return end
		progress=savedProgress
		tester,savedProgress=nil,nil
	end
	local function goalFor(count)
		if count<3 and (not tester or tester=="global") then return 0 end
		if count<=4 then return 50 end
		return count==5 and 75 or 100
	end
	local function publish()
		workspace:SetAttribute("MilestoneGoal",goalFor(#Players:GetPlayers()))
		workspace:SetAttribute("MilestoneOpened",progress)
	end
	Players.PlayerAdded:Connect(publish)
	-- GetPlayers reflects the smaller roster once the player has been removed.
	Players.ChildRemoved:Connect(function(child)
		if tester and (child==tester or (tester=="global" and #Players:GetPlayers()<3)) then stopTest() end
		publish()
	end)
	publish()

	function Social.ValidMilestone(value)
		return type(value)=="string" and (value=="on" or value=="off" or value=="last"
			or value:match("^%d%d?$")~=nil)
	end
	function Social.MilestoneCommand(admin,value)
		local global=admin=="global"
		local count=#Players:GetPlayers()
		if not Social.ValidMilestone(value) then return "Usage: /milestone on, 49 or off",false end
		if global and count<3 then return "Requires 3 players.",false end
		if global and tester and tester~="global" then return "Local test active.",false end
		if value=="off" then
			stopTest()
			publish()
			return "Milestone test off. Normal progress restored.",true
		end
		if not tester then
			if not global and value~="on" and value~="last" then return "Run /milestone on first.",false end
			tester,savedProgress=admin,progress
			if not global then progress=0 end
		end
		local goal=goalFor(count)
		if value=="last" then
			progress=goal-1
		elseif value~="on" then
			local n=tonumber(value)
			if not global and n>=goal then return "Set progress from 0 to "..(goal-1)..".",false end
			progress=math.min(n,goal-1)
		end
		publish()
		return ("Milestone test: %d/%d. Rewards are real."):format(progress,goal),true
	end

	local function reward()
		local boost=boosts[math.random(#boosts)]
		Social.ExtendBoost(boost[1],600)
		for _=1,3 do
			SNOW.BonusDrop(1.5)
		end
		announceEvent:FireAllClients("", "2x "..boost[2].." for 10 minutes! 3 bonus crates dropped around the island.", "Milestone")
	end
	function Social.CountOpening()
		local goal=goalFor(#Players:GetPlayers())
		if goal==0 then return end
		progress+=1
		if progress>=goal then
			progress-=goal -- keep excess openings if the population fell mid-round
			if tester=="global" then stopTest() end
			task.defer(reward)
		end
		publish()
	end
end

Social.CrateRain = startCrateRain

-- id is "Snowstorm" (pay Cash) or "Snowstorm:Robux" (pay Robux)
local function summonEvent(player, id)
	if typeof(id) ~= "string" then return { ok = false } end
	local baseId, how = id:match("^(%w+):?(%w*)$")
	local summon
	for _, s in ipairs(SUMMONS) do
		if s.Id == baseId then summon = s end
	end
	if not summon then return { ok = false } end
	if how == "Robux" or not summon.Price then
		if not summon.RobuxPrice or summon.ProductId == 0 then return { ok = false, message = "Not set up yet" } end
		if summon.IsEvent and eventRunning() then return { ok = false, message = "An event is already running" } end
		MarketplaceService:PromptProductPurchase(player, summon.ProductId)
		return { ok = true }
	end
	id = baseId
	if not nearCashShop(player) then return { ok = false, message = "Walk up to the Cash Shop first" } end
	if summon.IsEvent and eventRunning() then return { ok = false, message = "An event is already running" } end
	if waitLeft(summon) > 0 then return { ok = false, message = "Someone summoned this recently, try again later" } end
	local cash = getStat(player, "Cash")
	if not cash or cash.Value < summon.Price then return { ok = false, message = "Not enough Cash" } end
	cash.Value -= summon.Price
	lastSummon[summon.IsEvent and "Event" or summon.Id] = os.clock()
	announceEvent:FireAllClients(player.Name, "a " .. summon.Name .. " for everyone!", "Summon")
	if id == "CrateRain" then startCrateRain()
	elseif SNOW.Starters[id] then SNOW.Starters[id]() end
	return { ok = true, message = summon.Name .. " summoned!" }
end


-- Robux summons: [productId] = summon. Granted right away; an event waits if another is running.
CashShop.summonProducts = {}
for _, s in ipairs(SUMMONS) do
	if s.ProductId and s.ProductId ~= 0 then
		CashShop.summonProducts[s.ProductId] = s
	end
end
CashShop.grantSummon = function(player, summon)
	if summon.Id == "ServerSpeed" or summon.Id == "ServerMutation" or summon.Id == "ServerLuck" then
		Social.ExtendBoost(summon.Id,SERVER_BOOST_SECONDS)
		announceEvent:FireAllClients(player.Name, summon.Name.." for everyone for 30 minutes!", summon.Id)
		return
	end
	announceEvent:FireAllClients(player.Name, "a " .. summon.Name .. " for everyone!", "Summon")
	if summon.Id == "CrateRain" then
		startCrateRain()
		return
	end
	task.spawn(function()
		while eventRunning() do task.wait(5) end
		lastSummon.Event = os.clock()
		if SNOW.Starters[summon.Id] then SNOW.Starters[summon.Id]() end
	end)
end

local function buyGems(player, amount)
	if not nearCashShop(player) then return { ok = false, message = "Walk up to the Cash Shop first" } end
	if not table.find(GEM_PACKS, amount) then return { ok = false } end
	local price = gemPrice(player, amount)
	local cash = getStat(player, "Cash")
	local gems = getStat(player, "Gems")
	if not cash or not gems or cash.Value < price then return { ok = false, message = "Not enough Cash" } end
	cash.Value -= price
	gems.Value += amount
	return { ok = true, message = "+" .. amount .. " Gems!" }
end

Players.PlayerRemoving:Connect(function(player)
	stockBought[player] = nil
	pendingCrateBuy[player] = nil
end)

CashShop.info = cashShopInfo
CashShop.buyCrate = buyStockCrate
CashShop.buyCrateRobux = buyStockCrateRobux
CashShop.buyBoost = buyBoost
CashShop.buyGems = buyGems
CashShop.summon = summonEvent
CashShop.products = CRATE_PRODUCTS
CashShop.grantRobux = grantRobuxCrate
end

------------------------------------------------------------------
-- TITLES: shown above your head, equipped in Menu > Titles
------------------------------------------------------------------
do
local CREATOR_ID = 803924825
local RICH_AMOUNT = 1e9
-- Chance to roll the event title (only during an event)
local TITLE_EVENT_CHANCES = { Unbox = 0.01, BloodCrate = 0.03, Prestige = 0.10 }

-- Style = how it's drawn: Plain (uses Color), Gold, Money, Rainbow, Blood, Storm
local TITLES = {
	{ Id="Xmas2026", Text="XMAS 2026", Style="Plain", Color="#4BFFA4", How="Redeem XMAS2026 during Christmas 2026", Event=true },
	{ Id="ChristmasMiracle", Text="Christmas Miracle", Style="Plain", Color="#FFDB6B", How="Unbox the North Star", Event=true },
	{ Id="Secret",Text="Secret",Style="Secret",Color="#101018",How="Unbox a Secret yourself" },
	{ Id = "Novice",     Text = "Novice",      Style = "Plain", Color = "#C8C8C8", How = "Start playing",        Playtime = 0 },
	{ Id = "Apprentice", Text = "Apprentice",  Style = "Plain", Color = "#8FD18F", How = "Play for 1 hour",      Playtime = 3600 },
	{ Id = "Miner",      Text = "Miner",       Style = "Plain", Color = "#E0A66B", How = "Play for 5 hours",     Playtime = 18000 },
	{ Id = "Veteran",    Text = "Veteran",     Style = "Plain", Color = "#6FB6FF", How = "Play for 24 hours",    Playtime = 86400 },
	{ Id = "Legend",     Text = "Legend",      Style = "Plain", Color = "#C77DFF", How = "Play for 100 hours",   Playtime = 360000 },
	{ Id = "VIP",        Text = "VIP",         Style = "Gold",    How = "Own the VIP gamepass" },
	{ Id = "Donator",    Text = "Donator",     Style = "Mint",    How = "Donate 100 R$" },
	{ Id = "Rich",       Text = "Rich",        Style = "Money",   How = "Have $1B cash at once" },
	{ Id = "RareHunter", Text = "Rare Hunter", Style = "Rainbow", How = "Own a gem with every normal mutation" },
	{ Id = "BloodMoon",  Text = "Blood Moon",  Style = "Blood",   How = "Rare roll when you unbox or prestige during a Blood Moon", Event = true },
	{ Id = "Snowy",      Text = "Snowy",       Style = "Snow",    How = "Roll when you unbox or prestige during a Snowstorm", Event = true },
	{ Id = "HighNoon",   Text = "High Noon",   Style = "HighNoon", How = "Very rare roll when you unbox or prestige during High Noon", Event = true },
	{ Id = "Zombified",  Text = "Zombified",   Style = "Zombie",  How = "Roll when you unbox during the Graveyard (admin event)", Event = true },
	{ Id = "Creator",    Text = "Creator",     Style = "Storm",   How = "Made this game", Secret = true },
	{ Id = "GOAT",       Text = "GOAT",        Style = "Goat",    How = "Meet the owner in game" }, -- only given by an admin (/title GOAT)
	{ Id = "Ninja",      Text = "Ninja",       Style = "Ninja",   How = "Finished the obby 30 times in a row without a single mistake", Secret = true },
	{ Id="Collector", Text="Collector", Style="Collector", How="Make 100 purchases from The Collector" },
	{ Id="Trendsetter", Text="Trendsetter", Style="Friendly", How="Claim the reward for 10 friends joining through your invites" },
	{ Id = "Loyal", Text = "Loyal", Style = "Royal", How = "Claim Day 14 of Daily Rewards" },
	{ Id = "OnTheGrind", Text = "On The Grind", Style = "Grind",   How = "Claim every playtime reward (7 days played)" },
	{ Id = "Friendly",   Text = "Friendly",    Style = "Friendly", How = "Be in a full server where everyone is your friend" },
	{ Id = "Boss",       Text = "Boss",        Style = "Boss",    How = "Given by an admin", Secret = true }, -- admin only (/title Boss), hidden from the list
	-- Buyable with Cash (late game)
	{ Id = "Tycoon",     Text = "Tycoon",      Style = "Diamond", How = "Buy it for $25B",  Price = 25000000000 },
	{ Id = "GemMogul",   Text = "Gem Mogul",   Style = "Royal",   How = "Buy it for $250B", Price = 250000000000 },
}
local TITLE_BY_ID = {}
for _, t in ipairs(TITLES) do
	TITLE_BY_ID[t.Id] = t
end
local normalMutations = {}
for _, m in ipairs(MUTATIONS) do
	if not m.Limited then -- normal + recurring event mutations count, one-off events don't
		table.insert(normalMutations, m.Name)
	end
end
TITLE_BY_ID.RareHunter.How = "Own a gem with every normal mutation (" .. table.concat(normalMutations, " + ") .. ")"

do -- the client reads this to draw titles
	local value = ReplicatedStorage:FindFirstChild("TitleCatalog") or Instance.new("StringValue")
	value.Name = "TitleCatalog"
	value.Value = game:GetService("HttpService"):JSONEncode(TITLES)
	value.Parent = ReplicatedStorage
end

local function hasTitle(player, id)
	local prof = profile[player]
	return prof ~= nil and prof.Titles ~= nil and prof.Titles[id] == true
end

local function equipTitle(player, id)
	local prof = profile[player]
	if not prof then return end
	prof.EquippedTitle = id
	player:SetAttribute("Title", id)
end

local function unlockTitle(player, id, quiet, adminGrant)
	local prof = profile[player]
	if not prof or not saveAllowed[player] or hasTitle(player, id) then return end
	prof.Titles = prof.Titles or {}
	prof.Titles[id] = true
	if adminGrant then
		prof.AdminTitles=prof.AdminTitles or {}
		prof.AdminTitles[id]=true
	end
	local t = TITLE_BY_ID[id]
	if not quiet then
		notify(player, "New title unlocked: " .. t.Text .. "! Equip it in Menu > Titles")
		if t.Event or id == "RareHunter" or id == "Rich" then
			announceEvent:FireAllClients(player.Name, t.Text, "Title")
		end
	end
	if not prof.EquippedTitle or prof.EquippedTitle == "Novice" then
		equipTitle(player, id)
	end
end

local function checkTitles(player)
	local prof = profile[player]
	if not prof or not saveAllowed[player] then return end
	for _, t in ipairs(TITLES) do
		if t.Playtime and (prof.Playtime or 0) >= t.Playtime then
			unlockTitle(player, t.Id, t.Playtime == 0)
		end
	end
	if isVip(player) then unlockTitle(player, "VIP") end
	if (prof.ProductRobux or 0) >= 100 then unlockTitle(player, "Donator") end
	if player.UserId == CREATOR_ID then unlockTitle(player, "Creator") end
	local cash = getStat(player, "Cash")
	if cash and cash.Value >= RICH_AMOUNT then unlockTitle(player, "Rich") end

	-- RARE HUNTER: one gem with every normal (non-event) mutation
	local plot = plotOf[player]
	if plot and #normalMutations > 0 and not hasTitle(player, "RareHunter") then
		for _, gem in pairs(plot.StandGems) do
			if gem and gem.Mutation then
				local list = gem.Mutation:split(" ")
				local all = true
				for _, name in ipairs(normalMutations) do
					if not table.find(list, name) then
						all = false
						break
					end
				end
				if all then
					unlockTitle(player, "RareHunter")
					break
				end
			end
		end
	end

	if prof.EquippedTitle and not hasTitle(player, prof.EquippedTitle) then
		prof.EquippedTitle = nil
	end
	player:SetAttribute("Title", prof.EquippedTitle)
end

-- Rolled when you unbox or prestige during an event
local SNOW_TITLE_CHANCES = { Unbox = 0.03, SnowCrate = 0.06, Prestige = 0.15 }
titleHooks.onBigAction = function(player, kind)
	if bloodMoonActive and not hasTitle(player, "BloodMoon") and math.random() < (TITLE_EVENT_CHANCES[kind] or 0) then
		unlockTitle(player, "BloodMoon")
	end
	if SNOW.Active and not hasTitle(player, "Snowy") and math.random() < (SNOW_TITLE_CHANCES[kind] or 0) then
		unlockTitle(player, "Snowy")
	end
	-- High Noon: rarer than the other event titles
	local HN_TITLE_CHANCES = { Unbox = 0.006, HighNoonCrate = 0.02, Prestige = 0.07 }
	if SNOW.HN.Active and not hasTitle(player, "HighNoon") and math.random() < (HN_TITLE_CHANCES[kind] or 0) then
		unlockTitle(player, "HighNoon")
	end
	if SNOW.Grave.Active and not hasTitle(player, "Zombified") and kind ~= "Prestige" and math.random() < 0.04 then
		unlockTitle(player, "Zombified")
	end
end

-- Playtime counter + title checks every 10 seconds
task.spawn(function()
	while true do
		task.wait(10)
		for _, player in ipairs(Players:GetPlayers()) do
			local prof = profile[player]
			if prof and saveAllowed[player] then
				prof.Playtime = (prof.Playtime or 0) + 10
				checkTitles(player)
			end
		end
	end
end)
titleHooks.check = checkTitles

titleHooks.TITLES = TITLES
titleHooks.unlock = unlockTitle
titleHooks.hasTitle = hasTitle
titleHooks.equipTitle = equipTitle
end

------------------------------------------------------------------
-- PLAYTIME REWARDS: one-time rewards for your total time played (Menu > Stats)
------------------------------------------------------------------
do
	-- Crate = tier number (4 Epic, 5 Legendary, 6 Mythic, 9 Celestial)
	-- Boosts = { Luck / Speed / Clover = minutes } (same as the Cash Shop potions)
	local REWARDS = {
		{ Id = "15m", Time = 15 * 60,       Text = "15 minutes", Gems = 30,   Boosts = { Speed = 10, Luck = 10 } },
		{ Id = "30m", Time = 30 * 60,       Text = "30 minutes", Gems = 50,   Boosts = { Luck = 15 } },
		{ Id = "1h",  Time = 3600,          Text = "1 hour",     Gems = 100,  Spins = 2 },
		{ Id = "2h",  Time = 2 * 3600,      Text = "2 hours",    Crate = 4,   Gems = 120, Boosts = { Speed = 20 } },
		{ Id = "4h",  Time = 4 * 3600,      Text = "4 hours",    Gems = 300,  Boosts = { Luck = 30, Speed = 30 } },
		{ Id = "12h", Time = 12 * 3600,     Text = "12 hours",   Crate = 5,   Gems = 400, Spins = 3, Boosts = { Clover = 30 } },
		{ Id = "24h", Time = 24 * 3600,     Text = "24 hours",   Crate = 6,   Gems = 800, Boosts = { Luck = 60, Speed = 60 } },
		{ Id = "2d",  Time = 48 * 3600,     Text = "2 days",     Crate = 6,   Gems = 1000, Spins = 5 },
		{ Id = "7d",  Time = 7 * 24 * 3600, Text = "7 days",     Crate = 9,   Gems = 2500, Spins = 5, Boosts = { Luck = 60, Clover = 60 } },
	}
	local BOOST_NAMES = { Luck = "Luck", Speed = "Speed", Clover = "Lucky Charm" }
	local function rewardText(r, player)
		local parts = {}
		if r.Gems then table.insert(parts, formatNumber(SNOW.gemReward(player, r.Gems)) .. " Gems") end
		if r.Crate then table.insert(parts, RARITIES[r.Crate].Name .. " crate") end
		if r.Spins then table.insert(parts, r.Spins .. (r.Spins == 1 and " spin" or " spins")) end
		for _, key in ipairs({ "Luck", "Speed", "Clover" }) do
			if r.Boosts and r.Boosts[key] then
				table.insert(parts, BOOST_NAMES[key] .. " " .. r.Boosts[key] .. "m")
			end
		end
		return table.concat(parts, " + ")
	end
	function Social.ClaimTime(player,id)
		local prof=profile[player]
		if not prof or not saveAllowed[player] then return false end
		local claimed=false
		prof.PlaytimeRewards = prof.PlaytimeRewards or {}
		for _, r in ipairs(REWARDS) do
			if id==r.Id and not prof.PlaytimeRewards[r.Id] and (prof.Playtime or 0) >= r.Time then
				claimed=true
				prof.PlaytimeRewards[r.Id] = true
				if r.Gems then
					local gems = getStat(player, "Gems")
					if gems then gems.Value += SNOW.gemReward(player, r.Gems) end
				end
				if r.Crate then
					prof.PendingCrates = prof.PendingCrates or {}
					table.insert(prof.PendingCrates, r.Crate) -- goes on your next free workbench
				end
				if r.Spins then
					prof.ExtraSpins = (prof.ExtraSpins or 0) + r.Spins
				end
				for key, minutes in pairs(r.Boosts or {}) do
					-- Never shorten an active admin boost when claiming playtime rewards.
					prof.Boosts = prof.Boosts or {}
					local now = os.time()
					prof.Boosts[key] = math.max(prof.Boosts[key] or 0, now) + minutes * 60
				end
				shopEvent:FireClient(player, "Notify", "Played " .. r.Text .. "! +" .. rewardText(r, player))
			end
		end
		-- Every playtime reward claimed: "On The Grind" title
		local all = true
		for _, r in ipairs(REWARDS) do
			if not prof.PlaytimeRewards[r.Id] then all = false break end
		end
		if all and titleHooks.hasTitle and not titleHooks.hasTitle(player, "OnTheGrind") then
			titleHooks.unlock(player, "OnTheGrind")
		end
		return claimed
	end

	local function duration(seconds)
		seconds = math.floor(seconds or 0)
		local d, h, m = math.floor(seconds / 86400), math.floor(seconds % 86400 / 3600), math.floor(seconds % 3600 / 60)
		if d > 0 then return d .. "d " .. h .. "h " .. m .. "m" end
		if h > 0 then return h .. "h " .. m .. "m" end
		return m .. "m"
	end

	-- Everything the Stats tab shows
	Social.StatsFor = function(player)
		local prof = profile[player]
		if not prof then return { ok = false } end
		local found, secrets, totalFound, totalSecrets = 0, 0, 0, 0
		for id, def in pairs(GEMS) do
			if not def.Exclusive then
				if def.Secret then totalSecrets += 1 else totalFound += 1 end
				if prof.Found and prof.Found[id] then
					if def.Secret then secrets += 1 else found += 1 end
				end
			end
		end
		local achievements = 0
		for _ in pairs(prof.Achievements or {}) do achievements += 1 end
		local titles = 0
		for _ in pairs(prof.Titles or {}) do titles += 1 end
		local stats = {
			{ "Time played", duration(prof.Playtime) },
			{ "Cash earned (all time)", "$" .. formatNumber(math.floor(prof.TotalEarned or 0)) },
			{ "Most Cash at once", "$" .. formatNumber(math.floor(prof.PeakCash or 0)) },
			{ "Prestige", tostring(prof.Prestige or 0) },
			{ "Crates unboxed", formatNumber(prof.Unboxed or 0) },
			{ "Gems found", found .. " / " .. totalFound },
			{ "Secrets found", secrets .. " / " .. totalSecrets },
			{ "Successful steals", formatNumber(prof.Steals or 0) },
			{ "Obby finishes", formatNumber(prof.ObbyTotal or 0) },
			{ "Base likes", formatNumber(prof.Likes or 0) },
			{ "Achievements", tostring(achievements) },
			{ "Titles owned", tostring(titles) },
		}
		local rewards = {}
		for _, r in ipairs(REWARDS) do
			table.insert(rewards, { Id=r.Id, Text = r.Text, Reward = rewardText(r, player), Done = (prof.PlaytimeRewards or {})[r.Id] == true,
				Left = math.max(0, r.Time - (prof.Playtime or 0)) })
		end
		return { ok = true, records = Social.RecordRows(prof), stats = stats, rewards = rewards, playtime = prof.Playtime or 0 }
	end
end

local function doPrestige(player, plot)
	local prof = profile[player]
	-- Loot someone is stealing from this base right now is gone (it was part of the old run)
	for thief, carry in pairs(carrying) do
		if carry.FromPlot == plot then
			endCarry(thief)
			shopEvent:FireClient(thief, "Notify", player.DisplayName .. " prestiged, so the " .. Social.LootName(carry) .. " you were stealing vanished!")
		end
	end
	prof.Prestige = prestigeOf(player) + 1
	prof.PriceIncome = 0 -- shop prices follow your new (lower) income after a prestige

	local wallet = getStat(player, "Cash")
	local startingCash = Social.PrestigeCash(prof.Prestige)
	-- A player can pay with stored base income. Exclude any wallet increase from earnings.
	plot.PadTransfer += math.max(0, startingCash - wallet.Value)
	wallet.Value = startingCash
	plot.Stored = 0

	Social.Prestigium(player,plot,true)
	-- Clear this run after retaining the permanent gem.
	plot.StandGems = {}
	prof.Backpack = {}
	prof.ReelBackpack={}
	-- VIPs get a fresh VIP Gem after every prestige (goes on the first free stand)
	for k=#prof.PendingGems,1,-1 do
		local gem=prof.PendingGems[k]
		if gem.Id=="VipGem" and (gem.RunOnly or isVip(player)) then table.remove(prof.PendingGems,k) end
	end
	if isVip(player) then
		table.insert(prof.PendingGems,1,{Id="VipGem"})
	end
	plot.Stands = START_STANDS

	-- All workbench crates belong to this run, even on permanent benches.
	plot.Benches = {}
	prof.Stash = {0,0,0,0}
	prof.StashPaid={}
	plot.StoreStash={}
	if plot.UpdateStash then plot.UpdateStash() end
	plot.Upgrades.Workbench2 = nil
	for _, i in ipairs({ 6, 8, 11 }) do
		plot.Upgrades["Bench" .. i] = nil
	end

	local stat = getStat(player, "Prestige")
	if stat then
		stat.Value = prof.Prestige
	end
	local gems = getStat(player, "Gems")
	if gems then
		gems.Value += SNOW.gemReward(player, PRESTIGE_GEM_REWARD * prof.Prestige)
	end
	refresh(plot)
	announceEvent:FireAllClients(player.Name, "Prestige " .. prof.Prestige, "Prestige")
	if titleHooks.onBigAction then
		titleHooks.onBigAction(player, "Prestige")
	end
end

local function nearSpinWheel(player)
	local root = getRoot(player)
	return root ~= nil and (root.Position - spinWheelPosition).Magnitude <= 20
end

local function spinTimeLeft(player)
	local prof = profile[player]
	return prof and math.max(0, (prof.LastSpin or 0) + SPIN_COOLDOWN - os.time()) or 0
end

function SNOW.spinWeight(r)
		if SNOW.Grave.Active and r.Weight <= 5 and r.Kind ~= "VIP" then
			return r.Weight * SNOW.Grave.SpinRareMult
		end
		return r.Weight
	end
	local function rollSpin()
	local weightOf=SNOW.spinWeight
	local total = 0
	for _, r in ipairs(SPIN_REWARDS) do
		total += weightOf(r)
	end
	local roll = math.random() * total
	for i, r in ipairs(SPIN_REWARDS) do
		roll -= weightOf(r)
		if roll <= 0 then
			return i
		end
	end
	return 1
end

function SNOW.wheelCrate(player,prof,tier)
	local plot=plotOf[player]
	local name=SNOW.CrateName(RARITIES[tier])
	local slot=plot and firstFreeBench(plot)
	if slot then
		plot.Benches[slot]={Rarity=tier,EndsAt=os.time()+unboxTime(plot,tier)}
		updateBench(plot,slot)
		return name.." delivered to workbench #"..slot.."!"
	end
	local free=plot and plot.FreeStash and plot.FreeStash()
	if free then
		plot.SetStash(free,tier,false)
		plot.UpdateStash()
		return name.." delivered to stash #"..free.."!"
	end
	table.insert(prof.PendingCrates,{Rarity=tier,Wheel=true})
	return name.." saved! Free a workbench or stash slot to receive it."
end
local function grantSpinReward(player, reward)
	local prof = profile[player]
	if reward.Kind == "Cash" or reward.Kind == "Gems" then
		local stat = getStat(player, reward.Kind)
		if stat then
			stat.Value += reward.Kind == "Gems" and SNOW.gemReward(player, reward.Amount) or reward.Amount
		end
		if reward.Kind == "Gems" then return "You won " .. formatNumber(SNOW.gemReward(player, reward.Amount)) .. " Gems!" end
		return "You won " .. reward.Name .. "!"
	elseif reward.Kind == "Crate" then
		return SNOW.wheelCrate(player,prof,reward.Rarity)
	elseif reward.Kind == "LegendaryGem" then
		local gem = rollGem(5, luckFor(player), mutationMultFor(player))
		table.insert(prof.PendingGems, gem)
		announceEvent:FireAllClients(player.Name, gemName(gem) .. " from the Daily Spin", "Legendary")
		return "JACKPOT! You won a " .. gemName(gem) .. "! It goes on your next free stand."
	elseif reward.Kind == "ExtraSpin" then
		prof.ExtraSpins = (prof.ExtraSpins or 0) + 1
		return "You won +1 Spin! Spin again right now."
	elseif reward.Kind == "VIP" then
		if isVip(player) then
			-- already VIP: a Mythic crate instead (goes on your next free workbench)
			return "Already VIP! "..SNOW.wheelCrate(player,prof,6)
		end
		prof.VipFromSpin = true
		checkVipGem(player)
		announceEvent:FireAllClients(player.Name, "VIP from the Daily Spin", "Legendary")
		return "JACKPOT! You won VIP forever!"
	end
	return "You won " .. reward.Name
end

function SNOW.FinishSpin(p,token)
	local prof=profile[p]
	local item=prof and prof.WaitingSpin
	if not item or item.Token~=token then
		local prior=prof and prof.LastSpinResult
		if prior and prior.Token==token then return prior.Message end
		return
	end
	if item.Granting then return end
	item.Granting=true
	local msg=grantSpinReward(p,SPIN_REWARDS[item.Index])
	prof.LastSpinResult={Token=token,Message=msg}
	prof.WaitingSpin=nil
	return msg
end
local function spinInfo(player)
	local prof = profile[player]
	local weights={}
	for i,r in ipairs(SPIN_REWARDS) do weights[i]=SNOW.spinWeight(r) end
	return {
		weights=weights,
		nextIn = spinTimeLeft(player),
		extra = prof and prof.ExtraSpins or 0,
		canRespin = RESPIN_PRODUCT_ID ~= 0 and canBuyPaidRandom(player),
		respinPrice = RESPIN_PRICE,
	}
end

spinPrompt.Triggered:Connect(function(player)
	shopEvent:FireClient(player, "Spin", spinInfo(player))
end)

------------------------------------------------------------------
-- LEADERBOARDS: global top 10s on a board in the plaza
------------------------------------------------------------------
do
	local function short(n)
		for _, s in ipairs({ { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if n >= s[1] then
				return (string.format("%.2f", n / s[1]):gsub("%.?0+$", "")) .. s[2]
			end
		end
		return tostring(math.floor(n))
	end
	-- All plaza boards rank lifetime totals, including play before the reset.
	function SNOW.BoardScore(p,key)
		return math.max(0,math.floor(p[key] or 0))
	end
	-- Side = where the #1 player's statue goes on top of the board (-1 left corner, 0 middle, 1 right corner)
	local earningsStore = DataStoreService:GetOrderedDataStore("LB_TotalEarned_v1")
	local LEADERBOARDS = {
		{ Key = "TotalEarned", Title = "TOP EARNERS", Tag = "#1 Earner", Color = Color3.fromRGB(255, 205, 70), Side = -1, Pose = "Sit",
			Store = earningsStore, Format = function(v) return "$" .. short(v) end },
		{ Key = "RobuxSpent", Title = "TOP DONATORS", Tag = "#1 Donator", Color = Color3.fromRGB(110, 235, 130), Side = 0, Pose = "Stand",
			Store = DataStoreService:GetOrderedDataStore("LB_RobuxSpent_v1"), Format = function(v) return "R$ " .. short(v) end },
		{ Key = "Playtime", Title = "TOP PLAYTIME", Tag = "#1 Playtime", Color = Color3.fromRGB(195, 140, 255), Side = 1, Pose = "Sit",
			Store = DataStoreService:GetOrderedDataStore("LB_Playtime_v1"), Format = function(v) return string.format("%dh %02dm", math.floor(v/3600), math.floor(v/60)%60) end },
	}
	local RANK_COLORS = { Color3.fromRGB(255, 200, 50), Color3.fromRGB(200, 205, 215), Color3.fromRGB(215, 135, 75) }

	-- Sized to fit between the two paths (it used to stick out onto them). Everything on the
	-- board is drawn at the same pixel size, just scaled down (PixelsPerStud below).
	local BOARD_SCALE = 22 / 31
	local W, H = 31 * BOARD_SCALE, 14 * BOARD_SCALE
	local angle = math.rad(150)
	local boardBase = CFrame.lookAt(Vector3.new(math.cos(angle) * MARKET_RADIUS, 0, math.sin(angle) * MARKET_RADIUS), Vector3.new(0, 0, 0))
	local boardY = 9.5
	local board = makePart({ Name = "Leaderboard", Size = Vector3.new(W, H, 1), CFrame = boardBase * CFrame.new(0, boardY, 0),
		Color = Color3.fromRGB(25, 22, 32), Material = Enum.Material.SmoothPlastic, Parent = world })
	makePart({ Name = "BoardFrame", Size = Vector3.new(W + 0.8, H + 0.8, 0.8), CFrame = boardBase * CFrame.new(0, boardY, 0.2),
		Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.Wood, Parent = world })
	for _, side in ipairs({ -1, 1 }) do
		makePart({ Name = "BoardPost", Size = Vector3.new(1, boardY - H / 2 + 0.5, 1), CFrame = boardBase * CFrame.new(side * (W / 2 - 1.5), (boardY - H / 2) / 2, 0.6),
			Color = Color3.fromRGB(70, 50, 35), Material = Enum.Material.Wood, Parent = world })
	end

	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50 / BOARD_SCALE
	gui.LightInfluence = 0
	gui.MaxDistance = 150
	gui.Parent = board
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(1, 1, 1)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local bgGrad = Instance.new("UIGradient")
	bgGrad.Color = ColorSequence.new(Color3.fromRGB(30, 26, 44), Color3.fromRGB(16, 14, 22))
	bgGrad.Rotation = 90
	bgGrad.Parent = bg

	local rows = {} -- [board][rank] = { Rank, Avatar, Name, Value }
	for b, lb in ipairs(LEADERBOARDS) do
		local col = Instance.new("Frame")
		col.Position = UDim2.new((b - 1) / 3, 16, 0, 20)
		col.Size = UDim2.new(1 / 3, -28, 1, -68) -- leaves room for the refresh timer at the bottom
		col.BackgroundColor3 = Color3.fromRGB(14, 12, 20)
		col.BackgroundTransparency = 0.2
		col.Parent = bg
		local cc = Instance.new("UICorner")
		cc.CornerRadius = UDim.new(0, 16)
		cc.Parent = col
		local stroke = Instance.new("UIStroke")
		stroke.Color = lb.Color
		stroke.Thickness = 3
		stroke.Transparency = 0.3
		stroke.Parent = col

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 74)
		title.BackgroundTransparency = 1
		title.Text = lb.Title
		title.TextColor3 = lb.Color
		title.Font = Enum.Font.GothamBlack
		title.TextSize = 40
		title.Parent = col

		rows[b] = {}
		for r = 1, 10 do
			local row = Instance.new("Frame")
			row.Position = UDim2.new(0, 14, 0, 78 + (r - 1) * 52)
			row.Size = UDim2.new(1, -28, 0, 46)
			row.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
			row.BackgroundTransparency = r % 2 == 1 and 0.93 or 0.97
			row.Parent = col
			local rc = Instance.new("UICorner")
			rc.CornerRadius = UDim.new(0, 10)
			rc.Parent = row

			local rank = Instance.new("TextLabel")
			rank.Position = UDim2.fromOffset(6, 5)
			rank.Size = UDim2.fromOffset(36, 36)
			rank.BackgroundColor3 = RANK_COLORS[r] or Color3.fromRGB(60, 56, 72)
			rank.Text = tostring(r)
			rank.TextColor3 = r <= 3 and Color3.fromRGB(30, 22, 10) or Color3.new(1, 1, 1)
			rank.Font = Enum.Font.GothamBlack
			rank.TextSize = 22
			rank.Parent = row
			local rkc = Instance.new("UICorner")
			rkc.CornerRadius = UDim.new(1, 0)
			rkc.Parent = rank

			local avatar = Instance.new("ImageLabel")
			avatar.Position = UDim2.fromOffset(50, 4)
			avatar.Size = UDim2.fromOffset(38, 38)
			avatar.BackgroundColor3 = Color3.fromRGB(40, 36, 52)
			avatar.Image = ""
			avatar.Parent = row
			local ac = Instance.new("UICorner")
			ac.CornerRadius = UDim.new(1, 0)
			ac.Parent = avatar

			local name = Instance.new("TextLabel")
			name.Position = UDim2.fromOffset(98, 0)
			name.Size = UDim2.new(0.58, -98, 1, 0)
			name.BackgroundTransparency = 1
			name.Text = "---"
			name.TextColor3 = r <= 3 and RANK_COLORS[r] or Color3.fromRGB(235, 235, 240)
			name.Font = Enum.Font.GothamBold
			name.TextSize = 22
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.TextTruncate = Enum.TextTruncate.AtEnd
			name.Parent = row

			local value = Instance.new("TextLabel")
			value.AnchorPoint = Vector2.new(1, 0)
			value.Position = UDim2.new(1, -12, 0, 0)
			value.Size = UDim2.new(0.42, -12, 1, 0)
			value.BackgroundTransparency = 1
			value.Text = ""
			value.TextColor3 = Color3.fromRGB(150, 235, 150)
			value.Font = Enum.Font.GothamBlack
			value.TextSize = 22
			value.TextXAlignment = Enum.TextXAlignment.Right
			value.Parent = row

			rows[b][r] = { Name = name, Value = value, Avatar = avatar }
		end
	end

	local nameCache = {}
	local function nameOf(userId)
		if not nameCache[userId] then
			local ok, name = pcall(function()
				return Players:GetNameFromUserIdAsync(userId)
			end)
			nameCache[userId] = ok and name or ("Player" .. userId)
		end
		return nameCache[userId]
	end

	-- #1 player's avatar sits on the board's top corner (left: earners, right: prestige)
	local statues = {}
	-- A classic noob stands in until someone takes the #1 spot
	local function makeNoob()
		local desc = Instance.new("HumanoidDescription")
		desc.HeadColor = Color3.fromRGB(245, 205, 48)
		desc.LeftArmColor = Color3.fromRGB(245, 205, 48)
		desc.RightArmColor = Color3.fromRGB(245, 205, 48)
		desc.TorsoColor = Color3.fromRGB(13, 105, 172)
		desc.LeftLegColor = Color3.fromRGB(75, 151, 75)
		desc.RightLegColor = Color3.fromRGB(75, 151, 75)
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end
	local function placeStatue(b, userId)
		local lb = LEADERBOARDS[b]
		local key = userId or "noob"
		if statues[b] and statues[b].UserId == key then return end
		if statues[b] then
			statues[b].Model:Destroy()
			statues[b] = nil
		end
		local ok, model = pcall(function()
			if userId then
				-- always build an R15 body from their look, so the sit pose and wave work for everyone
				local desc = Players:GetHumanoidDescriptionFromUserId(userId)
				return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
			end
			return makeNoob()
		end)
		if not ok or not model then return end
		model.Name = "Top1_" .. lb.Key
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum then
			hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
			hum.PlatformStand = true
		end
		local root = model:FindFirstChild("HumanoidRootPart")
		if not root then
			model:Destroy()
			return
		end
		for _, p in ipairs(model:GetDescendants()) do
			if p:IsA("BasePart") then
				p.Anchored = false
				p.CanCollide = false
				p.CanTouch = false
				p.CanQuery = false
				p.Massless = true
			end
		end
		root.Anchored = true
		local top = boardY + H / 2 + 0.4
		if lb.Pose == "Sit" then
			-- (the sitting pose itself is applied after the model is in the world, see below)
			-- (the board faces the plaza, so a viewer's left is the board's +X: hence -Side)
			root.CFrame = boardBase * CFrame.new(-lb.Side * (W / 2 - 1.6), top + 1.55, -0.35)
		else
			-- standing on top of the board
			local hip = hum and hum.HipHeight or 2
			root.CFrame = boardBase * CFrame.new(-lb.Side * (W / 2 - 1.6), top + hip + root.Size.Y / 2, 0)
		end
		-- name tag
		local head = model:FindFirstChild("Head")
		if head then
			local tag = addLabel(head, lb.Tag .. "\n" .. (userId and nameOf(userId) or "Could be you!"), 170, 50, 2.6)
			tag.TextColor3 = lb.Color
		end
		model.Parent = world
		statues[b] = { UserId = key, Model = model }
		-- Sitting pose (R15): legs forward, knees bent down. Roblox now builds bodies with
		-- AnimationConstraint joints (older rigs use Motor6D), so both kinds are bent here.
		-- Re-applied a few times because the body can be rebuilt right after it enters the world.
		if lb.Pose == "Sit" then
			local base = {}
			local function sit()
				for name, angle in pairs({ RightHip = 90, LeftHip = 90, RightKnee = -90, LeftKnee = -90 }) do
					for _, j in ipairs(model:GetDescendants()) do
						if j.Name == name then
							local bend = CFrame.Angles(math.rad(angle), 0, 0)
							if j:IsA("Motor6D") then
								base[j] = base[j] or j.C0
								j.C0 = base[j] * bend
							elseif j:IsA("AnimationConstraint") and j.Attachment0 then
								local att = j.Attachment0
								base[att] = base[att] or att.CFrame
								att.CFrame = base[att] * bend
							end
						end
					end
				end
			end
			task.defer(sit)
			task.delay(1, sit)
			task.delay(4, sit)
		end
		-- wave on a loop so the statues feel alive (Roblox's default R15 wave emote)
		if hum then
			local animator = hum:FindFirstChildOfClass("Animator") or Instance.new("Animator")
			animator.Parent = hum
			local anim = Instance.new("Animation")
			anim.AnimationId = "rbxassetid://507770239"
			local okTrack, track = pcall(function()
				return animator:LoadAnimation(anim)
			end)
			if okTrack and track then
				track.Looped = true
				track:Play(0.3, 1, lb.Pose == "Stand" and 1 or 0.7)
			end
		end
	end

	-- Fillers right away, real #1s replace them on the first update
	task.spawn(function()
		for b in ipairs(LEADERBOARDS) do
			placeStatue(b, nil)
		end
	end)

	-- Admin wipes remove only earnings and playtime.
	SNOW.ClearLeaderboards = function(userId)
		for _, lb in ipairs(LEADERBOARDS) do
			if lb.Key ~= "RobuxSpent" then -- Robux spent is kept, so they stay on Top Donators
				pcall(function() lb.Store:RemoveAsync(tostring(userId)) end)
			end
		end
	end
	local cleared = {} -- ["userId:Key"] = true once a 0 has been taken off the board this server
	-- Lifetime earnings only go up. Explicit wipes clear the entry separately.
	SNOW.PushEarnings = function(player, total)
		local ok, err = pcall(function()
			earningsStore:UpdateAsync(tostring(player.UserId), function(previous)
				if previous and previous >= total then return nil end
				return total
			end)
		end)
		if not ok then warn("[GemTycoon] Top Earners write failed:", err) end
	end
	local function updateLeaderboards()
		-- Push everyone's current numbers. A 0 (after a wipe, or a prestige set back to 0)
		-- removes the old entry instead, so stale numbers don't stay up.
		for _, player in ipairs(Players:GetPlayers()) do
			local prof = profile[player]
			if prof and saveAllowed[player] then
				for _, lb in ipairs(LEADERBOARDS) do
					local value = SNOW.BoardScore(prof,lb.Key)
					local id = player.UserId .. ":" .. lb.Key
					if lb.Key == "TotalEarned" then
						if value > 0 then SNOW.PushEarnings(player, value) end
					elseif lb.Key=="RobuxSpent" then
						if value>0 then
							pcall(function()
								lb.Store:UpdateAsync(tostring(player.UserId),function(old)
									return math.max(old or 0,value)
								end)
							end)
						end
					elseif value > 0 then
						cleared[id] = nil
						pcall(function()
							lb.Store:SetAsync(tostring(player.UserId), value)
						end)
					elseif not cleared[id] then
						cleared[id] = true
						pcall(function()
							lb.Store:RemoveAsync(tostring(player.UserId))
						end)
					end
				end
			end
		end
		-- Read the top 10s
		for b, lb in ipairs(LEADERBOARDS) do
			local ok, pages = pcall(function()
				return lb.Store:GetSortedAsync(false, 10)
			end)
			if not ok then
				warn("[GemTycoon] Leaderboard read failed:", lb.Key, pages)
			elseif pages then
				local entries = pages:GetCurrentPage()
				if lb.Key == "TotalEarned" then
					-- Sorted pages can lag a successful write. Merge the latest local
					-- totals into a copy so a stale page cannot hide a new top-ten score.
					local byId = {}
					for _, row in ipairs(entries) do byId[tostring(row.key)] = row.value end
					for _, member in ipairs(Players:GetPlayers()) do
						local p = profile[member]
						if p and saveAllowed[member] then
							local key = tostring(member.UserId)
							local score = SNOW.BoardScore(p,lb.Key)
							if score > (byId[key] or 0) then byId[key] = score end
						end
					end
					entries = {}
					for key, score in pairs(byId) do
						table.insert(entries, {key = key, value = score})
					end
					table.sort(entries, function(a, b)
						if a.value == b.value then return a.key < b.key end
						return a.value > b.value
					end)
				end
				for r = 1, 10 do
					local entry = entries[r]
					local row = rows[b][r]
					if entry then
						local userId = tonumber(entry.key)
						row.Name.Text = nameOf(userId)
						row.Value.Text = lb.Format(entry.value)
						row.Avatar.Image = "rbxthumb://type=AvatarHeadShot&id=" .. userId .. "&w=48&h=48"
					else
						row.Name.Text = "---"
						row.Value.Text = ""
						row.Avatar.Image = ""
					end
				end
				placeStatue(b, entries[1] and tonumber(entries[1].key) or nil)
			end
		end
	end

	-- "Leaderboard refresh in: m:ss" along the bottom of the board
	local timerLabel = Instance.new("TextLabel")
	timerLabel.AnchorPoint = Vector2.new(0.5, 1)
	timerLabel.Position = UDim2.new(0.5, 0, 1, -8)
	timerLabel.Size = UDim2.new(1, -40, 0, 34)
	timerLabel.BackgroundTransparency = 1
	timerLabel.Font = Enum.Font.GothamBold
	timerLabel.TextSize = 26
	timerLabel.TextColor3 = Color3.fromRGB(170, 165, 190)
	timerLabel.Text = ""
	timerLabel.Parent = bg

	local REFRESH_EVERY = 120
	local nextAt = os.clock() + 15
	-- Admin "Refresh now" (/lbrefresh): the loop below refreshes within a second
	SNOW.RefreshLeaderboards = function() nextAt = os.clock() end
	task.spawn(function()
		while true do
			local left = math.max(0, math.ceil(nextAt - os.clock()))
			timerLabel.Text = string.format("Leaderboard refresh in: %d:%02d", math.floor(left / 60), left % 60)
			if left <= 0 then
				timerLabel.Text = "Refreshing..."
				updateLeaderboards()
				nextAt = os.clock() + REFRESH_EVERY
			end
			task.wait(1)
		end
	end)
end

------------------------------------------------------------------
-- SHOP ACTIONS (client asks, server checks everything)
------------------------------------------------------------------
local function ownsItem(player, item)
	local c = cosmetics[player]
	return item.Price == 0 or (c ~= nil and c.Owned[item.Id] == true)
end

local function shopState(player)
	local c = cosmetics[player]
	local owned, equipped = {}, {}
	for _, item in ipairs(SHOP_ITEMS) do
		if ownsItem(player, item) then
			owned[item.Id] = true
		end
	end
	for slot, default in pairs(DEFAULT_STYLE) do
		equipped[slot] = c.Equipped[slot] or default
	end
	return { Owned = owned, Equipped = equipped, Prestige = prestigeOf(player) }
end

local function nearMarket(player)
	local root = getRoot(player)
	return root ~= nil and Vector3.new(root.Position.X, 0, root.Position.Z).Magnitude <= SHOP_BUY_DISTANCE
end

local function equipItem(player, item)
	cosmetics[player].Equipped[item.Slot] = item.Id
	local plot = plotOf[player]
	if plot then
		applyStyle(plot)
	end
end

-- Match rollGem's ordered secret checks and luck-weighted regular pool.
function Social.CrateOdds(player, standardTier)
	local pack = standardTier and {Rarity=standardTier,MutationMult=1,SecretMult=1} or require(ReplicatedStorage.RobuxStore).Mythic
	local extra = standardTier and eventMutationChances(standardTier) or {}
	local prof = profile[player]
	if standardTier and prof and prof.Boosts and (prof.Boosts.Clover or 0)>os.time() then extra.Lucky=.1 end
	local luck = luckFor(player)
	local mult = mutationMultFor(player) * pack.MutationMult
	local pool = REGULAR_BY_CRATE[pack.Rarity]
	local odds, mutations, weights = {}, {}, {}
	local remaining, normalRemaining, total = 1, 1, 0
	local function add(id, chance, normalChance)
		local def = GEMS[id]
		local known=prof and prof.Found and prof.Found[id]
		local label=def.Secret and not known and "???" or def.DisplayName or id
		table.insert(odds,{name=label,chance=chance,normalChance=normalChance,tier=def.Secret or def.Tier})
	end
	for _, id in ipairs(SECRETS_BY_CRATE[pack.Rarity]) do
		local base = GEMS[id].Chance * luck
		local hit = math.min(1, base * pack.SecretMult)
		local normal = math.min(1, base)
		add(id, remaining * hit, normalRemaining * normal)
		normalRemaining *= 1 - normal
		remaining *= 1 - hit
	end
	for k, id in ipairs(pool) do
		weights[k] = SNOW.TierWeight(id,Social.IndexBonus(player,pack.Rarity)) * luck ^ ((k-1)/math.max(1,#pool-1))
		total += weights[k]
	end
	for k, id in ipairs(pool) do add(id, remaining * weights[k] / total) end
	for _, m in ipairs(MUTATIONS) do
		local rate = m.Chance + (extra[m.Name] or 0)
		if rate > 0 then table.insert(mutations, {name=m.Name, chance=math.min(1,rate * mult)}) end
	end
	return {ok=true,indexBonus=Social.IndexBonus(player,pack.Rarity), gems=odds, mutations=mutations, luck=luck, mult=mult,
		bonus=SNOW.gemReward(player, RARITIES[pack.Rarity].GemReward)}
end

-- Build static viewport geometry once per requested crate. Secret models stay server-side.
do
	local cache = {}
	local models = require(script.Parent.GemModels)
	local function pieces(root)
		local parts = {}
		local function add(p)
			if not p:IsA("BasePart") or p.Transparency >= 1 then return end
			table.insert(parts,{p.ClassName,p.Size,p.CFrame,p.Color,p.Material,p.Transparency,
				p:IsA("Part") and p.Shape or false,p:FindFirstChildOfClass("SpecialMesh") ~= nil})
		end
		add(root)
		for _,p in root:GetDescendants() do add(p) end
		root:Destroy()
		return parts
	end
	local function gemPieces(id)
		local root = Instance.new("Part")
		root.Size = Vector3.one
		root.Color = GEMS[id].Color
		root.CFrame = CFrame.Angles(math.rad(45),0,math.rad(45))
		root.Material = Enum.Material.Neon
		models.Apply(root,id,1)
		return pieces(root)
	end
	-- One gem for the unbox reveal, sent only to the player who opened it
	local single = {}
	function Social.GemParts(gem)
		single[gem.Id] = single[gem.Id] or gemPieces(gem.Id)
		local list = gem.Mutation or ""
		local gold, ice = list:find("Golden",1,true), list:find("Frozen",1,true)
		if not gold and not ice then return single[gem.Id] end
		local out = {}
		for i,p in ipairs(single[gem.Id]) do
			local copy = table.clone(p)
			if gold then copy[4] = copy[4]:Lerp(Color3.fromRGB(255,215,73),.35) end
			if ice then copy[4] = copy[4]:Lerp(Color3.fromRGB(163,228,255),.35) end
			out[i] = copy
		end
		return out
	end
	function Social.IndexModels(tier)
		if type(tier) ~= "number" or not RARITIES[tier] then return nil end
		if cache[tier] then return cache[tier] end
		local data = {crate=pieces(makeCratePart(tier,nil)), gems={}}
		for i,id in ipairs(REGULAR_BY_CRATE[tier]) do
			data.gems[i] = gemPieces(id)
		end
		cache[tier] = data
		return data
	end
end

-- AvatarEditorService reports the local player's favorite result. Never accept
-- a payout amount, target player or duration from the client.
Social.FavoriteGems=50
Social.FavoriteBonus=.03
function Social.ClaimFavorite(player)
	local prof=profile[player]
	local gems=getStat(player,"Gems")
	if not prof or not saveAllowed[player] or not gems then
		return {ok=false,msg="Your save is not ready. Try again shortly."}
	end
	if prof.FavoriteRewardClaimed then return {ok=true,already=true} end
	if onCooldown("fav"..player.UserId,1) then return {ok=false,msg="Please wait a moment."} end
	local amount=SNOW.gemReward(player,Social.FavoriteGems)
	if profile[player]~=prof or not saveAllowed[player] then return {ok=false,msg="Rejoin to retry."} end
	if prof.FavoriteRewardClaimed then return {ok=true,already=true} end
	prof.FavoriteRewardClaimed=true
	gems.Value+=amount
	task.spawn(Social.SaveFavorite,player)
	return {ok=true,amount=amount}
end
-- Login rewards advance on a manual claim, once per UTC calendar date.
do
	local schedule={
		{gems=50}, {spins=2}, {crate=3}, {boost="Luck"}, {gems=150}, {crate=4},
		{crate=5,gems=250}, {gems=200}, {boost="Speed"}, {spins=5},
		{boost="RMutation"}, {gems=400}, {crate=5,spins=5}, {crate=6,gems=750,title=true},
	}
	local boostNames={Luck="Luck",Speed="Unbox Speed",RMutation="Mutation"}
	local function prize(player,r,repeatTitle)
		local parts={}
		local amount=SNOW.gemReward(player,(r.gems or 0)+(r.title and repeatTitle and 250 or 0))
		if r.crate then table.insert(parts,RARITIES[r.crate].Name.." Crate") end
		if amount>0 then table.insert(parts,amount.." Gems") end
		if r.spins then table.insert(parts,r.spins.." Spins") end
		if r.boost then table.insert(parts,boostNames[r.boost]) table.insert(parts,"1 hour") end
		if r.title and not repeatTitle then table.insert(parts,"Loyal title") end
		return {parts=parts,amount=amount,crate=r.crate,boost=r.boost,spins=r.spins}
	end
	function Social.Daily(player,claim,expected)
		local p=profile[player]
		local gems=getStat(player,"Gems")
		if not p or not gems or not saveAllowed[player] then return {ok=false} end
		local now=os.time()
		local date=math.floor(now/86400)
		local ready=(p.LoginDate or -1)<date
		local count=p.LoginCount or 0
		local index=count%#schedule+1
		local msg
		if claim and ready and expected==count then
			local r=schedule[index]
			local item=prize(player,r,titleHooks.hasTitle(player,"Loyal"))
			-- No yielding between checking the date and recording the claim.
			p.LoginDate=date
			p.LoginCount=count+1
			p.LoginPrize=item
			count+=1
			ready=false
			if item.amount>0 then gems.Value+=item.amount end
			if r.spins then p.ExtraSpins=(p.ExtraSpins or 0)+r.spins end
			if r.boost then
				p.Boosts=p.Boosts or {}
				p.Boosts[r.boost]=math.max(now,p.Boosts[r.boost] or 0)+3600
			end
			if r.crate then table.insert(p.PendingCrates,{Rarity=r.crate,LoginReward=true}) end
			if r.title then titleHooks.unlock(player,"Loyal",true) end
			msg="Day "..index.." claimed!  "..table.concat(item.parts,"  +  ")
			if r.crate then msg=msg.."  •  Queued for a workbench or stash." end
			task.spawn(Social.SaveFavorite,player)
		end
		local today=ready and index or (count-1)%#schedule+1
		local items={}
		for i,r in ipairs(schedule) do
			items[i]=prize(player,r,titleHooks.hasTitle(player,"Loyal"))
		end
		if not ready and p.LoginPrize then items[today]=p.LoginPrize end
		return {ok=true,ready=ready,day=today,count=count,items=items,msg=msg,reset=(date+1)*86400}
	end
end
shopFunction.OnServerInvoke = function(player, action, itemId, extra)
	if action=="InviteClaim" then return Social.ClaimInvite(player,itemId) end
	if action=="AnswerSale" then
		local pending=Social.PendingSales[player]
		if not pending or pending.token~=itemId then return {ok=false} end
		Social.PendingSales[player]=nil
		if extra~=true then return {ok=true} end
		if not profile[player] or os.clock()>pending.expires then return {ok=false} end
		return {ok=pending.commit()==true}
	end
	if action=="SellLimit" then
		local p=profile[player]
		if not p or not saveAllowed[player] or type(itemId)~="string" or #itemId>40 then return {ok=false} end
		local raw=itemId:match("^%s*%$?%s*(.-)%s*$")
		local value=Social.Amount(raw)
		if not value or value<0 then return {ok=false} end
		p.SellLimit=value
		return {ok=true,limit=value}
	end

	if action=="ToggleAutoOpen" then
		local p=profile[player]
		if not p or not p.AutoOpen or not saveAllowed[player] or onCooldown("autoOpen"..player.UserId,.35) then return false end
		p.AutoOpenOn=p.AutoOpenOn==false
		player:SetAttribute("AutoOpenOn",p.AutoOpenOn)
		return true
	end
	if action=="DailyInfo" or action=="DailyClaim" then
		return Social.Daily(player,action=="DailyClaim",itemId)
	end
	if action=="ClaimFavorite" then return Social.ClaimFavorite(player) end
	if action=="ClaimPlaytime" then return {ok=Social.ClaimTime(player,itemId)} end
	if action=="PlayerSettings" then
		local p=profile[player]
		if not p or not saveAllowed[player] then return {ok=false} end
		local max=luckFor(player,true)
		if type(itemId)=="number" and itemId==itemId then
			if itemId==0 or itemId>=max then p.LuckCap=nil else p.LuckCap=math.clamp(itemId,1,max) end
		end
		if type(extra)=="number" and extra==extra then
			p.MusicVolume=math.clamp(math.floor(extra),0,100)
			player:SetAttribute("MusicVolume",p.MusicVolume)
		end
		return {ok=true,maximum=max,current=luckFor(player),volume=p.MusicVolume or 25,sellLimit=p.SellLimit or Social.DefaultSellLimit,auto=p.LuckCap==nil,grave=SNOW.Grave.Active,cap=p.LuckCap}
	end
	if action == "IndexModels" then
		if not profile[player] or onCooldown("indexModels"..player.UserId, .12) then return nil end
		for tier,r in ipairs(RARITIES) do
			if r.Page and r.Page==itemId then return Social.IndexModels(tier) end
		end
		return nil
	end
	local c = cosmetics[player]
	if not c then
		return { ok = false, msg = "Still loading..." }
	end
	-- Rewards button: claim the group reward right after joining (no need to rejoin the server).
	-- Checks real, fresh membership. Likes/favourites are NOT rewarded (against Roblox's rules).
	-- Robux Store: what this player can still buy (the Starter Pack is once per player)
	if action == "MythicOdds" then
		if not profile[player] or not saveAllowed[player] then return {ok=false, msg="Still loading..."} end
		if not canBuyPaidRandom(player) then return {ok=false, msg="Unavailable for this account"} end
		return Social.CrateOdds(player)
	end
	if action == "PromptStarter" then
		local prof=profile[player]
		if not prof or not saveAllowed[player] or not plotOf[player] or prof.StarterBought
			or player:GetAttribute("StarterPending") then return {ok=false} end
		player:SetAttribute("StarterPending",true)
		local ok,opened=pcall(function()
			local pack=require(ReplicatedStorage.RobuxStore).StarterPack
			if not canBuyPaidRandom(player) or pack.ProductId<=0 or prof.StarterBought
				or profile[player]~=prof or not saveAllowed[player] then return end
			MarketplaceService:PromptProductPurchase(player,pack.ProductId)
			return true
		end)
		if not ok or not opened then player:SetAttribute("StarterPending",nil) end
		return {ok=ok and opened==true}
	end
	if action == "StoreState" then
		local prof = profile[player]
		if not prof or not saveAllowed[player] then return {ok=false} end
		return { ok = true, starterBought = prof.StarterBought == true, starterAllowed = canBuyPaidRandom(player), prestige = prestigeOf(player) }
	end
	if action == "GroupInfo" then
		return { ok = true, groupId = GROUP_ID,
			favoriteClaimed=profile[player] and profile[player].FavoriteRewardClaimed==true,
			favoriteGems=SNOW.gemReward(player,Social.FavoriteGems),
			claimed = profile[player] and profile[player].GroupRewardClaimed == true,
			gems = SNOW.gemReward(player, GROUP_REWARD_CASH), bonus = math.floor(GROUP_UNBOX_BONUS * 100 + 0.5) }
	end
	if action == "ClaimGroup" then
		local prof = profile[player]
		if GROUP_ID == 0 or not prof or not saveAllowed[player] then return { ok = false, msg = "Group rewards unavailable" } end
		if not onCooldown("groupclaim" .. player.UserId, 5) then
			local ok, groups = pcall(function() return game:GetService("GroupService"):GetGroupsAsync(player.UserId) end)
			local inGroup = false
			if ok and groups then
				for _, g in ipairs(groups) do if g.Id == GROUP_ID then inGroup = true end end
			end
			if not inGroup then return { ok = false, retry=true, msg = "Membership not confirmed yet. Join the group and try Claim again." } end
			if profile[player]~=prof then return {ok=false} end
			return Social.GroupReward(player)
		end
		return { ok = false, retry=true, msg = "One moment..." }
	end
	if action == "GetState" then
		return { ok = true, state = shopState(player) }
	end
	if action == "SkipStarter" then
		c.Picked = true
		return { ok = true }
	end

	if action == "Redeem" then
		if type(itemId) ~= "string" or #itemId > 40 then
			return { ok = false, msg = "Type a code first" }
		end
		local code = string.upper((itemId:gsub("%s", "")))
		local reward = CODES[code]
		if not reward or not reward.Active then
			return { ok = false, msg = "That code doesn't exist" }
		end
		if not saveAllowed[player] then
			return { ok = false, msg = "Your data didn't load. Rejoin and try again" }
		end
		c.Redeemed = c.Redeemed or {}
		if c.Redeemed[code] then
			return { ok = false, msg = "You already used that code" }
		end
		if code=="XMAS2026" then return SNOW.Xmas.redeem(player) end
		c.Redeemed[code] = true
		local got = {}
		if reward.Cash then
			getStat(player, "Cash").Value += reward.Cash
			table.insert(got, "$" .. formatNumber(reward.Cash) .. " Cash")
		end
		if reward.Gems then
			getStat(player, "Gems").Value += SNOW.gemReward(player, reward.Gems)
			table.insert(got, formatNumber(SNOW.gemReward(player, reward.Gems)) .. " Gems")
		end
		if reward.Spins then
			local prof = profile[player]
			if prof then
				prof.ExtraSpins = (prof.ExtraSpins or 0) + reward.Spins
			end
			table.insert(got, reward.Spins .. (reward.Spins == 1 and " spin" or " spins") .. " on the Daily Spin wheel")
		end
		return { ok = true, msg = "Code redeemed! +" .. table.concat(got, ", +") }
	end

	if action=="FinishSpin" then
		local prof=profile[player]
		if not prof or type(itemId)~="string" or (prof.WaitingSpin and os.time()<prof.WaitingSpin.Ready) then return {ok=false} end
		local msg=SNOW.FinishSpin(player,itemId)
		return {ok=msg~=nil,msg=msg,info=spinInfo(player)}
	end
	if action == "Spin" then
		if profile[player] and profile[player].WaitingSpin then return {ok=false,msg="Finish your current spin first"} end
		local prof = profile[player]
		if not prof or not saveAllowed[player] then
			return { ok = false, msg = "Your data didn't load. Rejoin and try again" }
		end
		if not nearSpinWheel(player) then
			return { ok = false, msg = "Go to the Daily Spin wheel in the plaza" }
		end
		local left = spinTimeLeft(player)
		if left > 0 then
			-- No free spin yet: use an extra spin if they have one
			if (prof.ExtraSpins or 0) > 0 then
				prof.ExtraSpins -= 1
			else
				return { ok = false, msg = "Next free spin in " .. formatDuration(left), info = spinInfo(player) }
			end
		else
			prof.LastSpin = os.time()
		end
		local index = rollSpin()
		local token=game:GetService("HttpService"):GenerateGUID(false)
		prof.WaitingSpin={Index=index,Token=token,Ready=os.time()+4}
		task.delay(12,function()
			if player.Parent and profile[player]==prof and prof.WaitingSpin and prof.WaitingSpin.Token==token then
				local msg=SNOW.FinishSpin(player,token)
				if msg then notify(player,msg) end
			end
		end)
		questProgress(player, "Spin")
		return {ok=true,index=index,token=token,info=spinInfo(player)}
	end

	if action == "Gift" then
		local pass = type(itemId) == "string" and PASS_BY_KEY[itemId]
		if not pass or (pass.GiftProductId or 0) == 0 then
			return { ok = false, msg = "This can't be gifted yet" }
		end
		local target = type(extra) == "number" and Players:GetPlayerByUserId(extra)
		if not target or target == player then
			return { ok = false, msg = "Pick another player in this server" }
		end
		local alreadyHas = (itemId == "VIP" and isVip(target)) or (itemId ~= "VIP" and ownsPass(target, itemId))
		if alreadyHas then
			return { ok = false, msg = target.Name .. " already has " .. pass.Name }
		end
		return Social.PromptPassGift(player, itemId, pass, target)
	end

	if action == "PrestigeInfo" then
		return { ok = true, info = prestigeInfo(player) }
	end

	if action == "Quests" then
		local daily, weekly = ensureQuests(player)
		local function describe(quests, pool)
			local list = {}
			for _, q in ipairs(quests and quests.List or {}) do
				local def = pool[q.Pool]
				if def then
					table.insert(list, { Text = QUEST_POOL.describe(def, q), Progress = q.Progress, Goal = q.Goal or def.Goal, Reward = SNOW.gemReward(player, def.Reward), Done = q.Done })
				end
			end
			return list
		end
		local prof = profile[player]
		return {
			ok = true, streak = prof and prof.Streak or 0,
			quests = describe(daily, QUEST_POOL), weekly = describe(weekly, QUEST_POOL.Weekly),
			dailyReset = daily and (daily.Day + 1) * 86400,
			weeklyReset = weekly and (weekly.Day + 7) * 86400,
		}
	end

	if action == "Collection" then
		local prof = profile[player]
		-- Gems already on your stands count as found (covers gems from before the index tracked them)
		local myPlot = plotOf[player]
		if prof and myPlot and myPlot.StandGems then
			for _, gem in pairs(myPlot.StandGems) do
				if gem and gem.Id and GEMS[gem.Id] then
					prof.Found = prof.Found or {}
					prof.Found[gem.Id] = true
				end
			end
		end
		if not prof then return {ok=false} end
		local found, secrets, rewards, claimed, bonuses = {}, {}, {}, {}, {}
		local chances={}
		local known = prof.Found or {}
		for tier, crate in ipairs(RARITIES) do
			if crate.Golden then continue end
			local page=crate.Page
			found[page], secrets[page] = {}, {}
			bonuses[page]=Social.IndexBonus(player,tier)
			local snapshot=Social.CrateOdds(player,tier)
			local rates={items={},secrets={}}
			for j,v in ipairs(snapshot.gems) do
				table.insert(j<=#SECRETS_BY_CRATE[tier] and rates.secrets or rates.items,v.chance)
			end
			chances[page]=rates
			for i,id in ipairs(REGULAR_BY_CRATE[tier]) do
				found[page][i] = known[id] == true
			end
			for i,id in ipairs(SECRETS_BY_CRATE[tier]) do
				secrets[page][i] = known[id] and (GEMS[id].DisplayName or id) or false
			end
			rewards[page] = SNOW.gemReward(player, crate.GemReward * COLLECTION_REWARD_MULT)
			claimed[page] = (prof.CollectionClaimed or {})[tostring(tier)] == true
		end
		return {ok=true,odds=chances,luck=luckFor(player), found=found, secrets=secrets, rewards=rewards, claimed=claimed, bonuses=bonuses}
	end

	-- BACKPACK: list, sell, place on a stand
	if action == "Backpack" or action == "BackpackSell" or action == "BackpackSellAll" or action == "BackpackPlace" or action == "BackpackFav" then
		local prof = profile[player]
		if not prof then return { ok = false } end
		prof.Backpack = prof.Backpack or {}
		local bag = prof.Backpack
		local message
		local function sellValue(gem)
			return Social.SellPrice(player,gem)
		end
		if action == "BackpackSell" then
			local k = tonumber(itemId)
			local gem = k and bag[k]
			if gem and gem.Fav then
				message = "That gem is favorited"
			elseif gem and GEMS[gem.Id] then
				if gem.Uid~=extra or not extra then return {ok=false} end
				local function commit()
					if profile[player]~=prof or prof.Backpack~=bag or bag[k]~=gem then return false end
					Social.RecordSale(player,gem)
					getStat(player, "Cash").Value += sellValue(gem)
					table.remove(bag, k)
					questProgress(player, "Sell")
					message = "Sold " .. gemName(gem) .. " for $" .. formatNumber(sellValue(gem))
					return true
				end
				local prompt=Social.CheckSale(player,gem,sellValue(gem),commit)
				if prompt then return prompt end
				commit()
			end
		elseif action == "BackpackSellAll" then
			-- favorited gems are kept
			local total, sold, keep = 0, 0, {}
			for _, gem in ipairs(bag) do
				if gem.Fav then
					table.insert(keep, gem)
				elseif GEMS[gem.Id] then
					Social.RecordSale(player,gem)
					total += sellValue(gem)
					sold += 1
				end
			end
			if sold > 0 then
				getStat(player, "Cash").Value += total
				message = "Sold " .. sold .. " gems for $" .. formatNumber(total) .. (#keep > 0 and (" (kept " .. #keep .. " favorited)") or "")
				prof.Backpack = keep
				bag = prof.Backpack
			end
		elseif action == "BackpackFav" then
			local k = tonumber(itemId)
			local gem = k and bag[k]
			if gem then
				gem.Fav = (not gem.Fav) or nil
				message = gem.Fav and (gemName(gem) .. " favorited") or (gemName(gem) .. " unfavorited")
			end
		elseif action == "BackpackPlace" then
			local k = tonumber(itemId)
			local gem = k and bag[k]
			local plot = plotOf[player]
			local slot = plot and firstFreeStand(plot)
			if gem and slot then
				table.remove(bag, k)
				plot.StandGems[slot] = gem
				Social.TryGroupOffer(player,true)
				showStandGem(plot, slot)
				refreshSign(plot)
				message = gemName(gem) .. " placed on stand #" .. slot
			elseif gem then
				message = "No free stand. Sell or put away a gem first"
			end
		end
		local list = {}
		for k, gem in ipairs(bag) do
			local def = GEMS[gem.Id]
			if def then
				gem.Uid=gem.Uid or game:GetService("HttpService"):GenerateGUID(false)
				table.insert(list, { Index = k, Uid=gem.Uid, Tier = def.Tier, Name = def.DisplayName or gem.Id, Mutation = gem.Mutation, Fav = gem.Fav == true,
					Income = gemIncome(gem,prestigeOf(player)), RunOnly=gem.RunOnly, Sell = sellValue(gem), Color = def.Color:ToHex(), Secret = def.Secret })
			end
		end
		return { ok = true, list = list, max = BACKPACK_MAX, message = message }
	end

	if action == "Stats" then
		return Social.StatsFor(player)
	end

	-- Gift the gem you're holding to another player (goes to their backpack)
	if action == "GiftHeldGem" then
		local prof = profile[player]
		-- itemId = { Target = userId, Uid = the gem picked when the Gift list was opened }.
		-- The gem in hand must still be that exact gem, so switching items can never gift the wrong one.
		if type(itemId) ~= "table" then return { ok = false } end
		local target = type(itemId.Target) == "number" and Players:GetPlayerByUserId(itemId.Target)
		local held = player.Character and player.Character:FindFirstChildOfClass("Tool")
		local uid = held and held:GetAttribute("GemUid")
		if not prof or not uid or not target or target == player or not profile[target] then return { ok = false } end
		if uid ~= itemId.Uid then
			shopEvent:FireClient(player, "Notify", "Hold the gem you want to gift")
			return { ok = false }
		end
		if held:GetAttribute("Fav") then
			shopEvent:FireClient(player, "Notify", "That gem is favorited. Unfavorite it to gift it")
			return { ok = false }
		end
		-- you have to be standing next to them
		local myRoot, theirRoot = getRoot(player), getRoot(target)
		if not myRoot or not theirRoot or (myRoot.Position - theirRoot.Position).Magnitude > 15 then
			shopEvent:FireClient(player, "Notify", "Walk up to " .. target.DisplayName .. " to gift")
			return { ok = false }
		end
		if not backpackRoom(target) then
			shopEvent:FireClient(player, "Notify", target.DisplayName .. "'s backpack is full")
			return { ok = false }
		end
		if onCooldown("gift" .. player.UserId, 2) then return { ok = false } end
		for k, gem in ipairs(prof.Backpack or {}) do
			if gem.Id~="Prestigium" and gem.Uid == uid and GEMS[gem.Id] and gem.Id == held:GetAttribute("GemId") then
				table.remove(prof.Backpack, k)
				held:Destroy()
				local tp = profile[target]
				tp.Backpack = tp.Backpack or {}
				table.insert(tp.Backpack, { Id = gem.Id, RunOnly=gem.RunOnly, Mutation = gem.Mutation }) -- new Uid on their side
				local nice=SNOW.Xmas.niceList(player,GEMS[gem.Id],target)
				local sent="You gifted " .. gemName(gem) .. " to " .. target.DisplayName .. "!"
				shopEvent:FireClient(player, "Notify", nice and "You are on the nice list! +1 Christmas Present" or sent)
				shopEvent:FireClient(target, "Notify", player.DisplayName .. " gifted you " .. gemName(gem) .. "! (in your backpack)")
				return { ok = true }
			end
		end
		return { ok = false }
	end

	if action == "BuyGear" then
		local result = SNOW.BuyGear(player, itemId)
		result.list = SNOW.GearList(player)
		return result
	end

	-- Favorite / unfavorite the gem you're holding (star button above the hotbar)
	if action == "ToggleFavorite" then
		local prof = profile[player]
		local held = player.Character and player.Character:FindFirstChildOfClass("Tool")
		local uid = held and held:GetAttribute("GemUid")
		if not prof or not uid or uid ~= itemId then return { ok = false } end
		for _, gem in ipairs(prof.Backpack or {}) do
			if gem.Uid == uid and gem.Id == held:GetAttribute("GemId") then
				gem.Fav = (not gem.Fav) or nil
				held:SetAttribute("Fav", gem.Fav == true)
				held.Name = (gem.Fav and "★ " or "") .. gemName(gem)
				return { ok = true, fav = gem.Fav == true }
			end
		end
		return { ok = false }
	end

	-- Sell the gem you're holding (Sell button on screen)
	if action == "SellHeldGem" then
		local prof = profile[player]
		local held = player.Character and player.Character:FindFirstChildOfClass("Tool")
		local uid = held and held:GetAttribute("GemUid")
		if not prof or not uid or uid ~= itemId then return { ok = false } end -- itemId = the gem the Sell button showed
		for k, gem in ipairs(prof.Backpack or {}) do
			if gem.Uid == uid and gem.Fav then
				return { ok = false, message = "Favorited" }
			end
			if gem.Uid == uid and GEMS[gem.Id] and gem.Id == held:GetAttribute("GemId") then
				local value = Social.SellPrice(player,gem)
				local function commit()
					if profile[player]~=prof or prof.Backpack[k]~=gem or not player.Character or held.Parent~=player.Character then return false end
					Social.RecordSale(player,gem)
					table.remove(prof.Backpack, k)
					held:Destroy()
					getStat(player, "Cash").Value += value
					questProgress(player, "Sell")
					return true
				end
				local prompt=Social.CheckSale(player,gem,value,commit)
				if prompt then return prompt end
				commit()
				return { ok = true, message = "Sold " .. gemName(gem) .. " for $" .. formatNumber(value) }
			end
		end
		return { ok = false }
	end

	if action == "Achievements" then
		return titleHooks.achievementList and titleHooks.achievementList(player) or { ok = false }
	end

	if action == "CashShop" then
		return CashShop.info(player)
	end
	if action == "BuyStockCrate" then
		return CashShop.buyCrate(player, tonumber(itemId))
	end
	if action == "StockCrateOdds" then return CashShop.buyCrateRobux(player, tonumber(itemId), true) end
	if action == "BuyStockCrateRobux" then
		return CashShop.buyCrateRobux(player, tonumber(itemId))
	end
	if action == "BuyBoost" then
		return CashShop.buyBoost(player, itemId)
	end
	if action == "BuyGems" then
		return CashShop.buyGems(player, tonumber(itemId))
	end
	if action == "SummonEvent" then
		return CashShop.summon(player, itemId)
	end

	-- "Friends can enter": your Roblox friends walk through your locked door
	if action == "FriendsDoor" then
		local prof = profile[player]
		if not prof then return { ok = false } end
		if itemId == "Toggle" then
			prof.FriendsDoor = not prof.FriendsDoor
			task.spawn(Social.RefreshDoors)
		end
		return { ok = true, on = prof.FriendsDoor == true }
	end

	if action == "Titles" then
		local prof = profile[player]
		local list = {}
		for _, t in ipairs(titleHooks.TITLES) do
			local owned = titleHooks.hasTitle(player, t.Id)
			if owned or not t.Secret then
				table.insert(list, { Id = t.Id, Text = t.Text, Style = t.Style, Color = t.Color, How = t.How, Owned = owned, Price = t.Price, Event=t.Event })
			end
		end
		return { ok = true, titles = list, equipped = prof and prof.EquippedTitle, playtime = prof and prof.Playtime or 0 }
	end

	if action == "BuyTitle" then
		local title
		for _, t in ipairs(titleHooks.TITLES) do
			if t.Id == itemId then title = t end
		end
		if not title or not title.Price then return { ok = false } end
		if titleHooks.hasTitle(player, title.Id) then return { ok = false, message = "You already own it" } end
		local cash = getStat(player, "Cash")
		if not cash or cash.Value < title.Price then return { ok = false, message = "Not enough Cash" } end
		cash.Value -= title.Price
		titleHooks.unlock(player, title.Id)
		titleHooks.equipTitle(player, title.Id)
		return { ok = true }
	end

	if action == "EquipTitle" then
		if itemId == nil or itemId == "" then
			titleHooks.equipTitle(player, nil)
			return { ok = true }
		end
		if typeof(itemId) ~= "string" or not titleHooks.hasTitle(player, itemId) then
			return { ok = false, message = "You don't have that title yet" }
		end
		titleHooks.equipTitle(player, itemId)
		return { ok = true }
	end

	if action == "Prestige" then
		local prof = profile[player]
		if not prof or not saveAllowed[player] then
			return { ok = false, msg = "Your data didn't load. Rejoin and try again" }
		end
		local plot = plotOf[player]
		if not plot then
			return { ok = false, msg = "Claim a base first" }
		end
		local cost = prestigeCost(prestigeOf(player))
		local cash = getStat(player, "Cash")
		if not cash or cash.Value + math.floor(plot.Stored) < cost then
			return { ok = false, msg = "You need $" .. formatNumber(cost) .. " to prestige" }
		end
		local requirements, allMet = prestigeRequirements(player)
		if not allMet then
			local missing = {}
			for _, r in ipairs(requirements) do
				if not r.Have then
					table.insert(missing, r.Name)
				end
			end
			return { ok = false, msg = "You need these (on a stand or in your backpack): " .. table.concat(missing, ", ") }
		end
		doPrestige(player, plot)
		return {
			ok = true,
			msg = "Prestige " .. prof.Prestige .. "! Starting cash $" .. formatNumber(Social.PrestigeCash(prof.Prestige)) .. ", income x" .. prestigeMult(prof.Prestige) .. " and you got " .. SNOW.gemReward(player, PRESTIGE_GEM_REWARD * prof.Prestige) .. " Gems",
			info = prestigeInfo(player),
		}
	end

	if action == "BuyRespin" then
		if RESPIN_PRODUCT_ID == 0 or not canBuyPaidRandom(player) then
			return { ok = false, msg = "Re-spins aren't available" }
		end
		MarketplaceService:PromptProductPurchase(player, RESPIN_PRODUCT_ID)
		return { ok = true }
	end

	local item = type(itemId) == "string" and SHOP_BY_ID[itemId]
	if not item then
		return { ok = false, msg = "Unknown item" }
	end

	if action == "PickStarter" then
		if not item.Starter then
			return { ok = false, msg = "Not a starter color" }
		end
		equipItem(player, item)
		c.Picked = true
		return { ok = true, state = shopState(player) }
	end

	if action == "Equip" then
		if not ownsItem(player, item) then
			return { ok = false, msg = "You don't own that yet" }
		end
		equipItem(player, item)
		if item.Slot == "WallColor" then
			c.Picked = true
		end
		return { ok = true, state = shopState(player), msg = item.Name .. " equipped" }
	end

	if action == "Buy" then
		if ownsItem(player, item) then
			equipItem(player, item)
			return { ok = true, state = shopState(player), msg = item.Name .. " equipped" }
		end
		if item.RewardOnly then return {ok=false,msg="Complete the Christmas collection to unlock this."} end
		if item.Collector then return {ok=false,msg="Only available from The Collector"} end
		if item.Prestige and prestigeOf(player) < item.Prestige then
			return { ok = false, msg = "Unlocks at Prestige " .. item.Prestige }
		end
		if item.Event then
			local running = (item.Event == "Blood Moon" and bloodMoonActive) or (item.Event == "Snowstorm" and SNOW.Active)
				or (item.Event == "High Noon" and SNOW.HN.Active) or (item.Event == "Graveyard" and SNOW.Grave.Active) or (item.Event == "Rain" and SNOW.Rain.Active)
			if not running then
				return { ok = false, msg = "Only sold during the " .. item.Event .. "!" }
			end
		end
		if not nearMarket(player) then
			return { ok = false, msg = "Visit a market stall in the plaza to buy" }
		end
		local currency = item.Currency or "Cash"
		local stat = getStat(player, currency)
		if not stat or stat.Value < item.Price then
			return { ok = false, msg = "Not enough " .. currency }
		end
		stat.Value -= item.Price
		c.Owned[item.Id] = true
		equipItem(player, item)
		if item.Slot == "WallColor" then
			c.Picked = true
		end
		return { ok = true, state = shopState(player), msg = "Bought " .. item.Name .. "!" }
	end

	return { ok = false, msg = "Unknown action" }
end

------------------------------------------------------------------
-- SAVING
------------------------------------------------------------------
local store = DataStoreService:GetDataStore(DATASTORE_NAME)

local function keyFor(player)
	return "User_" .. player.UserId
end

-- Admin wipe: resets a save but KEEPS everything bought with Robux. (Real gamepasses are
-- never in the save: Roblox is asked who owns them, so they can't be wiped anyway.)
SNOW.WipeSave = function(key,spent)
	return pcall(function()
		store:UpdateAsync(key, function(old)
			old = old or {}
			local p, plot = old.Profile or {}, old.Plot or {}
			local up = plot.Upgrades or {}
			return {
				GemStealCredits = old.GemStealCredits, CrateStealCredits = old.CrateStealCredits, -- Instant Steal credits
				Profile = {
					ResetVersion=(p.ResetVersion or 0)+1,
				AdminGiftSeq = p.AdminGiftSeq,
					StoreMythics=p.StoreMythics,StoreMythicReceipts=p.StoreMythicReceipts,StoreMythicRevision=p.StoreMythicRevision,
				InstantTiers = p.InstantTiers,
					FavoriteRewardClaimed=p.FavoriteRewardClaimed,
					XmasNiceList2026=p.XmasNiceList2026,
					InviteTier=p.InviteTier,
					OnboardingSeen=p.OnboardingSeen, OnboardingStep=p.OnboardingStep,
					Titles=p.InviteTier==10 and {Trendsetter=true} or nil,
					AdminPasses = p.AdminPasses,
					GiftedPasses = p.GiftedPasses,             -- passes gifted by players or given by an admin (/pass)
					GiftTargets = p.GiftTargets, GiftRevision = p.GiftRevision,
					VipFromSpin = p.VipFromSpin,               -- VIP won on the Daily Spin
					StashRobux = p.StashRobux,                 -- Robux stash pallet
					PermanentGear = p.PermanentGear,           -- Starter Pack's Fusion Coil
					StarterBought = p.StarterBought,           -- so it isn't offered again
					GemPackReceipts = p.GemPackReceipts,
					StoreReceipts = p.StoreReceipts,
					DonationReceipts = p.DonationReceipts,
					ProductRobux = p.ProductRobux,
					RobuxSpent = math.max(p.RobuxSpent or 0,spent or 0),                 -- Top Donators board
					InstantUnboxCredits = p.InstantUnboxCredits,
					ExtraSpins = p.ExtraSpins,
				},
				Plot = { Upgrades = { Workbench2Paid = up.Workbench2Paid, FastUnboxPlus = up.FastUnboxPlus } }, -- Robux upgrades
			}
		end)
	end)
end

local function retry(fn)
	local ok, result
	for attempt = 1, 3 do
		ok, result = pcall(fn)
		if ok then
			return true, result
		end
		warn("[GemTycoon] DataStore error (attempt " .. attempt .. "): " .. tostring(result))
		task.wait(attempt)
	end
	return false, result
end

local function serializePlot(plot)
	local standGems, benches, upgrades = {}, {}, {}
	for slot = 1, #plot.StandParts do
		local gem = plot.StandGems[slot]
		if gem then
			table.insert(standGems, { Slot = slot, Id = gem.Id, RunOnly=gem.RunOnly, Mutation = gem.Mutation })
		end
	end
	for slot = 1, #plot.BenchParts do
		local bench = plot.Benches[slot]
		if bench and not bench.StoreTicket then
			table.insert(benches, { Slot = slot, Rarity = bench.Rarity, EndsAt = bench.EndsAt, RewardPaid=bench.RewardPaid, Duration=bench.Duration })
		end
	end
	for key, value in pairs(plot.Upgrades) do
		upgrades[key] = value
	end
	return { Stands = plot.Stands, Upgrades = upgrades, StandGems = standGems, Benches = benches }
end

-- Gives a player the first free base and puts them at its door
local function autoClaim(player)
	if plotOf[player] or not player.Parent then return end
	for _, plot in ipairs(plots) do
		if not plot.Owner and plot.Claim(player) then
			local root = getRoot(player)
			if root then
				root.CFrame = plot.SpawnCFrame
			end
			-- Offline earnings: part of your income for the time you were away
			local prof = profile[player]
			local away = (prof and prof.LastSeen) and (os.time() - prof.LastSeen) or 0
			if away > 60 then
				local seconds = math.min(away, (isVip(player) and 10 or OFFLINE_MAX_HOURS) * 3600) -- VIP: 10 hours
				local earned = math.floor(plotIncome(plot,false,true) * seconds * OFFLINE_RATE)
				if earned > 0 then
					plot.Stored += earned
					refreshSign(plot)
					-- The pad and the saved wallet now share the same accounting.
					prof.TotalEarned = (prof.TotalEarned or 0) + earned
					task.delay(4, function()
						notify(player, "While you were away your base earned $" .. formatNumber(earned) .. ". Collect it on the yellow pad!")
					end)
				end
			end
			return
		end
	end
end

local function loadPlayer(player)
	local ok, data = retry(function()
		return store:GetAsync(keyFor(player))
	end)
	if not player.Parent then return end

	if ok then
		local newPlayer=data==nil
		data = data or {}
		SNOW.CleanSavedGems(data)
		-- Resolve 2x Gems before login rewards and plot activity can start.
		local double = PASS_BY_KEY.DoubleGems
		local gifts = data.Profile and data.Profile.GiftedPasses
		if double.Id ~= 0 and not (gifts and gifts.DoubleGems) then
			local checked, hasPass = retry(function()
				return MarketplaceService:UserOwnsGamePassAsync(player.UserId, double.Id)
			end)
			if not player.Parent then return end
			if checked then
				passOwned[player] = passOwned[player] or {}
				passOwned[player].DoubleGems = passOwned[player].DoubleGems or hasPass
			end
		end
		getStat(player, "Cash").Value = data.Cash or 0
		getStat(player, "Gems").Value = data.Gems or 0
		player:SetAttribute("GemStealCredits", data.GemStealCredits or 0)
		player:SetAttribute("CrateStealCredits", data.CrateStealCredits or 0)
		savedPlot[player] = data.Plot
		local savedCosmetics = data.Cosmetics or {}
		cosmetics[player] = {
			Owned = savedCosmetics.Owned or {},
			Equipped = savedCosmetics.Equipped or {},
			Picked = savedCosmetics.Picked == true,
			StarterOffered = savedCosmetics.StarterOffered == true or data.Profile ~= nil,
			Redeemed = savedCosmetics.Redeemed or {},
		}
		local savedProfile = data.Profile or {}
		player:SetAttribute("MusicVolume",savedProfile.MusicVolume or 25)
		if savedProfile.ReelBackpack then
			savedProfile.Backpack=savedProfile.Backpack or {}
			for _,g in ipairs(savedProfile.ReelBackpack) do table.insert(savedProfile.Backpack,g) end
			savedProfile.ReelBackpack=nil
		end
		profile[player] = {
			CoinIdsV2 = true,
			LastSpin = savedProfile.LastSpin or 0,
			VipFromSpin = savedProfile.VipFromSpin == true,
			VipGemGiven = savedProfile.VipGemGiven == true,
			GroupRewardClaimed = savedProfile.GroupRewardClaimed == true,
			PendingGems = savedProfile.PendingGems or {},
			PendingCrates = savedProfile.PendingCrates or {},
			ExtraSpins = savedProfile.ExtraSpins or 0,
			GiftedPasses = savedProfile.GiftedPasses or {},
			AdminPasses = savedProfile.AdminPasses or {},
			Prestige = savedProfile.Prestige or 0,
			Found = savedProfile.Found or {},
			CollectionClaimed = savedProfile.CollectionClaimed or {},
			Quests = savedProfile.Quests,
			WeeklyQuests = savedProfile.WeeklyQuests,
			Streak = savedProfile.Streak or 0,
			LastLoginDay = savedProfile.LastLoginDay,
			LastSeen = savedProfile.LastSeen,
			Steals = savedProfile.Steals or 0,
			TotalEarned = savedProfile.TotalEarned or 0,
			TutorialDone = savedProfile.TutorialDone == true,
			InstantUnboxCredits = savedProfile.InstantUnboxCredits or 0,
			Titles = savedProfile.Titles or {},
			EquippedTitle = savedProfile.EquippedTitle,
			Playtime = savedProfile.Playtime or 0,
			Boosts = savedProfile.Boosts or {},
			LastObby = savedProfile.LastObby or 0,
			ObbyStreak = savedProfile.ObbyStreak or 0,
			Likes = savedProfile.Likes or 0,
			LikedDay = savedProfile.LikedDay or {},
			FriendsDoor = savedProfile.FriendsDoor == true,
			Stash = savedProfile.Stash or { 0, 0 },
			StashGems = savedProfile.StashGems == true,
			StashRobux = savedProfile.StashRobux == true,
			Unboxed = savedProfile.Unboxed or 0,
			ObbyTotal = savedProfile.ObbyTotal or 0,
			BestMutations = savedProfile.BestMutations or 0,
			MutationsFound = savedProfile.MutationsFound or {},
			Achievements = savedProfile.Achievements or {},
			Backpack = savedProfile.Backpack or {},
			DonationReceipts = savedProfile.DonationReceipts or {},
			RobuxSpent = savedProfile.RobuxSpent or 0,
			ProductRobux = savedProfile.ProductRobux or 0,
		}
		-- Keep every other saved field too (PlaytimeRewards, PeakCash, ...), so new stats can't
		-- silently reset on rejoin. (Missing this let playtime rewards be claimed again every rejoin.)
		for key, value in pairs(savedProfile) do
			if profile[player][key] == nil then
				profile[player][key] = value
			end
		end
		for _,gem in ipairs(profile[player].Backpack or {}) do Social.RecordGem(profile[player],gem) end
		-- Gear is cheap now, so coils / cloak / Midas Hand are bought again each visit.
		-- PermanentGear (e.g. the Starter Pack's Fusion Coil) is kept. Traps and Totems stay.
		do
			local p = profile[player]
			if p.StarterBought or (p.PermanentGear and p.PermanentGear.FusionCoil) then
				p.StarterBought=true
				p.PermanentGear=p.PermanentGear or {}
				p.PermanentGear.FusionCoil=true
				p.Gear=p.Gear or {}
				p.Gear.FusionCoil=true
				player:SetAttribute("StarterOwned",true)
			end
			if p.Gear then
				for _, id in ipairs({ "GravityCoil", "SpeedCoil", "Cloak", "FusionCoil", "MidasHand" }) do
					if not (p.PermanentGear and p.PermanentGear[id]) then p.Gear[id] = nil end
				end
			end
		end
		getStat(player, "Prestige").Value = profile[player].Prestige
		player:SetAttribute("TutorialDone", profile[player].TutorialDone)
		task.delay(6, function()
			if player.Parent then
				dailyLogin(player)
			end
		end)
		if newPlayer then profile[player].GroupOfferStage="waiting" end
		player:SetAttribute("Catalysts",profile[player].Catalysts or 0)
		player:SetAttribute("InstantUnboxCredits",profile[player].InstantUnboxCredits or 0)
		saveAllowed[player] = true
		task.spawn(checkPerks, player)
		Social.BeginOnboarding(player,newPlayer)
		task.defer(Social.ReadInvites,player)
		-- Stand and offline earnings are counted at accrual. Other wallet gains
		-- (selling, rewards and purchases) still count when the wallet changes.
		-- Connect after loading so restoring the save never counts as new income.
		do
			local cashStat = getStat(player, "Cash")
			local last = cashStat.Value
			cashStat.Changed:Connect(function(value)
				local prof = profile[player]
				if prof and value > last then
					local gain = value - last
					local exempt=math.min(gain,Social.ExemptCash[player] or 0)
					Social.ExemptCash[player]=(Social.ExemptCash[player] or 0)-exempt
					gain-=exempt
					local plot = plotOf[player]
					if plot and plot.PadTransfer > 0 then
						local counted = math.min(gain, plot.PadTransfer)
						plot.PadTransfer -= counted
						gain -= counted
					end
					prof.TotalEarned = (prof.TotalEarned or 0) + gain
				end
				last = value
			end)
		end
		task.delay(3, function()
			if player.Parent and titleHooks.check then
				titleHooks.check(player)
			end
		end)
		if profile[player].WaitingSpin then
			profile[player].WaitingSpin.Granting=nil
			local msg=SNOW.FinishSpin(player,profile[player].WaitingSpin.Token)
			if msg then task.delay(4,function() if player.Parent then notify(player,msg) end end) end
		end
		Social.MailSaved[player]=profile[player].AdminGiftSeq or 0
		task.defer(Social.Mail.read,player)
		print("[GemTycoon] Loaded " .. player.Name .. ": $" .. formatNumber(data.Cash or 0) .. ", " .. formatNumber(data.Gems or 0) .. " gems")
	else
		warn("[GemTycoon] Could not load " .. player.Name .. "'s data. Progress will NOT be saved this session.")
	end
	dataLoaded[player] = true
	autoClaim(player)
end

-- Preserve donations committed by another save or server while a player was leaving.
function SNOW.mergeDonations(prof, receipts)
	prof.DonationReceipts = prof.DonationReceipts or {}
	for id, amount in pairs(receipts or {}) do
		if not prof.DonationReceipts[id] then
			prof.DonationReceipts[id] = amount
			prof.RobuxSpent = (prof.RobuxSpent or 0) + amount
			prof.ProductRobux = (prof.ProductRobux or 0) + amount
		end
	end
end

local function savePlayer(player, leaving)
	if not saveAllowed[player] then return end
	local cash = getStat(player, "Cash")
	local gems = getStat(player, "Gems")
	if not cash or not gems then return end

	local plot = plotOf[player]
	if profile[player] then
		profile[player].LastSeen = os.time() -- for offline earnings next time
	end
	local data = {
		Cash = cash.Value + math.floor(plot and plot.Stored or 0),
		Gems = gems.Value,
		GemStealCredits = player:GetAttribute("GemStealCredits") or 0,
		CrateStealCredits = player:GetAttribute("CrateStealCredits") or 0,
		Cosmetics = cosmetics[player],
		Profile = table.clone(profile[player]),
		Plot = plot and serializePlot(plot) or savedPlot[player],
	}
	data.Profile.PendingCrates=table.clone(data.Profile.PendingCrates or {})
	data.Profile.InstantTiers=table.clone(data.Profile.InstantTiers or {})
	data.Profile.GiftedPasses=table.clone(data.Profile.GiftedPasses or {})
	data.Profile.GiftTargets=table.clone(data.Profile.GiftTargets or {})
	data.Profile.GemPackReceipts=table.clone(data.Profile.GemPackReceipts or {})
	data.Profile.StoreReceipts=table.clone(data.Profile.StoreReceipts or {})
	if data.Profile.Boosts then data.Profile.Boosts=table.clone(data.Profile.Boosts) end
	data.Profile.AdReceipts=table.clone(data.Profile.AdReceipts or {})
	-- Physical Store slots are rebuilt from the queue. Never save a second copy.
	data.Profile.StoreMythics=table.clone(data.Profile.StoreMythics or {})
	data.Profile.StoreMythicReceipts=table.clone(data.Profile.StoreMythicReceipts or {})
	data.Profile.Stash=table.clone(data.Profile.Stash or {})
	data.Profile.StashPaid=table.clone(data.Profile.StashPaid or {})
	if plot then
		for k in pairs(plot.StoreStash or {}) do
			data.Profile.Stash[k]=0
			data.Profile.StashPaid[tostring(k)]=nil
		end
	end
	local userId = player.UserId

	local ok, written = retry(function()
		return store:UpdateAsync(keyFor(player), function(old)
			if old and old.Profile then
				if old.Profile.StarterBought and not data.Profile.StarterBought then return nil end
				if old.Profile.GroupRewardClaimed and not data.Profile.GroupRewardClaimed then return nil end
				if (old.Profile.CollectorRevision or 0)>(data.Profile.CollectorRevision or 0) then return nil end
				if (old.Profile.StoreMythicRevision or 0)>(data.Profile.StoreMythicRevision or 0) then return nil end
				for key in pairs(old.Profile.StoreMythicReceipts or {}) do
					if not data.Profile.StoreMythicReceipts[key] then return nil end
				end
				if (old.Profile.LoginCount or 0)>(data.Profile.LoginCount or 0) then return nil end
				if (old.Profile.GiftRevision or 0)>(data.Profile.GiftRevision or 0) then return nil end
				if (old.Profile.XmasRevision or 0)>(data.Profile.XmasRevision or 0) then return nil end
				if (old.Profile.InviteTier or 0)>(data.Profile.InviteTier or 0) then return nil end
				if old.Profile.OnboardingSeen then
					data.Profile.OnboardingSeen=bit32.bor(data.Profile.OnboardingSeen or 0,old.Profile.OnboardingSeen)
					data.Profile.OnboardingStep=math.max(data.Profile.OnboardingStep or 0,old.Profile.OnboardingStep or 0)
				end
				-- Reject older snapshots and never change a committed gift's recipient.
				for id, value in pairs(old.Profile.StoreReceipts or {}) do
					if data.Profile.StoreReceipts[id] ~= value then return nil end
				end
				-- An older autosave must never undo a confirmed Gem purchase.
				for id in pairs(old.Profile.GemPackReceipts or {}) do
					if not data.Profile.GemPackReceipts[id] then return nil end
				end
				-- Do not overwrite a newer ad payout with a save started before the receipt.
				for id in pairs(old.Profile.AdReceipts or {}) do
					if not data.Profile.AdReceipts[id] then return nil end
				end
				if old.Profile.FavoriteRewardClaimed and not data.Profile.FavoriteRewardClaimed then return nil end
				if (old.Profile.ResetVersion or 0) ~= (data.Profile.ResetVersion or 0) then return nil end
				if (old.Profile.AdminGiftSeq or 0) > (data.Profile.AdminGiftSeq or 0) then return nil end
				SNOW.mergeDonations(data.Profile, old.Profile.DonationReceipts)
				-- A gift bought in another server is written straight into this save. Keep it
				-- instead of overwriting it with this server's older copy. Gifts are never removed.
				for key, owned in pairs(old.Profile.GiftedPasses or {}) do
					if owned == true then
						data.Profile.GiftedPasses = data.Profile.GiftedPasses or {}
						data.Profile.GiftedPasses[key] = true
					end
				end
				data.Profile.RobuxSpent=math.max(data.Profile.RobuxSpent or 0,old.Profile.RobuxSpent or 0)
				data.Profile.TotalEarned = math.max(data.Profile.TotalEarned or 0, old.Profile.TotalEarned or 0)
			end
			return data, { userId }
		end)
	end)
	if ok and written then
		local seq=data.Profile.AdminGiftSeq or 0
		if seq>(Social.MailSaved[player] or 0) then
			Social.MailSaved[player]=seq
			task.spawn(Social.Mail.ack,userId,seq)
		end
		if leaving and saveAllowed[player] then
			local earned=SNOW.BoardScore(data.Profile,"TotalEarned")
			if earned>0 then SNOW.PushEarnings(player,earned) end
		end
		print("[GemTycoon] Saved " .. player.Name .. ": $" .. formatNumber(data.Cash) .. ", " .. formatNumber(data.Gems) .. " gems")
		return true
	end
	return false
end

------------------------------------------------------------------
Social.SaveFavorite=savePlayer
-- Friend referrals. Only Roblox join data can add progress, never a client request.
do
	local studio=game:GetService("RunService"):IsStudio()
	local db=DataStoreService:GetDataStore(DATASTORE_NAME..(studio and "_InvitesTest_v1" or "_Invites_v1"))
	local nextTier={[0]=3,[3]=5,[5]=10}
	local function publish(player,count)
		local p=profile[player]
		if not p or not saveAllowed[player] then return end
		local before=player:GetAttribute("InviteCount") or 0
		local claimed=p.InviteTier or 0
		count=math.max(count,before,claimed)
		player:SetAttribute("InviteTier",claimed)
		player:SetAttribute("InviteCount",count)
		local goal=nextTier[claimed]
		if goal and before<goal and count>=goal then
			notify(player,"Invite reward ready! Open Rewards → Invite Friends")
		end
	end
	function Social.ReadInvites(player)
		if not saveAllowed[player] then return end
		if (player:GetAttribute("InviteCount") or 0)>=10 or profile[player].InviteTier==10 then
			publish(player,10)
			return
		end
		local ok,ids=retry(function() return db:GetAsync("u_"..player.UserId) end)
		if ok then publish(player,ids and #ids or 0) end
	end
	function Social.RecordInvite(player)
		local ok,data=pcall(player.GetJoinData,player)
		local id=ok and data and data.ReferredByPlayerId
		if type(id)~="number" or id<=0 or id==player.UserId or player.UserId<=0 then return end
		local verified,friend=retry(function() return player:IsFriendsWithAsync(id) end)
		if not verified or not friend then return end
		local uid=player.UserId
		local saved,ids=retry(function()
			return db:UpdateAsync("u_"..id,function(old)
				local list=old or {}
				if #list>=10 or table.find(list,uid) then return nil end
				table.insert(list,uid)
				return list
			end)
		end)
		local inviter=Players:GetPlayerByUserId(id)
		if saved and ids and inviter then publish(inviter,#ids) end
	end
	function Social.ClaimInvite(player,goal)
		local p=profile[player]
		if not p or not saveAllowed[player] or type(goal)~="number" or not nextTier[p.InviteTier or 0]
			or goal~=nextTier[p.InviteTier or 0] or (player:GetAttribute("InviteCount") or 0)<goal then
			return {ok=false,msg="This reward isn't ready."}
		end
		-- Advance before any yield so a retried claim can't duplicate the bundle.
		p.InviteTier=goal
		if goal==3 or goal==10 then
			p.Boosts=p.Boosts or {}
			p.Boosts.InviteCash=math.max(os.time(),p.Boosts.InviteCash or 0)+(goal==3 and 900 or 1800)
		end
		if goal==5 or goal==10 then table.insert(p.PendingCrates,goal==5 and 5 or 6) end
		if goal==10 then titleHooks.unlock(player,"Trendsetter",true) end
		player:SetAttribute("InviteTier",goal)
		local saved=savePlayer(player)
		return {ok=true,msg=saved and "Reward claimed!" or "Reward granted. Save pending."}
	end
end

-- Christmas 2026. All rewards are queued by the server before the first yield.
do
	local x=SNOW.Xmas
	function x.elfTier(draw)
		if draw<x.ElfChance then return x.Tier end
		draw=(draw-x.ElfChance)/(1-x.ElfChance)
		for _,entry in ipairs(SNOW.WorldPool) do
			draw-=entry.chance
			if draw<0 then return entry.id end
		end
		return 1
	end
	local function persist(player,prof,message)
		prof.XmasRevision=(prof.XmasRevision or 0)+1
		if not savePlayer(player) then message..=" (Save pending)" end
		return {ok=true,msg=message}
	end
	function x.redeem(player,adminGrant)
		local prof=profile[player]
		local c=cosmetics[player]
		local gems=getStat(player,"Gems")
		if not prof or not c or not saveAllowed[player] or not gems then return {ok=false,msg="Data not ready"} end
		if not adminGrant and not x.active() then return {ok=false,msg="XMAS2026 runs Dec 24 – Jan 3 (Riga time)."} end
		if prof.XmasClaimed or c.Redeemed.XMAS2026 then return {ok=false,msg="XMAS2026 already claimed."} end
		local reward=CODES.XMAS2026
		prof.XmasClaimed=true
		c.Redeemed.XMAS2026=true
		gems.Value+=reward.Gems
		table.insert(prof.PendingCrates,x.Tier)
		prof.Boosts=prof.Boosts or {}
		prof.Boosts.XmasLuck=math.max(os.time(),prof.Boosts.XmasLuck or 0)+reward.LuckSeconds
		titleHooks.unlock(player,"Xmas2026",true,adminGrant)
		return persist(player,prof,"+500 Gems, Christmas Present, 15m 2x Luck and XMAS 2026 title!")
	end
	-- Called only after a player-to-player backpack transfer succeeds.
	function x.niceList(player,def,target)
		local prof=profile[player]
		if not x.active() or not prof or not saveAllowed[player] or prof.XmasNiceList2026 then return false end
		local tier=def.Tier
		if not (def.Secret or tier=="Rare" or tier=="Epic" or tier=="Legendary" or tier=="Exotic") then return false end
		prof.XmasNiceList2026=true
		table.insert(prof.PendingCrates,x.Tier)
		prof.XmasRevision=(prof.XmasRevision or 0)+1
		task.defer(savePlayer,player)
		task.defer(savePlayer,target)
		return true
	end
	function x.claim(player)
		local prof=profile[player]
		if not x.active() or not prof or not saveAllowed[player] then return {ok=false,msg="Elf unavailable."} end
		local now=os.time()
		local left=(prof.XmasElfReady or 0)-now
		if left>0 then return {ok=false,msg="Come back in "..formatDuration(left).." for your next gift!"} end
		local tier=x.elfTier(math.random())
		prof.XmasElfReady=now+x.Cooldown
		table.insert(prof.PendingCrates,tier)
		return persist(player,prof,"The elf gave you a "..SNOW.CrateName(RARITIES[tier]) .. "! Next gift in 12 hours.")
	end
	function x.reset(player,kind)
		local prof,c=profile[player],cosmetics[player]
		if not prof or not c or not saveAllowed[player] then return {ok=false,msg="Data not ready"} end
		if kind=="code" then
			prof.XmasClaimed=nil
			c.Redeemed.XMAS2026=nil
		elseif kind=="elf" then prof.XmasElfReady=nil
		else return {ok=false,msg="Unknown reset"} end
		return persist(player,prof,"Christmas "..kind.." reset for "..player.Name)
	end
end

do
	local x=SNOW.Xmas
	local island=world.Island
	local grass,material=island.Color,island.Material
	local folder
	function x.paint()
		local active=x.active()
		island.Material=active and Enum.Material.Snow or material
		island.Color=active and Color3.fromRGB(217,235,246) or grass
	end
	function x.sync()
		local active=x.active()
		if active==(folder~=nil) then return end
		workspace:SetAttribute("Christmas2026",active)
		require(script.Parent.GemModels).WinterPeaks(world,active)
		if not SNOW.HN.Active and not SNOW.Grave.Active then x.paint() end
		if not active then folder:Destroy() folder=nil return end
		folder=Instance.new("Folder")
		folder.Name="Christmas2026"
		local elf=require(script.Parent.GemModels).ChristmasScene(folder)
		addLabel(elf,"HOLLY THE ELF\nFree crate every 12h",205,48,4.6).TextColor3=Color3.fromRGB(118,255,177)
		local prompt=makePrompt(elf,"Claim gift",.35)
		prompt.ObjectText="Holly the Elf"
		prompt.Triggered:Connect(function(player)
			local root=getRoot(player)
			if not root or not elf:IsDescendantOf(world) or (root.Position-elf.Position).Magnitude>12 then return end
			if onCooldown("elf"..player.UserId,1) then return end
			local result=x.claim(player)
			if player.Parent then notify(player,result.msg) end
		end)
		folder.Parent=world
	end
	task.spawn(function()
		local nextTick=os.time()+60
		while world.Parent do
			x.sync()
			if os.time()>=nextTick then
				nextTick=os.time()+60
				if x.active() then mutateStandGems("Festive",x.StandChance) end
			end
			task.wait(5)
		end
	end)
end
Social.SpawnCollector=require(script.Parent:WaitForChild("CollectorService")).start({
	bonusDrop=SNOW.CollectorDrop,world=world,tiers=RARITIES,shop=SHOP_BY_ID,profile=profile,cosmetics=cosmetics,plots=plotOf,ready=saveAllowed,
	root=getRoot,stat=getStat,carry=carrying,benchUnlocked=benchUnlocked,duration=unboxTime,update=updateBench,
	crate=makeCratePart,startCarry=startCarry,prompt=makePrompt,announce=announceEvent,unlock=titleHooks.unlock,
	canBuy=canBuyPaidRandom,odds=Social.CrateOdds,save=savePlayer,mark=markMutations,gemName=gemName
})
-- The next-goal bar
require(script.Parent:WaitForChild("EarlyGame")).start({
	plots=plotOf,profile=profile,stat=getStat,prestige=prestigeOf,prestigeCost=prestigeCost,needs=prestigeRequirements,
	standPrices=STAND_PRICES,startStands=START_STANDS,
})

-- ROBUX PURCHASES (Instant Steal)
------------------------------------------------------------------
do
	local ad=game:GetService("AdService")
	local remote=Instance.new("RemoteEvent")
	remote.Name="WatchGemAd"
	remote.Parent=ReplicatedStorage
	local busy=setmetatable({},{__mode="k"})
	SNOW.AdProduct=3745219415
	remote.OnServerEvent:Connect(function(p)
		if busy[p] then return end
		if not saveAllowed[p] or not profile[p] or onCooldown("gemAd"..p.UserId,5) then
			remote:FireClient(p,false)
			return
		end
		busy[p]=true
		local ok,result=pcall(function()
			local reward=ad:CreateAdRewardFromDevProductId(SNOW.AdProduct)
			return ad:ShowRewardedVideoAdAsync(p,reward)
		end)
		busy[p]=nil
		if p.Parent then remote:FireClient(p,ok and result==Enum.ShowAdResult.ShowCompleted) end
	end)
end
-- One entitlement shared by the shop and the admin mailbox. Do not yield during the grant.
function Social.GrantStarter(player,prof,item)
	if not prof or profile[player]~=prof or not saveAllowed[player] then return false,"Player data unavailable" end
	if prof.StarterBought then return true,"Starter Pack already owned" end
	local cash,gems=getStat(player,"Cash"),getStat(player,"Gems")
	if not cash or not gems then return false,"Player data unavailable" end
	prof.StarterBought=true
	prof.PermanentGear=prof.PermanentGear or {}
	prof.PermanentGear.FusionCoil=true
	prof.Gear=prof.Gear or {}
	prof.Gear.FusionCoil=true
	table.insert(prof.PendingCrates,{RewardPaid=true,Rarity=item.Crate,Seconds=item.CrateSeconds})
	cash.Value+=item.Cash
	gems.Value+=item.Gems
	player:SetAttribute("StarterOwned",true)
	player:SetAttribute("StarterPending",nil)
	task.defer(function()
		if profile[player]~=prof then return end
		SNOW.GiveGear(player,"fusioncoil")
		local plot=plotOf[player]
		if plot and plot.Owner==player then processPending(plot) end
	end)
	return true
end

-- Persist the intended recipient before checkout. A receipt can arrive on a
-- different server before we have ever seen its PurchaseId.
function Social.ClearGiftPrompt(player, key)
	local prof = profile[player]
	local p = pendingGift[player]
	if p and p.Key == key then pendingGift[player] = nil end
	if prof and prof.GiftTargets and prof.GiftTargets[key] then
		prof.GiftTargets[key] = nil
		prof.GiftRevision = (prof.GiftRevision or 0) + 1
	end
end

function Social.PromptPassGift(player, key, pass, target)
	local prof = profile[player]
	if not prof or not saveAllowed[player] then return {ok=false, msg="Player data unavailable"} end
	if pendingGift[player] then return {ok=false, msg="Finish your current gift first"} end
	local p = { Key=key, TargetUserId=target.UserId, TargetName=target.Name }
	pendingGift[player] = p
	prof.GiftTargets = prof.GiftTargets or {}
	prof.GiftTargets[key] = target.UserId
	prof.GiftRevision = (prof.GiftRevision or 0) + 1
	if not savePlayer(player) or not player.Parent or pendingGift[player] ~= p then
		if pendingGift[player] == p then Social.ClearGiftPrompt(player, key) end
		return {ok=false, msg="Couldn't save the gift recipient. Please try again."}
	end
	local ok = pcall(function() MarketplaceService:PromptProductPurchase(player, pass.GiftProductId) end)
	if not ok then
		if pendingGift[player] == p then Social.ClearGiftPrompt(player, key) end
		return {ok=false, msg="Couldn't open gift checkout. Please try again."}
	end
	return {ok=true, msg="Confirm the purchase to gift " .. pass.Name .. " to " .. target.Name}
end

-- Closing the prompt can release the lock, but only a receipt delivers purchases.
MarketplaceService.PromptProductPurchaseFinished:Connect(function(uid,id,bought)
	local player=Players:GetPlayerByUserId(uid)
	if player and not bought and GIFT_PRODUCTS[id] then
		Social.ClearGiftPrompt(player, GIFT_PRODUCTS[id])
		task.spawn(savePlayer, player)
	end
	if player and not bought and player:GetAttribute("StarterPending")
		and id==require(ReplicatedStorage.RobuxStore).StarterPack.ProductId then
		player:SetAttribute("StarterPending",nil)
	end
end)

-- A repeat purchase has a new PurchaseId. A retry of the same purchase must only retry the save.
function Social.GemPackReceipt(player,receipt,pack)
	local pending=Enum.ProductPurchaseDecision.NotProcessedYet
	local prof=profile[player]
	local gems=getStat(player,"Gems")
	if not prof or not saveAllowed[player] or not gems or not receipt.PurchaseId then return pending end
	local id=tostring(receipt.PurchaseId)
	prof.GemPackReceipts=prof.GemPackReceipts or {}
	if not prof.GemPackReceipts[id] then
		prof.GemPackReceipts[id]=true
		local spent=receipt.CurrencySpent or 0
		prof.RobuxSpent=(prof.RobuxSpent or 0)+spent
		prof.ProductRobux=(prof.ProductRobux or 0)+spent
		gems.Value+=pack.Amount
		notify(player,"+"..formatNumber(pack.Amount).." Gems!")
	end
	if not savePlayer(player) then return pending end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- StoreReceipts is cloned on save, restored on join and retained through admin resets.
-- A pass gift stores its recipient ID so a retry never needs a second prompt.
function Social.RecordStorePurchase(prof, receipt, recipientId)
	local spent = receipt.CurrencySpent or 0
	prof.StoreReceipts[tostring(receipt.PurchaseId)] = recipientId or true
	prof.RobuxSpent = (prof.RobuxSpent or 0) + spent
	prof.ProductRobux = (prof.ProductRobux or 0) + spent
end

-- Store rewards and their receipt IDs share a save. Do not yield between checking
-- the ID and recording the grant. A retry after a failed save only retries persistence.
function Social.StoreReceipt(player,receipt,entry,storeConfig)
	local pending=Enum.ProductPurchaseDecision.NotProcessedYet
	local prof,plot=profile[player],plotOf[player]
	if not prof or not saveAllowed[player] or not receipt.PurchaseId then return pending end
	local id=tostring(receipt.PurchaseId)
	prof.StoreReceipts=prof.StoreReceipts or {}
	if not prof.StoreReceipts[id] then
		if not plot or plot.Owner~=player then return pending end
		local item=entry.Item
		local message
		if entry.Kind=="Starter" then
			local ok,already=Social.GrantStarter(player,prof,item)
			if not ok then return pending end
			if not already then message="Starter Pack unlocked! Cash, Gems, permanent Fusion Coil and a fast Epic crate" end
		elseif entry.Kind=="Cash" then
			local cash=getStat(player,"Cash")
			if not cash then return pending end
			local income=math.max(plotIncome(plot,true),prof.PriceIncome or 0)
			local amount=math.max(item.Min,math.floor(income*item.IncomeMinutes*60))
			message=item.Name..": +$"..formatNumber(amount)
			cash.Value+=amount
		elseif entry.Kind=="Potion" then
			prof.Boosts=prof.Boosts or {}
			local now=os.time()
			local ends=math.max(prof.Boosts[item.Boost] or 0,now)+item.Minutes*60
			local expires=math.min(ends,now+storeConfig.PotionMaxMinutes*60)
			message=item.Name.." active! ("..math.ceil((expires-now)/60).." min)"
			prof.Boosts[item.Boost]=expires
		else
			return pending
		end
		Social.RecordStorePurchase(prof, receipt)
		if message then notify(player,message) end
		if entry.Kind~="Starter" then processPending(plot) end
	end
	if not savePlayer(player) then return pending end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- The buyer and recipient have separate saves. Commit the destination with the
-- buyer's spend first, then set the same permanent entitlement on every retry.
function Social.DeliverPassGift(player, targetId, giftKey, targetName)
	local added = false
	local ok, saved = retry(function()
		return store:UpdateAsync("User_" .. targetId, function(data)
			data = data or {}
			data.Profile = data.Profile or {}
			local target = data.Profile
			target.GiftedPasses = target.GiftedPasses or {}
			added = target.GiftedPasses[giftKey] ~= true
			target.GiftedPasses[giftKey] = true
			return data, { targetId }
		end)
	end)
	if not ok or not saved or not saved.Profile.GiftedPasses[giftKey] then return false end

	local pass = PASS_BY_KEY[giftKey]
	local target = Players:GetPlayerByUserId(targetId)
	local prof = target and profile[target]
	if prof and saveAllowed[target] and not prof.GiftedPasses[giftKey] then
		prof.GiftedPasses[giftKey] = true
		if giftKey == "VIP" then checkVipGem(target) end
		if plotOf[target] then refreshSign(plotOf[target]) end
		if target == player then
			notify(player, "Couldn't find who the gift was for, so you got " .. pass.Name .. " yourself")
		else
			notify(target, player.Name .. " gifted you " .. pass.Name .. "!")
		end
	end
	if added and player.Parent and targetId ~= player.UserId then
		local name = targetName or (target and target.Name) or tostring(targetId)
		notify(player, "You gifted " .. pass.Name .. " to " .. name .. "!")
		announceEvent:FireAllClients(player.Name, pass.Name .. " to " .. name, "Gift")
	end
	return true
end

function Social.ProcessProduct(receipt)
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	if not player then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if receipt.ProductId==SNOW.AdProduct then
		local prof=profile[player]
		local gems=getStat(player,"Gems")
		if not prof or not saveAllowed[player] or not gems or not receipt.PurchaseId then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local id=tostring(receipt.PurchaseId)
		prof.AdReceipts=prof.AdReceipts or {}
		if not prof.AdReceipts[id] then
			prof.AdReceipts[id]=true
			gems.Value+=20
			notify(player,"Ad complete! +20 Gems")
		end
		if not savePlayer(player) then return Enum.ProductPurchaseDecision.NotProcessedYet end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	if receipt.ProductId == STEAL_GEM_PRODUCT_ID or receipt.ProductId == STEAL_CRATE_PRODUCT_ID
		or SNOW.InstantTier(receipt.ProductId) or receipt.ProductId == Social.STASH_PRODUCT_ID then
		if not profile[player] or not saveAllowed[player] then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
	end

	-- Commit donations before acknowledging them. Retries reuse the same PurchaseId.
	if SNOW.DonationById[receipt.ProductId] then
		local prof = profile[player]
		if not prof or not saveAllowed[player] or not receipt.PurchaseId or not receipt.CurrencySpent then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local id = tostring(receipt.PurchaseId)
		local amount = receipt.CurrencySpent
		local ok, saved = retry(function()
			return store:UpdateAsync(keyFor(player), function(old)
				old = old or {}
				old.Profile = old.Profile or {}
				SNOW.mergeDonations(old.Profile, { [id] = amount })
				return old, { player.UserId }
			end)
		end)
		if not ok or not saved or not saved.Profile.DonationReceipts[id] then
			return Enum.ProductPurchaseDecision.NotProcessedYet
		end
		local fresh = not prof.DonationReceipts[id]
		SNOW.mergeDonations(prof, saved.Profile.DonationReceipts)
		if fresh and player.Parent then
			notify(player, "Thank you for donating " .. amount .. " Robux!")
			if titleHooks.check then task.defer(titleHooks.check, player) end
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	do
		local storeConfig=require(ReplicatedStorage.RobuxStore)
		local packEntry=storeConfig.ByProduct[receipt.ProductId]
		if packEntry and packEntry.Kind=="Gems" then
			return Social.GemPackReceipt(player,receipt,packEntry.Item)
		end
		if packEntry and packEntry.Kind=="Mythic" then
			return Social.PackReceipt(player,receipt,packEntry.Item,storeConfig.Mythic)
		end
		if packEntry then return Social.StoreReceipt(player,receipt,packEntry,storeConfig) end
	end

	-- A failed write keeps the applied reward and ID together in memory. A
	-- redelivery (including after a rejoin) retries persistence, never the reward.
	local pending = Enum.ProductPurchaseDecision.NotProcessedYet
	local prof = profile[player]
	if not prof or not saveAllowed[player] or not receipt.PurchaseId then return pending end
	local id = tostring(receipt.PurchaseId)
	prof.StoreReceipts = prof.StoreReceipts or {}
	local giftKey = GIFT_PRODUCTS[receipt.ProductId]
	local function commit(targetId, targetName)
		if not prof.StoreReceipts[id] then
			Social.RecordStorePurchase(prof, receipt, targetId)
		end
		if not savePlayer(player) then return pending end
		if giftKey and not Social.DeliverPassGift(player, prof.StoreReceipts[id], giftKey, targetName) then
			return pending
		end
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	if prof.StoreReceipts[id] then return commit() end

	-- Summons bought with Robux (Crate Rain and server boosts)
	local boughtSummon = CashShop.summonProducts[receipt.ProductId]
	if boughtSummon then
		CashShop.grantSummon(player, boughtSummon)
		return commit()
	end

	-- Cash Shop crates bought with Robux
	local crateIndex = CashShop.products[receipt.ProductId]
	if crateIndex then
		if not CashShop.grantRobux(player, crateIndex) then return pending end
		return commit()
	end

	-- Gifts: give a gamepass's perks to another player
	if giftKey then
		local p = pendingGift[player]
		local targetId = prof.GiftTargets and prof.GiftTargets[giftKey]
		if p and p.Key == giftKey then targetId = p.TargetUserId end
		Social.ClearGiftPrompt(player, giftKey)
		if targetId then return commit(targetId, p and p.Key == giftKey and p.TargetName) end
		-- Preserve the existing fallback for purchases with no known recipient.
		return commit(player.UserId)
	end

	-- Instant Unbox and Re-spin
	if SNOW.InstantTier(receipt.ProductId) then
		local p = pendingInstant[player]
		if p and p.ProductId == receipt.ProductId then pendingInstant[player]=nil else p=nil end
		local state = p and p.Plot.Owner == player and p.Plot.Benches[p.Slot]
		if state and state == p.Target and state.EndsAt > os.time() then
			state.EndsAt = os.time()
			updateBench(p.Plot, p.Slot)
			onBench(p.Plot, p.Slot, player)
		else
			local price=tostring(SNOW.InstantTier(receipt.ProductId))
			prof.InstantTiers=prof.InstantTiers or {}
			prof.InstantTiers[price]=(prof.InstantTiers[price] or 0)+1
			notify(player,"Instant Unbox saved for your next "..price.." R$ timer")
		end
		return commit()
	end
	if RESPIN_PRODUCT_ID ~= 0 and receipt.ProductId == RESPIN_PRODUCT_ID then
		prof.ExtraSpins = (prof.ExtraSpins or 0) + 1
		shopEvent:FireClient(player, "SpinRefresh", spinInfo(player))
		return commit()
	end

	-- Robux stash slot (#4)
	if Social.STASH_PRODUCT_ID ~= 0 and receipt.ProductId == Social.STASH_PRODUCT_ID then
		prof.StashRobux = true
		local plot = plotOf[player]
		if plot and plot.UpdateStash then plot.UpdateStash() end
		notify(player, "Stash slot unlocked!")
		return commit()
	end

	-- Robux upgrades
	local upgrade
	if WORKBENCH2_PRODUCT_ID ~= 0 and receipt.ProductId == WORKBENCH2_PRODUCT_ID then
		upgrade = "Workbench2Paid" -- kept through prestige
	elseif FAST_UNBOX_PRODUCT_ID ~= 0 and receipt.ProductId == FAST_UNBOX_PRODUCT_ID then
		upgrade = "FastUnboxPlus"
	end
	if upgrade then
		local plot = plotOf[player]
		if plot then
			plot.Upgrades[upgrade] = true
			refresh(plot)
		else
			local saved = savedPlot[player] or {}
			saved.Upgrades = saved.Upgrades or {}
			saved.Upgrades[upgrade] = true
			savedPlot[player] = saved
		end
		return commit()
	end

	-- Instant steals
	local kind
	if STEAL_GEM_PRODUCT_ID ~= 0 and receipt.ProductId == STEAL_GEM_PRODUCT_ID then
		kind = "Gem"
	elseif STEAL_CRATE_PRODUCT_ID ~= 0 and receipt.ProductId == STEAL_CRATE_PRODUCT_ID then
		kind = "Crate"
	else
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	local requests = pendingPaid[player]
	local p = requests and requests[kind]
	if requests then requests[kind] = nil end
	if not (p and p.Kind == kind and grantPaidSteal(player, p)) then
		-- Couldn't deliver (target gone, no free space...): give a credit instead
		local attr = kind .. "StealCredits"
		player:SetAttribute(attr, (player:GetAttribute(attr) or 0) + 1)
		notify(player, "Target unavailable. Your next Instant Steal (" .. kind .. ") is credited.")
	else
		task.spawn(savePlayer, p.Plot.Owner)
	end
	return commit()
end

------------------------------------------------------------------
-- A second callback can arrive while a grant or its DataStore write is yielding.
-- Leave it pending. The persisted receipt handles later callbacks and rejoins.
local processingReceipts = {}
MarketplaceService.ProcessReceipt = function(receipt)
	local id = receipt.PurchaseId and tostring(receipt.PurchaseId)
	if not id or id == "" or processingReceipts[id] then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	processingReceipts[id] = true
	local ok,decision=pcall(Social.ProcessProduct,receipt)
	processingReceipts[id] = nil
	if receipt.PurchaseId and receipt.ProductId~=SNOW.AdProduct then
		local status=not ok and "Error" or decision==Enum.ProductPurchaseDecision.PurchaseGranted and "Granted" or "Pending"
		Social.LogPurchase(receipt.PlayerId,{key=tostring(receipt.PurchaseId),product=receipt.ProductId,
			robux=receipt.CurrencySpent,status=status})
	end
	if not ok then
		warn("Receipt handler failed",receipt.ProductId,decision)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	return decision
end

-- BANS (admin /ban): banned players are kicked as soon as they join
do
	local banStore = DataStoreService:GetDataStore("GemTycoon_Bans")
	local function checkBan(player)
		local ok, banned = pcall(function() return banStore:GetAsync(tostring(player.UserId)) end)
		if ok and banned then
			player:Kick("You are banned from this game.")
		end
	end
	Players.PlayerAdded:Connect(checkBan)
	for _, p in ipairs(Players:GetPlayers()) do task.spawn(checkBan, p) end
end

-- BOOST TIMERS: active potions are copied to player attributes (Boost_Luck = when it ends),
-- so the bottom-left of their screen can count down
task.spawn(function()
	while true do
		task.wait(1)
		local now = os.time()
		for _, player in ipairs(Players:GetPlayers()) do
			local prof = profile[player]
			if prof then
				for _, key in ipairs({ "Luck", "Speed", "Clover", "RLuck", "RSpeed", "RMutation", "XmasLuck", "InviteCash" }) do
					local ends = prof.Boosts and prof.Boosts[key] or 0
					local left = ends - now
					local value = left > 0 and math.floor(workspace:GetServerTimeNow() + left) or nil
					if player:GetAttribute("Boost_" .. key) ~= value then
						player:SetAttribute("Boost_" .. key, value)
					end
				end
			end
		end
	end
end)

-- ADMIN CHAT COMMANDS (allowlisted users only)
------------------------------------------------------------------
local function isAdmin(player)
	return ADMINS[player.UserId] == true
end

local function findGemId(text)
	local function key(s) return (s or ""):lower():gsub("[%s'%-]","") end
	local wanted=key(text)
	if wanted=="" then return nil end
	if wanted=="vip" then return "VipGem" end
	local match
	for id,def in pairs(GEMS) do
		if key(id)==wanted or (def.DisplayName and key(def.DisplayName)==wanted) then
			if match and match~=id then return nil end
			match=id
		end
	end
	return match
end

local function findCrateTier(text)
	local n = tonumber(text)
	if n and RARITIES[n] then return n end
	for tier, r in ipairs(RARITIES) do
		local name, t = string.lower(r.Name), string.lower(text or "")
		-- "Blood Moon" also matches just "blood"
		if name == t or name:match("^(%S+)") == t then return tier end
	end
	return nil
end

-- Only validated positive grants can be persisted. No arbitrary admin command is replayed.
do
	local function normal(s) return (s or ""):lower():gsub("%s","") end
	function Social.Amount(raw)
		local number,suffix=string.lower(raw or ""):match("^([%+%-]?%d+%.?%d*)(%a*)$")
		local mult=({[""]=1,k=1e3,m=1e6,b=1e9,t=1e12,q=1e15,qa=1e15})[suffix]
		if not mult then return end
		local value=tonumber(number)*mult
		if math.abs(value)<=9007199254740991 and value%1==0 then return value end
	end
	function Social.ParseGift(input)
		if type(input)~="string" or #input>180 then return end
		if input=="/starterpack" then return {kind="starterpack",label="Starter Pack (once per player)"} end
		local args=string.split(input," ")
		local kind=args[1]:match("^/(%a+)$")
		local arg=args[2]
		if not kind or not arg or arg=="" then return end
		local g={kind=kind}
		if kind=="cash" or kind=="gems" or kind=="spins" or kind=="unbox" or kind=="catalyst" then
			local n=Social.Amount(arg)
			if not n or n<=0 or n%1~=0 or n>((kind=="spins" or kind=="unbox" or kind=="catalyst") and 100 or 9007199254740991) then return end
			g.amount=n
			g.label=formatNumber(n).." "..(kind=="unbox" and "Instant Unbox tokens" or kind=="catalyst" and "Mutation Catalysts" or kind)
		elseif kind=="crate" then
			g.tier=findCrateTier(arg)
			if not g.tier then return end
			g.label=SNOW.CrateName(RARITIES[g.tier])
		elseif kind=="gem" then
			g.id=findGemId(arg)
			if not g.id then return end
			if g.id=="AncientCoin" then g.coinIdsV2=true end
			local flags={}
			for i=3,#args do
				local m=args[i]:sub(1,1):upper()..args[i]:sub(2):lower()
				if not MUTATION_MULT[m] or table.find(flags,m) then return end
				table.insert(flags,m)
			end
			g.mutation=#flags>0 and table.concat(flags," ") or nil
			g.label=gemName({Id=g.id,Mutation=g.mutation})
			if g.id=="Prestigium" or g.id=="VipGem" then g.label..=" (until next prestige)" end
		elseif kind=="index" and arg=="complete" then g.label="Complete Gem Index"
		elseif kind=="title" then
			if normal(arg)=="secret" or normal(arg)=="trendsetter" then return end
			for _,t in ipairs(titleHooks.TITLES) do
				if normal(t.Id)==normal(arg) or normal(t.Text)==normal(arg) then g.id=t.Id g.label=t.Text.." title" break end
			end
		elseif kind=="pass" then
			if arg=="all" then g.id="all" g.label="All admin pass perks"
			else
				for key,p in pairs(PASS_BY_KEY) do
					if normal(key)==normal(arg) then g.id=key g.label=p.Name.." perks" break end
				end
			end
		elseif kind=="gear" then
			if arg=="all" then g.id="all" g.label="All gear"
			elseif Social.GearById[arg] then g.id=arg:lower() g.label=Social.GearById[arg].Name end
		elseif kind=="boost" then
			g.id=({luck="Luck",speed="Speed",lucky="Clover",mutation="RMutation"})[arg]
			g.minutes=tonumber(args[3])
			if not g.id or not g.minutes or g.minutes%1~=0 or g.minutes<1 or g.minutes>60 then return end
			g.label=(g.id=="RMutation" and "Mutation" or g.id).." boost for "..g.minutes.." min"
		end
		if g.label then return g end
	end
	local function grant(player,prof,g,silent)
		-- Offline gift mail can predate the recipient's profile migration.
		if g.kind=="gem" and g.id=="AncientCoin" and not g.coinIdsV2 then
			g=table.clone(g)
			g.id="CollectorCoin"
			g.label=gemName({Id=g.id,Mutation=g.mutation})
		end
		if g.kind=="starterpack" then
			if player:GetAttribute("StarterPending") and not prof.StarterBought then
				return false,"Starter Pack purchase in progress"
			end
			local ok,reason=Social.GrantStarter(player,prof,require(ReplicatedStorage.RobuxStore).StarterPack)
			if not ok or reason then return ok,reason end
		elseif g.kind=="cash" then
			local stat=getStat(player,"Cash")
			Social.ExemptCash[player]=(Social.ExemptCash[player] or 0)+g.amount
			stat.Value+=g.amount
		elseif g.kind=="gems" then getStat(player,"Gems").Value+=g.amount
		elseif g.kind=="spins" then prof.ExtraSpins=(prof.ExtraSpins or 0)+g.amount
		elseif g.kind=="unbox" then
			prof.InstantUnboxCredits=(prof.InstantUnboxCredits or 0)+g.amount
			player:SetAttribute("InstantUnboxCredits",prof.InstantUnboxCredits or 0)
			local plot=plotOf[player]
			if plot then for i in pairs(plot.Benches) do updateBench(plot,i) end end
		elseif g.kind=="catalyst" then
			prof.Catalysts=(prof.Catalysts or 0)+g.amount
			player:SetAttribute("Catalysts",prof.Catalysts)
		elseif g.kind=="crate" then
			table.insert(prof.PendingCrates,{Rarity=g.tier,AdminGift=true})
		elseif g.kind=="gem" then
			local temporary=g.id=="Prestigium" or g.id=="VipGem"
			if temporary then
				local plot=plotOf[player]
				for _,list in ipairs({plot and plot.StandGems or {},prof.Backpack or {},prof.PendingGems or {}}) do
					for _,gem in pairs(list) do
						if gem.Id==g.id then
							local msg=(GEMS[g.id].DisplayName or g.id).." already owned or queued. No duplicate added."
							if not silent and player.Parent then notify(player,msg) end
							return true,msg
						end
					end
				end
			end
			table.insert(prof.PendingGems,{Id=g.id,Mutation=SNOW.UniqueMutations(g.mutation),RunOnly=temporary or nil})
		elseif g.kind=="index" then
			prof.Found=prof.Found or {}
			for _,list in ipairs({REGULAR_BY_CRATE,SECRETS_BY_CRATE}) do
				for _,pool in ipairs(list) do for _,id in ipairs(pool) do prof.Found[id]=true end end
			end
		elseif g.kind=="title" then
			if not prof.Titles[g.id] then titleHooks.unlock(player,g.id,true,true) end
		elseif g.kind=="pass" then
			prof.AdminPasses=prof.AdminPasses or {}
			for k in pairs(PASS_BY_KEY) do if k==g.id or g.id=="all" then prof.AdminPasses[k]=true end end
			checkVipGem(player)
			if plotOf[player] then refresh(plotOf[player]) end
		elseif g.kind=="gear" then SNOW.GiveGear(player,g.id)
		elseif g.kind=="boost" then
			prof.Boosts=prof.Boosts or {}
			prof.Boosts[g.id]=math.max(prof.Boosts[g.id] or 0,os.time())+g.minutes*60
		else return false end
		task.defer(function()
			if not silent and player.Parent then notify(player,"Admin gift: "..g.label) end
		end)
		return true
	end
	Social.ApplyGift=grant
	Social.ExemptCash=setmetatable({},{__mode="k"})
	Social.MailSaved=setmetatable({},{__mode="k"})
	Social.Mail=require(script.Parent.AdminGiftMailbox).new(DataStoreService:GetDataStore(DATASTORE_NAME.."_AdminMail_v1"),{
		ready=function(p) return p.Parent and saveAllowed[p] and profile[p] end,
		apply=grant,save=savePlayer,
		cleanup=function(p) Social.Mail.ack(p.UserId,Social.MailSaved[p]) end,
	})
end

local ADMIN_HELP = "/christmas on|off|auto, /nicelist, /xmasgift, /resetelf, /resetxmas, /xmaslights, /milestone on|N|off, /starterpack, /cash N, /gems N, /crate Mythic, /dropcrate Mythic, /gem Diamond Golden Bloody, /pass VIP, /unpass VIP, /globalevent rain, /globalcrate Mythic, /globalmessage text, /gear SpeedCoil, /spins N, /bloodmoon, /snowstorm, /highnoon, /rain, /graveyard, /serverluck, /craterain, /resetspin, /resetobby, /boost luck 10, /setprestige N. Add /to <name> first to target someone else"

do
	local messaging = game:GetService("MessagingService")
	local http = game:GetService("HttpService")
	local topic = game:GetService("RunService"):IsStudio() and "GemAdminStudio1" or "GemAdminLive1"
	local origin = http:GenerateGUID(false)
	local seen = {}
	local events = {
		bloodmoon = startBloodMoon, snowstorm = SNOW.Start, highnoon = SNOW.HN.Start,
		rain = SNOW.Rain.Start, graveyard = SNOW.Grave.Start,
		collector = Social.SpawnCollector,
		craterain = function() Social.CrateRain() end,
		serverluck = function()
			Social.AddServerLuck(15 * 60)
			announceEvent:FireAllClients("", "2x luck for everyone for 15 minutes!", "ServerLuck")
		end,
	}
	local function apply(packet)
		if typeof(packet) ~= "table" or type(packet.id) ~= "string" or seen[packet.id] then return end
		seen[packet.id] = true
		task.delay(180, function() seen[packet.id] = nil end)
		if packet.christmas=="on" or packet.christmas=="off" or packet.christmas=="auto" then
			SNOW.Xmas.Mode=packet.christmas
			SNOW.Xmas.sync()
		elseif packet.milestone then
			Social.MilestoneCommand("global",packet.milestone)
		elseif packet.discovery then
			local d=packet.discovery
			if type(d)=="table" and type(d.user)=="string" and d.user:match("^[%w_]+$")
				and type(d.id)=="string" and Social.IsDiscovery(d.id)
				and (d.mutation==nil or (type(d.mutation)=="string" and d.mutation:match("^[%a ]+$"))) then
				local tier=GEMS[d.id].Secret
				local tag=tier=="Mega" and "MEGA SECRET" or tier=="Ultra" and "ULTRA SECRET" or "SECRET"
				announceEvent:FireAllClients("@"..d.user,gemName({Id=d.id,Mutation=d.mutation}).."  •  "..tag,"Discovery")
			end
		elseif type(packet.wake)=="number" then
			local p=Players:GetPlayerByUserId(packet.wake)
			if p then task.spawn(Social.Mail.read,p) end
		elseif packet.timed then
			Social.ExtendBoost(packet.timed,packet.minutes*60)
		elseif packet.moderate then
			local p=Players:GetPlayerByUserId(packet.uid)
			if p then
				if packet.moderate=="/wipe" then saveAllowed[p]=nil end
				p:Kick(packet.moderate=="/wipe" and "Save reset by admin. Rejoin to start fresh." or "Removed by admin.")
			end
		elseif packet.gift or (type(packet.crate)=="number" and RARITIES[packet.crate]) then
			for _,p in ipairs(Players:GetPlayers()) do
				task.spawn(function()
					while p.Parent and not dataLoaded[p] and not saveAllowed[p] do task.wait(.25) end
					if p.Parent and saveAllowed[p] and profile[p] then
						Social.ApplyGift(p,profile[p],packet.gift or {kind="crate",tier=packet.crate,label=SNOW.CrateName(RARITIES[packet.crate])})
						savePlayer(p)
					end
				end)
			end
		elseif events[packet.event] then
			if packet.event=="collector" then Social.SpawnCollector(packet.id) else task.spawn(events[packet.event]) end
		elseif type(packet.text) == "string" then
			shopEvent:FireAllClients("Notify", "Admin: " .. packet.text)
		end
	end
	task.spawn(function()
		local delaySecs = 5
		while true do
			local ok, err = pcall(function()
				messaging:SubscribeAsync(topic, function(message)
					local data = message.Data
					if type(data) == "table" and data.origin ~= origin then apply(data) end
				end)
			end)
			if ok then return end
			warn("Admin subscription failed", err)
			task.wait(delaySecs)
			delaySecs = math.min(120, delaySecs * 2)
		end
	end)
	function Social.Distribute(packet,global)
		packet.id=http:GenerateGUID(false)
		packet.origin=origin
		apply(packet)
		if global then return pcall(function() messaging:PublishAsync(topic,packet) end) end
		return true
	end
	function Social.BroadcastDiscovery(username,gem)
		-- Snapshot before the player can change the gem. Never block an unbox on messaging.
		local packet={discovery={user=username,id=gem.Id,mutation=gem.Mutation}}
		task.defer(function()
			local ok,err=Social.Distribute(packet,true)
			if not ok then warn("Discovery stayed local",err) end
		end)
	end
	function Social.WakeGift(id)
		pcall(function() messaging:PublishAsync(topic,{id=http:GenerateGUID(false),origin=origin,wake=id}) end)
	end
	function Social.GlobalAdmin(admin, command, args)
		if not isAdmin(admin) then return end
		local data = {id=http:GenerateGUID(false), origin=origin}
		local input = table.concat(args, " ", 2)
		if command == "/globalcrate" then
			data.crate=findCrateTier(input)
			if not data.crate then return "Unknown crate" end
		elseif command == "/globalevent" then
			data.event = input:lower():gsub("%s+", "")
			if not events[data.event] then return "Choose an event from the admin panel" end
		else
			if not input:find("%S") or #input > 180 then return "Enter a message up to 180 bytes" end
			local ok, filtered = pcall(function()
				return game:GetService("TextService"):FilterStringAsync(input, admin.UserId, Enum.TextFilterContext.PublicChat):GetNonChatStringForBroadcastAsync()
			end)
			if not ok or not filtered or filtered == "" then return "Filtering failed. Nothing sent." end
			data.text = filtered:gsub("[<>]", "")
		end
		local ok = pcall(function() messaging:PublishAsync(topic, data) end)
		if not ok then return "Global publish failed" end
		apply(data)
		if data.event=="collector" then return "Fresh Collector visit broadcast to all running servers" end
		if data.crate then return SNOW.CrateName(RARITIES[data.crate]) .. " giveaway broadcast to online servers" end
		return data.event and "Global event requested. Existing event restrictions still apply." or "Global message sent"
	end
end

do
	local service=Instance.new("RemoteFunction")
	service.Name="AdminRecipient"
	local selections={}
	local http=game:GetService("HttpService")
	local function reply(ok,msg) return {ok=ok,msg=msg} end
	Players.PlayerRemoving:Connect(function(p) selections[p]=nil end)
	service.OnServerInvoke=function(admin,action,input,token,requestId)
		if not isAdmin(admin) then return reply(false,"Admin only") end
		if action=="Christmas" then
			if input=="status" then
				return reply(true,"Christmas: "..SNOW.Xmas.Mode.." • "..(SNOW.Xmas.active() and "active" or "inactive").." • Dec 24 – Jan 3 Riga")
			end
			if (token~="server" and token~="global") or (input~="on" and input~="off" and input~="auto") then
				return reply(false,"Invalid Christmas setting.")
			end
			local ok=Social.Distribute({christmas=input},token=="global")
			return reply(ok,ok and ("Christmas "..input.." • "..token) or "Changed locally. Global broadcast failed.")
		end
		if action=="Milestone" then
			if (token~="server" and token~="global") or not Social.ValidMilestone(input) then
				return reply(false,"Invalid milestone request.")
			end
			if token=="server" then
				local message,ok=Social.MilestoneCommand(admin,input)
				return reply(ok,message)
			end
			if onCooldown("all"..admin.UserId,1) then return reply(false,"Wait a moment") end
			local ok=Social.Distribute({milestone=input},true)
			return reply(ok,ok and "Broadcast sent. Only servers with 3+ players qualify." or "Broadcast failed. Eligible local changes may have applied.")
		end
		if action=="History" or action=="GlobalHistory" then
			if onCooldown("history"..admin.UserId,2) then return reply(false,"Please wait two seconds.") end
			if action=="GlobalHistory" then return Social.ReadPurchases(nil) end
			local selection=selections[admin]
			if selection and selection.token==token and selection.id==input then
				return Social.ReadPurchases(input)
			end
			if type(input)=="number" and Players:GetPlayerByUserId(input) then return Social.ReadPurchases(input) end
			return reply(false,"Select a player or search again.")
		end
		if action=="GemPreview" then
			local g=Social.ParseGift(input)
			if not g or g.kind~="gem" then return reply(false,"Unknown gem or mutation. Nothing sent.") end
			return {ok=true,label=g.label}
		end
		if action=="Lookup" then
			if onCooldown("lookup"..admin.UserId,.35) then return reply(false,"Try again in a moment") end
			selections[admin]=nil
			if type(input)~="string" or #input>24 then return reply(false,"Enter a Roblox username") end
			local name=input:match("^%s*@?([%w_]+)%s*$")
			if not name then return reply(false,"Use a username, not a display name") end
			local ok,id,canonical=pcall(function()
				local id=Players:GetUserIdFromNameAsync(name)
				return id,Players:GetNameFromUserIdAsync(id)
			end)
			if not ok or not canonical then return reply(false,"Username not found or lookup unavailable") end
			local t={id=id,name=canonical,token=http:GenerateGUID(false)}
			selections[admin]=t
			return {ok=true,id=id,name=canonical,token=t.token,here=Players:GetPlayerByUserId(id)~=nil}
		end
		if token=="server" or token=="global" then
			local gift=Social.ParseGift(input)
			local key,mins
			if type(input)=="string" then key,mins=input:match("^/timed (Server%a+) (%d+)$") end
			mins=tonumber(mins)
			if (key=="ServerSpeed" or key=="ServerLuck" or key=="ServerMutation") and mins and mins>=1 and mins<=60 then
				if action=="Preview" then return {ok=true,label=key.." x2 for "..mins.." min"} end
				if action~="Send" or onCooldown("all"..admin.UserId,1) then return reply(false,"Wait a moment") end
				local ok=Social.Distribute({timed=key,minutes=mins},token=="global")
				return reply(true,ok and "Timed boost started" or "Local boost started. Global broadcast failed.")
			end
			if not gift then return reply(false,"Select one player for this action or check the amount.") end
			if action=="Preview" then return {ok=true,label=gift.label} end
			if action~="Send" or onCooldown("all"..admin.UserId,1) then return reply(false,"Wait a moment") end
			local ok=Social.Distribute({gift=gift},token=="global")
			return reply(true,not ok and "Sent locally only. Global broadcast failed." or token=="global" and "Broadcast sent to running servers" or "Sent to everyone here")
		end
		local t=selections[admin]
		if not t or t.token~=token then return reply(false,"Search for the player again") end
		if input=="/kick" or input=="/ban" or input=="/wipe" or input=="/unban" then
			if t.id==admin.UserId and (input=="/ban" or input=="/kick") then return reply(false,"Choose another player") end
			if action=="Preview" then return {ok=true,label=input:sub(2):upper().." across servers"} end
			if action~="Send" or t.busy or onCooldown("mod"..admin.UserId,1) then return reply(false,"Wait a moment") end
			t.busy=true
			local ok=true
			if input=="/wipe" then
				ok=SNOW.WipeSave("User_"..t.id)
				if ok then task.spawn(SNOW.ClearLeaderboards,t.id) end
			elseif input~="/kick" then
				ok=pcall(function()
					local bans=DataStoreService:GetDataStore("GemTycoon_Bans")
					if input=="/ban" then bans:SetAsync(tostring(t.id),true) else bans:RemoveAsync(tostring(t.id)) end
				end)
			end
			t.busy=false
			if not ok then return reply(false,"DataStore failed") end
			if input~="/unban" and not Social.Distribute({moderate=input,uid=t.id},true) then return reply(true,"Global disconnect failed. Check player status.") end
			return reply(true,"Processed "..input.." for @"..t.name)
		end
		local gift=Social.ParseGift(input)
		if not gift then return reply(false,"Check the name or amount. Only gifts can be sent globally.") end
		if action=="Preview" then return {ok=true,label=gift.label} end
		if action~="Send" or type(requestId)~="string" or #requestId~=36 then return reply(false,"Invalid gift") end
		if t.busy or onCooldown("sendgift"..admin.UserId,.4) then return reply(false,"Wait a moment") end
		t.busy=true
		local ok,msg=Social.Mail.enqueue(t.id,gift,requestId)
		t.busy=false
		if not ok then return reply(false,msg) end
		local p=Players:GetPlayerByUserId(t.id)
		if p then task.spawn(Social.Mail.read,p) end
		task.spawn(Social.WakeGift,t.id)
		return reply(true,"Queued "..gift.label.." for @"..t.name)
	end
	service.Parent=ReplicatedStorage
end

local function runAdminCommand(admin, message)
	if not isAdmin(admin) then return end
	local mode=message:lower():match("^/christmas%s+(%a+)%s*$")
	if mode=="on" or mode=="off" or mode=="auto" then
		Social.Distribute({christmas=mode},false)
		notify(admin,"Christmas "..mode.." on this server")
		return
	end
	if message:lower():match("^/milestone%s") or message:lower()=="/milestone" then
		local value=message:lower():match("^/milestone%s+([^%s]+)%s*$") or ""
		local messageText=Social.MilestoneCommand(admin,value)
		notify(admin,messageText)
		return
	end
	local args = string.split(message, " ")
	-- "/to <name or userId> /command ..." runs it for another player
	local player = admin
	if string.lower(args[1] or "") == "/to" then
		local key = string.lower(args[2] or "")
		player = nil
		for _, p in ipairs(Players:GetPlayers()) do
			if tostring(p.UserId) == key or string.lower(p.Name) == key or string.lower(p.DisplayName) == key then
				player = p
			end
		end
		if not player then
			notify(admin, "Player not found")
			return
		end
		table.remove(args, 1)
		table.remove(args, 1)
	end
	local command = string.lower(args[1] or "")
	local prof = profile[player]
	if not prof then return end
	local result

	if command=="/xmasgift" or command=="/resetxmas" or command=="/resetelf" then
		local res=command=="/xmasgift" and SNOW.Xmas.redeem(player,true)
			or SNOW.Xmas.reset(player,command=="/resetelf" and "elf" or "code")
		notify(admin,res.msg)
		if res.ok and player~=admin and command=="/xmasgift" then notify(player,res.msg) end
		return
	elseif command=="/nicelist" then
		result=player.Name..(prof.XmasNiceList2026 and " has earned the Nice List present." or " has not earned the Nice List present.")
	elseif command=="/xmaslights" then
		if not saveAllowed[player] or not cosmetics[player] then return end
		cosmetics[player].Owned.Lamp_Candy=true
		result=savePlayer(player) and "Candy Cane Lights unlocked" or "Candy Cane Lights unlocked (save pending)"
	elseif command=="/starterpack" then
		local gift=Social.ParseGift("/starterpack")
		local ok,reason=Social.ApplyGift(player,prof,gift,true)
		if not ok or reason then notify(admin,reason) return end
		if not savePlayer(player) then notify(admin,"Starter Pack granted in session. Save pending.") return end
		result=gift.label
	elseif command=="/unbox" or command=="/catalyst" or command=="/index" or command=="/cash" then
		local g=Social.ParseGift(table.concat(args," "))
		local amount=command=="/cash" and Social.Amount(args[2])
		if g then Social.ApplyGift(player,prof,g,true) result=g.label
		elseif amount and amount<0 then getStat(player,"Cash").Value+=amount result="Cash adjusted"
		else result="Check amount or command" end
	elseif command == "/gems" then
		getStat(player, "Gems").Value += tonumber(args[2]) or 0
		result = "Added gems"
	elseif command == "/crate" then
		local tier = findCrateTier(args[2])
		if tier then
			table.insert(prof.PendingCrates, {Rarity=tier,AdminGift=true})
			result = SNOW.CrateName(RARITIES[tier]) .. " queued for a workbench or stash"
		else
			result = "Unknown crate. Try /crate Mythic or /crate 6"
		end
	elseif command == "/gem" then
		local gift=Social.ParseGift(table.concat(args," "))
		if gift and gift.kind=="gem" then
			local _,reason=Social.ApplyGift(player,prof,gift,true)
			if reason then notify(admin,reason) return end
			result=gift.label.." queued for a stand or backpack"
		else
			notify(admin,"Unknown gem or mutation. Use the full gem name without spaces. Nothing sent.")
			return
		end
	elseif command == "/bloodmoon" then
		startBloodMoon()
		result = "Blood Moon started"
	elseif command == "/snowstorm" then
		SNOW.Start()
		result = "Snowstorm started"
	elseif command == "/highnoon" then
		SNOW.HN.Start()
		result = Social.AnyEventActive() and "High Noon started (or another event is running)" or "Couldn't start"
	elseif command == "/rain" then
		SNOW.Rain.Start()
		result = "Rain started (if no other event was running)"
	elseif command == "/collector" then
		Social.SpawnCollector(game:GetService("HttpService"):GenerateGUID(false))
		result="Collector spawned with fresh stock"
	elseif command == "/graveyard" then
		SNOW.Grave.Start()
		result = "Graveyard started (if no other event was running)"
	elseif command == "/serverluck" then
		Social.AddServerLuck(15 * 60)
		announceEvent:FireAllClients(player.Name, "2x luck for everyone for 15 minutes!", "ServerLuck")
		result = "Server luck started"
	elseif command == "/craterain" then
		Social.CrateRain()
		result = "Crate rain started"
	elseif command == "/lbrefresh" then
		if SNOW.RefreshLeaderboards then SNOW.RefreshLeaderboards() end
		result = "Leaderboards refreshing now"
	elseif command == "/resetspin" then
		prof.LastSpin = 0
		result = "Daily spin reset"
	elseif command == "/wipe" then
		-- Deletes this player's save and kicks them: they come back as a brand-new player.
		-- (Works on yourself too.) Robux purchases are kept (see SNOW.WipeSave). Takes them off
		-- the Earners and Prestige boards as well.
		saveAllowed[player] = nil -- so leaving doesn't write the old data back
		local ok = SNOW.WipeSave(keyFor(player),prof.RobuxSpent) -- keeps Robux purchases
		if ok and SNOW.ClearLeaderboards then SNOW.ClearLeaderboards(player.UserId) end
		if ok then
			player:Kick("Your save was wiped by an admin. Rejoin to start fresh.")
			result = "Wiped " .. player.Name .. "'s save"
		else
			saveAllowed[player] = true
			result = "Wipe failed (DataStore error), nothing changed"
		end
	elseif command == "/wipeid" then
		-- wipe someone who isn't in this server, by user ID
		local id = tonumber(args[2])
		if not id then
			result = "Usage: /wipeid <userId>"
		elseif Players:GetPlayerByUserId(id) then
			result = "They're in this server: pick them as the target and use Wipe save"
		else
			local ok = SNOW.WipeSave("User_" .. id) -- keeps Robux purchases
			if ok then
				if SNOW.ClearLeaderboards then SNOW.ClearLeaderboards(id) end
				Social.Distribute({moderate="/wipe",uid=id},true)
			end
			result = ok and ("Wiped the save of user " .. id)
				or "Wipe failed (DataStore error)"
		end
	elseif command == "/kick" then
		if player == admin then
			result = "Pick someone else to kick (use /to <name> /kick)"
		else
			player:Kick("You were kicked by an admin.")
			result = "Kicked"
		end
	elseif command == "/ban" then
		if player == admin then
			result = "You can't ban yourself"
		else
			pcall(function()
				DataStoreService:GetDataStore("GemTycoon_Bans"):SetAsync(tostring(player.UserId), true)
			end)
			player:Kick("You are banned from this game.")
			result = "Banned (unban with /unban " .. player.UserId .. ")"
		end
	elseif command == "/unban" then
		local id = tonumber(args[2])
		if id then
			pcall(function()
				DataStoreService:GetDataStore("GemTycoon_Bans"):RemoveAsync(tostring(id))
			end)
			result = "Unbanned " .. id
		else
			result = "Use /unban <userId>"
		end
	elseif command == "/tp" then
		-- teleports the admin TO the target
		local from, to = getRoot(admin), getRoot(player)
		if from and to and player ~= admin then
			from.CFrame = to.CFrame * CFrame.new(0, 0, 4)
			result = "Teleported to them"
		else
			result = "Pick someone else first"
		end
	elseif command == "/bring" then
		local from, to = getRoot(player), getRoot(admin)
		if from and to and player ~= admin then
			from.CFrame = to.CFrame * CFrame.new(0, 0, -4)
			result = "Brought them to you"
		else
			result = "Pick someone else first"
		end
	elseif command == "/spins" then
		-- extra spins on the Daily Spin wheel
		local amount = math.clamp(math.floor(tonumber(args[2]) or 1), 1, 100)
		prof.ExtraSpins = (prof.ExtraSpins or 0) + amount
		result = "+" .. amount .. " spins on the wheel (" .. prof.ExtraSpins .. " saved)"
	elseif command == "/globalevent" or command == "/globalmessage" or command == "/globalcrate" then
		notify(admin, Social.GlobalAdmin(admin, command, args))
		return
	elseif command == "/pass" or command == "/unpass" then
		local remove = command == "/unpass"
		local wanted = table.concat(args, " ", 2):lower()
		local changed = {}
		prof.AdminPasses = prof.AdminPasses or {}
		local base = plotOf[player]
		if remove and base and prof.AdminPasses.ExtraBench and (wanted == "all" or wanted == "extrabench" or wanted == "extra workbench") then
			for i in pairs(base.Benches) do
				if BENCHES.Kind[i] == "pass" then
					notify(admin, "Empty the extra workbench before removing this grant.")
					return
				end
			end
		end
		for key, pass in pairs(PASS_BY_KEY) do
			if wanted == "all" or key:lower() == wanted or (pass.Name or ""):lower() == wanted then
				if remove then
					if not prof.AdminPasses[key] then continue end
					prof.AdminPasses[key] = nil
				else
					prof.AdminPasses[key] = true
				end
				table.insert(changed, pass.Name or key)
			end
		end
		if #changed > 0 then
			if not remove then checkVipGem(player) end
			if plotOf[player] then refresh(plotOf[player]) end
			task.spawn(savePlayer, player)
			result = (remove and "Admin grant removed: " or "Gamepass given: ") .. table.concat(changed, ", ")
		else
			result = remove and "No matching admin grant. Gifts and legacy grants are protected." or "Unknown pass. Try /pass VIP or /pass all"
		end
	elseif command == "/gear" then
		-- "/gear SpeedCoil", "/gear Totem" (+1, max 5) or "/gear all"
		local given = SNOW.GiveGear(player, string.lower(args[2] or ""))
		if #given > 0 then
			result = "Gear given: " .. table.concat(given, ", ")
		else
			result = "Unknown gear. Try /gear SpeedCoil, GravityCoil, FusionCoil, Cloak, Totem or all"
		end
	elseif command == "/dropcrate" then
		-- drops a crate into the plaza like a normal drop (same price as a natural one)
		local tier = findCrateTier(args[2])
		if tier then
			spawnCrateAt(tier, randomCratePosition())
			result = SNOW.CrateName(RARITIES[tier]) .. " dropped in the plaza"
		else
			result = "Unknown crate. Try /dropcrate Mythic"
		end
	elseif command == "/resetobby" then
		prof.LastObby = 0
		result = "Obby reward cooldown reset"
	elseif command == "/title" then
		local wanted = string.lower(args[2] or "")
		local found
		for _, t in ipairs(titleHooks.TITLES or {}) do
			if string.lower(t.Id) == wanted or string.lower(t.Text) == wanted then found = t end
		end
		if found and found.Id~="Secret" and found.Id~="Trendsetter" then
			prof.Titles = prof.Titles or {}
			if prof.Titles[found.Id] then
				result = "Already has the " .. found.Text .. " title"
			else
				titleHooks.unlock(player,found.Id,false,true)
				result = "Gave the " .. found.Text .. " title"
			end
		else
			result = "Unknown title. Try /title GOAT"
		end
	elseif command == "/boost" then
		local ids = { luck = "Luck", speed = "Speed", lucky = "Clover", clover = "Clover", mutation="RMutation", xmas="XmasLuck" }
		local key = ids[string.lower(args[2] or "")]
		local minutes = tonumber(args[3]) or 10
		if key then
			prof.Boosts = prof.Boosts or {}
			prof.Boosts[key] = math.max(prof.Boosts[key] or 0, os.time()) + minutes * 60
			result = (key == "Clover" and "Lucky Charm" or key .. " Potion") .. " +" .. minutes .. " min"
		else
			result = "Use /boost luck 10, /boost speed 10 or /boost lucky 30"
		end
	elseif command == "/setprestige" then
		prof.Prestige = math.max(0, tonumber(args[2]) or 0)
		getStat(player, "Prestige").Value = prof.Prestige
		if plotOf[player] then
			Social.Prestigium(player,plotOf[player],false)
			refresh(plotOf[player])
		end
		result = "Prestige set to " .. prof.Prestige
	else
		result = "Commands: " .. ADMIN_HELP
	end
	if player ~= admin then
		notify(admin, player.DisplayName .. ": " .. result)
		notify(player, command == "/unpass" and result or "Admin gift: " .. result)
	else
		notify(player, result)
	end
end

-- Admin panel (AdminPanel LocalScript) sends the same commands through this remote.
-- The server still checks isAdmin, so nobody else can use it.
do
	local adminRemote = ReplicatedStorage:FindFirstChild("AdminCommand") or Instance.new("RemoteEvent")
	adminRemote.Name = "AdminCommand"
	adminRemote.Parent = ReplicatedStorage
	adminRemote.OnServerEvent:Connect(function(player, text)
		if typeof(text) == "string" and #text < 200 and isAdmin(player) then
			runAdminCommand(player, text)
		end
	end)
	local function mark(player)
		player:SetAttribute("IsAdmin", isAdmin(player) == true)
	end
	Players.PlayerAdded:Connect(mark)
	for _, player in ipairs(Players:GetPlayers()) do
		mark(player)
	end
end

-- Register the commands with Roblox chat (they aren't shown to other players)
task.spawn(function()
	local TextChatService = game:GetService("TextChatService")
	local folder = TextChatService:WaitForChild("TextChatCommands", 15)
	if folder then
		for _, name in ipairs({ "cash", "gems", "crate", "gem", "bloodmoon", "snowstorm", "highnoon", "graveyard", "collector", "rain", "serverluck", "craterain", "milestone", "resetspin", "resetobby", "boost", "title", "to", "setprestige", "starterpack", "admin", "spins", "pass", "unpass", "globalevent", "globalcrate", "globalmessage", "gear", "dropcrate", "kick", "ban", "unban", "tp", "bring", "wipe", "wipeid", "lbrefresh", "christmas", "xmasgift", "resetxmas", "resetelf", "nicelist", "xmaslights" }) do
			local cmd = Instance.new("TextChatCommand")
			cmd.Name = "Admin_" .. name
			cmd.PrimaryAlias = "/" .. name
			cmd.Parent = folder
			cmd.Triggered:Connect(function(textSource, text)
				local player = Players:GetPlayerByUserId(textSource.UserId)
				if player then
					runAdminCommand(player, text)
				end
			end)
		end
	end
end)

------------------------------------------------------------------
-- PLAYERS
------------------------------------------------------------------
local function setupPlayer(player)
	if player:FindFirstChild("Stats") then return end
	local stats = Instance.new("Folder")
	stats.Name = "Stats"
	stats.Parent = player

	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Parent = stats

	local gems = Instance.new("IntValue")
	gems.Name = "Gems"
	gems.Parent = stats

	local prestige = Instance.new("IntValue")
	prestige.Name = "Prestige"
	prestige.Parent = stats

	-- Player list: the same three numbers as short text (K, M, B, T, Qa...)
	do
		local board = Instance.new("Folder")
		board.Name = "leaderstats"
		local SUFFIX = { "K", "M", "B", "T", "Qa", "Qi", "Sx" }
		local function short(n)
			if n < 1000 then return tostring(math.floor(n)) end
			local k = math.min(math.floor(math.log10(n) / 3), #SUFFIX)
			local v = n / 10 ^ (k * 3)
			local text = v >= 100 and tostring(math.floor(v)) or v >= 10 and string.format("%.1f", v) or string.format("%.2f", v)
			text = text:gsub("%.?0+$", "")
			return text .. SUFFIX[k]
		end
		for _, real in ipairs({ cash, gems, prestige }) do
			local shown = Instance.new("StringValue")
			shown.Name = real.Name
			shown.Value = short(real.Value)
			shown.Parent = board
			real.Changed:Connect(function(v)
				shown.Value = short(v)
			end)
		end
		board.Parent = player
	end

	-- Empty until the save loads (so the shop works even if loading fails)
	cosmetics[player] = { Owned = {}, Equipped = {}, Picked = false, Redeemed = {} }
	profile[player] = { LastSpin = 0, VipFromSpin = false, VipGemGiven = false, GroupRewardClaimed = false,
		PendingGems = {}, PendingCrates = {}, ExtraSpins = 0, InstantUnboxCredits = 0, GiftedPasses = {}, Prestige = 0,
		Found = {}, CollectionClaimed = {}, Streak = 0, Steals = 0, TotalEarned = 0, TutorialDone = false,
		Titles = {}, Playtime = 0 }

	-- Dying or respawning drops what you carry (stolen loot goes back)
	player.CharacterRemoving:Connect(function()
		dropCarry(player)
	end)

	-- Replace only the floating name. Preserve health bar behavior and cloak hiding.
	local function customName(character)
		local hum = character:WaitForChild("Humanoid", 10)
		if hum then
			Social.RestoreSpeed(player)
			hum.NameDisplayDistance = 0
			if not player:GetAttribute("Invisible") then
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.Subject
			end
		end
	end
	player.CharacterAdded:Connect(customName)
	if player.Character then task.spawn(customName, player.Character) end

	-- Everyone gets a Stick each time they spawn
	player.CharacterAdded:Connect(function(character)
		character.ChildAdded:Connect(function(tool)
			if tool:IsA("Tool") and player:GetAttribute("CrateCarryMode") then
				task.defer(function()
					if tool.Parent==character and player:GetAttribute("CrateCarryMode") then tool.Parent=player:FindFirstChildOfClass("Backpack") end
				end)
			end
		end)
		-- Keep new body parts / accessories in the right collision group
		character.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") then
				d.CollisionGroup = ownerGroupFor(player)
			end
		end)
		-- Dying (or resetting) sends stolen loot back right away, not when you respawn
		local hum = character:WaitForChild("Humanoid", 5)
		if hum then
			hum.Died:Connect(function()
				if carrying[player] then dropCarry(player) end
			end)
		end
		task.wait(0.1)
		applyOwnerGroup(player)
		giveStick(player)
		-- Respawn at your own base
		local plot = plotOf[player]
		local root = character:FindFirstChild("HumanoidRootPart")
		if plot and root then
			root.CFrame = plot.SpawnCFrame
		end
	end)
	if player.Character then
		giveStick(player)
	end

	task.spawn(loadPlayer, player)
	task.spawn(Social.RecordInvite,player)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	Social.PendingSales[player]=nil
	Social.Mail.stop(player)
	dropCarry(player)
	savePlayer(player, true)
	local plot = plotOf[player]
	if plot then
		releasePlot(plot)
	end
	pendingPaid[player] = nil
	savedPlot[player] = nil
	dataLoaded[player] = nil
	saveAllowed[player] = nil
	cosmetics[player] = nil
	profile[player] = nil
	vipPass[player] = nil
	passOwned[player] = nil
	pendingInstant[player] = nil
	pendingGift[player] = nil
	paidRandomRestricted[player] = nil
	groupMember[player] = nil
	cooldowns[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(savePlayer, player)
			task.spawn(Social.Mail.read,player)
			task.spawn(Social.ReadInvites,player)
		end
	end
end)

game:BindToClose(function()
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			savePlayer(player, true)
			pending -= 1
		end)
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait()
	end
end)
