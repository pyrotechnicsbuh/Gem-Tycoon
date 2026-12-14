--[[
	Gem Tycoon: the Robux Store catalog. Shared by the server (GemTycoonMain, which grants
	purchases in ProcessReceipt) and the Store tab in the Menu (GemIndexUI).

	TO SELL SOMETHING: create a Developer Product on Creator Hub (Monetization > Developer Products)
	with the Price below, and paste its ID into ProductId. Items with ProductId = 0 are hidden.
	Price here is only shown in the store; the real price is whatever you set on Creator Hub.
]]

local Store = {}

-- Top of the store. Each player can buy it once.
Store.StarterPack = {
	Key = "Starter", Name = "Starter Pack", ProductId = 3744892498, Price = 49,
	Cash = 2500, Gems = 200, FusionCoil = true, -- the Fusion Coil from here is kept forever
	Crate = 4, CrateSeconds = 30,                          -- an Epic crate that opens in 30 seconds
	Items = { "$2,500 Cash", "200 Gems", "Fusion Coil (kept forever!)", "Epic Crate (opens in 30s)" },
}

-- Store Mythics are ready instantly. Unopened purchases fill benches, stash and then the saved queue.
-- Better than normal: 3x mutation chance and 20x secret chance.
Store.Mythic = {
	Rarity = 6, MutationMult = 3, SecretMult = 20,
	Packs = {
		{ Key = "Mythic1",  Count = 1,  ProductId = 3744893756, Price = 299 },
		{ Key = "Mythic3",  Count = 3,  ProductId = 3744893776, Price = 749 },
		{ Key = "Mythic5",  Count = 5,  ProductId = 3744893796, Price = 1199 },
		{ Key = "Mythic10", Count = 10, ProductId = 3744893819, Price = 2199 },
	},
}

-- Money: Cash worth this many minutes of your current income (never less than Min).
Store.Cash = {
	{ Key = "Cash1", Name = "Pile of Cash",     ProductId = 3744868475, Price = 49,  IncomeMinutes = 15,  Min = 10000 },
	{ Key = "Cash2", Name = "Bag of Cash",      ProductId = 3744868490, Price = 149, IncomeMinutes = 60,  Min = 50000 },
	{ Key = "Cash3", Name = "Vault of Cash",    ProductId = 3744868508, Price = 399, IncomeMinutes = 240, Min = 250000 },
	{ Key = "Cash4", Name = "Mountain of Cash", ProductId = 3744868526, Price = 999, IncomeMinutes = 720, Min = 1000000 },
}

-- Fixed currency amounts. Gameplay multipliers never modify purchases.
Store.Gems = {
	{ Key = "Gems1", Name = "Handful of Gems", ProductId = 3746002473, IconId = 137952318001205, Price = 29, Amount = 500 },
	{ Key = "Gems2", Name = "Bag of Gems", ProductId = 3746002493, IconId = 137963053380623, Price = 99, Amount = 2500 },
	{ Key = "Gems3", Name = "Chest of Gems", ProductId = 3746002496, IconId = 127173112868217, Price = 299, Amount = 10000 },
	{ Key = "Gems4", Name = "Vault of Gems", ProductId = 3746002500, IconId = 124150394327889, Price = 649, Amount = 25000 },
	{ Key = "Gems5", Name = "Mountain of Gems", ProductId = 3746002505, IconId = 93406227911730, Price = 1199, Amount = 50000 },
}

-- Robux potions: stronger than the Cash Shop ones and stack with them. Time adds up (max 2 hours).
Store.Potions = {
	{ Key = "PotLuck",     Boost = "RLuck",     Name = "Super Luck Potion", Desc = "+2x luck on every crate",   ProductId = 3744868546, Price = 49, Minutes = 30 },
	{ Key = "PotSpeed",    Boost = "RSpeed",    Name = "Super Speed Potion", Desc = "Crates open 40% faster",   ProductId = 3744868563, Price = 49, Minutes = 30 },
	{ Key = "PotMutation", Boost = "RMutation", Name = "Mutation Potion",    Desc = "2x mutation chance",        ProductId = 3744868578, Price = 49, Minutes = 30 },
}
Store.PotionMaxMinutes = 120
-- what each potion does (the server reads these)
Store.PotionLuck = 2          -- RLuck: +2x luck
Store.PotionSpeed = 0.40      -- RSpeed: 40% faster unboxing
Store.PotionMutation = 2      -- RMutation: x2 mutation chance

-- [productId] = { Kind = ..., Item = ... }, built from the lists above
Store.ByProduct = {}
local function add(kind, item)
	if item.ProductId and item.ProductId ~= 0 then
		Store.ByProduct[item.ProductId] = { Kind = kind, Item = item }
	end
end
add("Starter", Store.StarterPack)
for _, p in ipairs(Store.Mythic.Packs) do add("Mythic", p) end
for _, c in ipairs(Store.Cash) do add("Cash", c) end
for _, pack in ipairs(Store.Gems) do
	if pack.ProductId > 0 then
		assert(not Store.ByProduct[pack.ProductId], "Duplicate Gem product ID")
		add("Gems", pack)
	end
end
for _, p in ipairs(Store.Potions) do add("Potion", p) end

return Store
