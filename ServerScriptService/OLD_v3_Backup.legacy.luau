--[[
	GEM TYCOON - v3: crates, workbenches and display stands
	------------------------------------------------------------
	- Crates fall from the sky in the middle of the island. Hold E to pick one up.
	- Carry it to the Workbench in your base. It unboxes over a timer.
	- Opening it gives Gems (currency) and a collectible gem that goes on a display stand.
	- Gems on stands earn Cash every second. Collect it on the yellow pad.
	- Cash buys more stands. Gems buy a second workbench and faster unboxing.
	- Everything saves.
	Stealing gems from other bases comes in the next part.
]]

local Players = game:GetService("Players")
local DataStoreService = game:GetService("DataStoreService")

------------------------------------------------------------------
-- SETTINGS (safe to change these numbers)
------------------------------------------------------------------
local PLOT_COUNT = 6
local PLOT_RADIUS = 175           -- how far bases are from the island center
local ISLAND_SIZE = 500           -- island diameter

local CRATE_EVERY = 30            -- seconds between crate drops
local MAX_CRATES = 4              -- max crates lying around at once
local CRATE_SPAWN_RADIUS = 100    -- crates land within this distance of the center
local CRATE_DESPAWN = 90          -- seconds before an untouched crate disappears

local LOCK_DURATION = 90          -- seconds a locked door stays locked
local LOCK_COOLDOWN = 30          -- seconds after it unlocks before you can lock again

local START_STANDS = 3
local STAND_PRICES = { 500, 2000, 8000, 30000, 100000 } -- Cash for stands #4 to #8
local WORKBENCH2_PRICE = 100      -- Gems
local FAST_UNBOX_PRICE = 300      -- Gems
local FAST_UNBOX_MULT = 0.5       -- Faster Unboxing halves the timer
local SELL_MULT = 30              -- selling a gem pays this many seconds of its income

local DATASTORE_NAME = "GemTycoon_v3" -- change this to wipe everyone's progress
local AUTOSAVE_EVERY = 60

local RARITIES = {
	{ Name = "Common",    Color = Color3.fromRGB(200, 200, 200), Weight = 60, UnboxTime = 20,  GemReward = 5 },
	{ Name = "Rare",      Color = Color3.fromRGB(70, 140, 255),  Weight = 25, UnboxTime = 45,  GemReward = 15 },
	{ Name = "Epic",      Color = Color3.fromRGB(170, 80, 255),  Weight = 12, UnboxTime = 90,  GemReward = 50 },
	{ Name = "Legendary", Color = Color3.fromRGB(255, 190, 40),  Weight = 3,  UnboxTime = 180, GemReward = 200 },
}

-- Collectible gems. Income = Cash per second while on a stand.
local GEMS = {
	Quartz   = { Rarity = 1, Income = 2,   Color = Color3.fromRGB(240, 240, 250) },
	Amethyst = { Rarity = 1, Income = 3,   Color = Color3.fromRGB(160, 90, 220) },
	Topaz    = { Rarity = 2, Income = 8,   Color = Color3.fromRGB(255, 170, 60) },
	Sapphire = { Rarity = 2, Income = 12,  Color = Color3.fromRGB(40, 90, 230) },
	Emerald  = { Rarity = 3, Income = 35,  Color = Color3.fromRGB(40, 200, 100) },
	Ruby     = { Rarity = 3, Income = 50,  Color = Color3.fromRGB(220, 30, 50) },
	Diamond  = { Rarity = 4, Income = 200, Color = Color3.fromRGB(190, 245, 255) },
	VoidOpal = { Rarity = 4, Income = 350, Color = Color3.fromRGB(60, 20, 90), DisplayName = "Void Opal" },
}

-- Mutations multiply a gem's income. Chance is per gem unboxed.
local MUTATIONS = {
	{ Name = "Rainbow", Chance = 0.01, Mult = 5 },
	{ Name = "Golden",  Chance = 0.08, Mult = 2 },
}

------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------
local RED = Color3.fromRGB(220, 60, 60)
local GREEN = Color3.fromRGB(60, 220, 90)

local function formatNumber(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
end

local function formatTime(seconds)
	seconds = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

local function makePart(props)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		p.Shape = props.Shape
	end
	for key, value in pairs(props) do
		if key ~= "Parent" and key ~= "Shape" then
			p[key] = value
		end
	end
	p.Parent = props.Parent
	return p
end

local function addLabel(part, text, width, height, offsetY)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(width or 150, height or 45)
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

local function makePrompt(parent, actionText, holdDuration)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = actionText
	prompt.HoldDuration = holdDuration or 0.3
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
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

local function getStat(player, name)
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild(name)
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
-- GEM ROLLING
------------------------------------------------------------------
local GEMS_BY_RARITY = {}
for id, def in pairs(GEMS) do
	GEMS_BY_RARITY[def.Rarity] = GEMS_BY_RARITY[def.Rarity] or {}
	table.insert(GEMS_BY_RARITY[def.Rarity], id)
end

local MUTATION_MULT = {}
for _, m in ipairs(MUTATIONS) do
	MUTATION_MULT[m.Name] = m.Mult
end

local function rollCrateRarity()
	local total = 0
	for _, r in ipairs(RARITIES) do
		total += r.Weight
	end
	local roll = math.random() * total
	for i, r in ipairs(RARITIES) do
		roll -= r.Weight
		if roll <= 0 then
			return i
		end
	end
	return 1
end

local function rollGem(rarity)
	local pool = GEMS_BY_RARITY[rarity]
	local id = pool[math.random(#pool)]
	local mutation = nil
	local roll = math.random()
	local acc = 0
	for _, m in ipairs(MUTATIONS) do
		acc += m.Chance
		if roll < acc then
			mutation = m.Name
			break
		end
	end
	return { Id = id, Mutation = mutation }
end

local function gemIncome(gem)
	local def = GEMS[gem.Id]
	if not def then
		return 0
	end
	return def.Income * (gem.Mutation and MUTATION_MULT[gem.Mutation] or 1)
end

local function gemName(gem)
	local def = GEMS[gem.Id]
	local name = def.DisplayName or gem.Id
	if gem.Mutation then
		name = gem.Mutation .. " " .. name
	end
	return name
end

------------------------------------------------------------------
-- CLEAN UP OLD STUFF AND BUILD THE ISLAND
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

local spawnPad = Instance.new("SpawnLocation")
spawnPad.Anchored = true
spawnPad.Size = Vector3.new(12, 1, 12)
spawnPad.Position = Vector3.new(0, 0.5, 0)
spawnPad.Parent = world

makePart({
	Name = "Plaza",
	Shape = Enum.PartType.Cylinder,
	Size = Vector3.new(0.4, 44, 44),
	CFrame = CFrame.new(0, 0.2, 0) * CFrame.Angles(0, 0, math.rad(90)),
	Color = Color3.fromRGB(150, 150, 155),
	Material = Enum.Material.Slate,
	Parent = world,
})

local cratesFolder = Instance.new("Folder")
cratesFolder.Name = "Crates"
cratesFolder.Parent = world

------------------------------------------------------------------
-- PLOTS
------------------------------------------------------------------
local plots = {}
local plotOf = {}      -- [player] = their plot
local carrying = {}    -- [player] = { Rarity = n, Part = crate }
local savedPlot = {}   -- [player] = saved plot data, applied when they claim
local dataLoaded = {}  -- [player] = true once loading finished (they can claim)
local saveAllowed = {} -- [player] = true only if loading worked

local function plotIncome(plot)
	local total = 0
	for i = 1, plot.Stands do
		local gem = plot.StandGems[i]
		if gem then
			total += gemIncome(gem)
		end
	end
	return total
end

local function benchCount(plot)
	return plot.Upgrades.Workbench2 and 2 or 1
end

local function unboxTime(plot, rarity)
	local t = RARITIES[rarity].UnboxTime
	if plot.Upgrades.FastUnbox then
		t *= FAST_UNBOX_MULT
	end
	return math.floor(t)
end

local function firstFreeStand(plot)
	for i = 1, plot.Stands do
		if not plot.StandGems[i] then
			return i
		end
	end
	return nil
end

local function refreshSign(plot)
	if plot.Owner then
		plot.SignLabel.Text = string.format(
			"%s's Base\n$%s/s\nUncollected: $%s",
			plot.Owner.Name, formatNumber(plotIncome(plot)), formatNumber(plot.Stored)
		)
	else
		plot.SignLabel.Text = "Empty base\nStep on the green pad to claim"
	end
end

-- Doors lock for LOCK_DURATION, then open by themselves and can't be
-- locked again for LOCK_COOLDOWN. That gap is the window for thieves.
local function updateDoor(plot)
	local now = os.time()
	local locked = plot.LockedUntil > now
	plot.Door.CanCollide = locked
	plot.Door.Transparency = locked and 0 or 0.8
	plot.Door.Color = locked and Color3.fromRGB(170, 40, 40) or Color3.fromRGB(110, 70, 40)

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
	plot.LockedUntil = now + LOCK_DURATION
	plot.LockCooldownUntil = now + LOCK_DURATION + LOCK_COOLDOWN
	updateDoor(plot)
end

-- Draws (or removes) the gem sitting on stand i
local function showStandGem(plot, i)
	local old = plot.StandVisuals[i]
	if old then
		old:Destroy()
		plot.StandVisuals[i] = nil
	end

	local stand = plot.StandParts[i]
	local prompt = plot.StandPrompts[i]
	local gem = plot.StandGems[i]
	if not gem or not plot.Owner or i > plot.Stands then
		prompt.Enabled = false
		return
	end

	local def = GEMS[gem.Id]
	local size = def.Rarity == 4 and 2.4 or 1.8
	local visual = makePart({
		Name = "GemDisplay",
		Size = Vector3.new(size, size, size),
		CFrame = stand.CFrame * CFrame.new(0, 3, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		Color = def.Color,
		Material = Enum.Material.Neon,
		CanCollide = false,
		Parent = plot.Model,
	})

	if gem.Mutation == "Golden" then
		visual.Color = def.Color:Lerp(Color3.fromRGB(255, 200, 40), 0.6)
		local sparkles = Instance.new("Sparkles")
		sparkles.SparkleColor = Color3.fromRGB(255, 210, 60)
		sparkles.Parent = visual
	elseif gem.Mutation == "Rainbow" then
		local particles = Instance.new("ParticleEmitter")
		particles.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 0, 0)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 255, 0)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(0, 200, 255)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(200, 0, 255)),
		})
		particles.Rate = 20
		particles.Lifetime = NumberRange.new(1)
		particles.Speed = NumberRange.new(2)
		particles.LightEmission = 1
		particles.Parent = visual
	end

	local label = addLabel(visual, gemName(gem) .. "\n$" .. formatNumber(gemIncome(gem)) .. "/s", 180, 45, 2.5)
	label.TextColor3 = RARITIES[def.Rarity].Color
	plot.StandVisuals[i] = visual

	prompt.ObjectText = gemName(gem)
	prompt.ActionText = "Sell ($" .. formatNumber(gemIncome(gem) * SELL_MULT) .. ")"
	prompt.Enabled = true
end

-- Updates workbench i: visibility, crate on top, timer text, prompt text
local function updateBench(plot, i)
	local bench = plot.BenchParts[i]
	local prompt = plot.BenchPrompts[i]
	local label = plot.BenchLabels[i]
	local state = plot.Benches[i]
	local shown = plot.Owner ~= nil and i <= benchCount(plot)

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
			plot.BenchCrates[i] = crateVisual
		end
		crateVisual.Color = RARITIES[state.Rarity].Color
	elseif crateVisual then
		crateVisual:Destroy()
		plot.BenchCrates[i] = nil
	end

	if not shown then
		prompt.Enabled = false
		return
	end
	prompt.Enabled = true

	if not state then
		label.Text = "Workbench " .. i .. "\nBring a crate here"
		prompt.ActionText = "Place crate"
		return
	end

	local rarity = RARITIES[state.Rarity]
	local left = state.EndsAt - os.time()
	if left > 0 then
		label.Text = rarity.Name .. " crate\nUnboxing: " .. formatTime(left)
		prompt.ActionText = "Unboxing..."
	elseif firstFreeStand(plot) then
		label.Text = rarity.Name .. " crate\nREADY!"
		prompt.ActionText = "Open crate"
	else
		label.Text = rarity.Name .. " crate READY\nNeed a free stand!"
		prompt.ActionText = "Open crate"
	end
end

local function refresh(plot)
	local claimed = plot.Owner ~= nil

	for _, trim in ipairs(plot.Trims) do
		trim.Color = claimed and Color3.fromRGB(255, 200, 60) or Color3.fromRGB(150, 150, 160)
	end

	for i, stand in ipairs(plot.StandParts) do
		local shown = claimed and i <= plot.Stands
		setShown(stand, shown)
		stand.CanCollide = shown
		showStandGem(plot, i)
	end
	for i = 1, #plot.BenchParts do
		updateBench(plot, i)
	end

	local nextPrice = STAND_PRICES[plot.Stands - START_STANDS + 1]
	setShown(plot.StandButton, claimed and nextPrice ~= nil)
	if nextPrice then
		plot.StandButtonLabel.Text = "Display Stand #" .. (plot.Stands + 1) .. "\n$" .. formatNumber(nextPrice)
	end
	setShown(plot.BenchButton, claimed and not plot.Upgrades.Workbench2)
	setShown(plot.FastButton, claimed and not plot.Upgrades.FastUnbox)
	setShown(plot.ClaimPad, not claimed)
	refreshSign(plot)
end

local function resetPlotState(plot)
	plot.Stored = 0
	plot.Stands = START_STANDS
	plot.Upgrades = {}
	plot.StandGems = {}
	plot.Benches = {}
	plot.LockedUntil = 0
	plot.LockCooldownUntil = 0
end

local function releasePlot(plot)
	if plot.Owner then
		plotOf[plot.Owner] = nil
	end
	plot.Owner = nil
	resetPlotState(plot)
	updateDoor(plot)
	refresh(plot)
end

-- Owner pays for something. Returns true if it worked.
local function tryBuy(plot, player, statName, price, button)
	if not player or player ~= plot.Owner then return false end
	if onCooldown(button, 0.5) then return false end
	local stat = getStat(player, statName)
	if not stat then return false end
	if stat.Value < price then
		flash(button, RED)
		return false
	end
	stat.Value -= price
	return true
end

local function onBench(plot, i, player)
	if player ~= plot.Owner or i > benchCount(plot) then return end
	local state = plot.Benches[i]

	if not state then
		-- Place the crate you're carrying
		local carry = carrying[player]
		if not carry then return end
		carrying[player] = nil
		if carry.Part then
			carry.Part:Destroy()
		end
		plot.Benches[i] = { Rarity = carry.Rarity, EndsAt = os.time() + unboxTime(plot, carry.Rarity) }
		updateBench(plot, i)
		return
	end

	if os.time() < state.EndsAt then return end

	-- Open it
	local slot = firstFreeStand(plot)
	if not slot then return end
	local gems = getStat(player, "Gems")
	if gems then
		gems.Value += RARITIES[state.Rarity].GemReward
	end
	plot.StandGems[slot] = rollGem(state.Rarity)
	plot.Benches[i] = nil
	showStandGem(plot, slot)
	updateBench(plot, i)
	refreshSign(plot)
end

local function buildPlot(index)
	-- Place the plot on a ring, facing the island center.
	-- In "local" coordinates: -Z is the front (door side, toward the center).
	local angle = (index - 1) * (2 * math.pi / PLOT_COUNT)
	local position = Vector3.new(math.cos(angle) * PLOT_RADIUS, 0, math.sin(angle) * PLOT_RADIUS)
	local base = CFrame.lookAt(position, Vector3.new(0, 0, 0))
	local function at(x, y, z)
		return base * CFrame.new(x, y, z)
	end

	local W, D, H = 60, 50, 12
	local wallY = 1 + H / 2
	local gap = 8
	local segW = (W - gap) / 2
	local wallColor = Color3.fromRGB(90, 110, 140)

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model.Parent = world

	local plot = {
		Index = index,
		Model = model,
		Owner = nil,
		StandParts = {},
		StandPrompts = {},
		StandVisuals = {},
		BenchParts = {},
		BenchPrompts = {},
		BenchLabels = {},
		BenchCrates = {},
	}
	resetPlotState(plot)

	-- Foundation, floor and a stone path to the center plaza
	makePart({ Name = "Foundation", Size = Vector3.new(W + 6, 0.8, D + 6), CFrame = at(0, 0.4, 0),
		Color = Color3.fromRGB(70, 70, 78), Material = Enum.Material.Slate, Parent = model })
	makePart({ Name = "Floor", Size = Vector3.new(W, 1, D), CFrame = at(0, 0.5, 0),
		Color = Color3.fromRGB(120, 120, 125), Material = Enum.Material.Concrete, Parent = model })

	local pathStart = D / 2 + 3
	local pathEnd = PLOT_RADIUS - 22
	makePart({ Name = "Path", Size = Vector3.new(8, 0.3, pathEnd - pathStart), CFrame = at(0, 0.15, -(pathStart + pathEnd) / 2),
		Color = Color3.fromRGB(140, 135, 125), Material = Enum.Material.Cobblestone, Parent = model })

	-- Walls with a trim on top (trim turns gold when the base is claimed)
	plot.Trims = {}
	local function wall(name, size, cf)
		makePart({ Name = name, Size = size, CFrame = cf, Color = wallColor, Material = Enum.Material.Brick, Parent = model })
		local trim = makePart({ Name = name .. "Trim", Size = Vector3.new(size.X + 0.6, 1, size.Z + 0.6),
			CFrame = cf * CFrame.new(0, size.Y / 2 + 0.5, 0), Material = Enum.Material.SmoothPlastic, Parent = model })
		table.insert(plot.Trims, trim)
	end
	wall("BackWall", Vector3.new(W, H, 1), at(0, wallY, D / 2))
	wall("LeftWall", Vector3.new(1, H, D), at(-W / 2, wallY, 0))
	wall("RightWall", Vector3.new(1, H, D), at(W / 2, wallY, 0))
	wall("FrontWallL", Vector3.new(segW, H, 1), at(-(gap / 2 + segW / 2), wallY, -D / 2))
	wall("FrontWallR", Vector3.new(segW, H, 1), at(gap / 2 + segW / 2, wallY, -D / 2))

	plot.Door = makePart({ Name = "Door", Size = Vector3.new(gap, H, 1), CFrame = at(0, wallY, -D / 2),
		Color = Color3.fromRGB(110, 70, 40), Material = Enum.Material.Wood, Parent = model })

	-- Sign above the door
	local sign = makePart({ Name = "Sign", Size = Vector3.new(1, 1, 1), CFrame = at(0, 1 + H + 2, -D / 2),
		Transparency = 1, CanCollide = false, Parent = model })
	plot.SignLabel = addLabel(sign, "", 300, 90, 2)
	sign.BillboardGui.MaxDistance = 150

	-- Outside: claim pad and door button
	plot.ClaimPad = makePart({ Name = "ClaimPad", Size = Vector3.new(6, 0.4, 6), CFrame = at(-8, 0.2, -D / 2 - 6),
		Color = GREEN, Material = Enum.Material.Neon, Parent = model })
	addLabel(plot.ClaimPad, "CLAIM BASE")

	local doorBtnOut = makePart({ Name = "DoorButtonOutside", Size = Vector3.new(4, 0.4, 4), CFrame = at(8, 0.2, -D / 2 - 6),
		Color = RED, Material = Enum.Material.Neon, Parent = model })

	-- Inside: door button and collect pad
	local doorBtnIn = makePart({ Name = "DoorButtonInside", Size = Vector3.new(4, 0.4, 4), CFrame = at(8, 1.2, -D / 2 + 4),
		Color = RED, Material = Enum.Material.Neon, Parent = model })
	plot.DoorLabels = { addLabel(doorBtnOut, "Door: OPEN"), addLabel(doorBtnIn, "Door: OPEN") }

	local collectPad = makePart({ Name = "CollectPad", Size = Vector3.new(6, 0.4, 6), CFrame = at(20, 1.2, -8),
		Color = Color3.fromRGB(255, 210, 60), Material = Enum.Material.Neon, Parent = model })
	addLabel(collectPad, "COLLECT CASH")

	-- Display stands (8 spots, you start with START_STANDS)
	local standSpots = { { -22, 4 }, { -14, 4 }, { -6, 4 }, { 2, 4 }, { -22, -6 }, { -14, -6 }, { -6, -6 }, { 2, -6 } }
	for i, spot in ipairs(standSpots) do
		local stand = makePart({ Name = "Stand" .. i, Size = Vector3.new(4, 3, 4), CFrame = at(spot[1], 2.5, spot[2]),
			Color = Color3.fromRGB(70, 70, 80), Material = Enum.Material.Marble, Parent = model })
		local prompt = makePrompt(stand, "Sell", 1)
		prompt.MaxActivationDistance = 8
		prompt.Enabled = false
		plot.StandParts[i] = stand
		plot.StandPrompts[i] = prompt

		prompt.Triggered:Connect(function(player)
			local gem = plot.StandGems[i]
			if not gem or player ~= plot.Owner then return end -- stealing comes later
			local cash = getStat(player, "Cash")
			if not cash then return end
			cash.Value += gemIncome(gem) * SELL_MULT
			plot.StandGems[i] = nil
			showStandGem(plot, i)
			refreshSign(plot)
		end)
	end

	-- Workbenches along the back wall (second one is an upgrade)
	for i, x in ipairs({ -12, 12 }) do
		local bench = makePart({ Name = "Workbench" .. i, Size = Vector3.new(8, 3, 5), CFrame = at(x, 2.5, 18),
			Color = Color3.fromRGB(120, 80, 45), Material = Enum.Material.WoodPlanks, Parent = model })
		plot.BenchParts[i] = bench
		plot.BenchLabels[i] = addLabel(bench, "", 200, 50, 5)
		plot.BenchPrompts[i] = makePrompt(bench, "Place crate", 0.3)
		plot.BenchPrompts[i].Triggered:Connect(function(player)
			onBench(plot, i, player)
		end)
	end

	-- Upgrade buttons near the front
	local function makeButton(name, x, text)
		local button = makePart({ Name = name, Size = Vector3.new(5, 0.4, 5), CFrame = at(x, 1.2, -16),
			Color = GREEN, Material = Enum.Material.Neon, Parent = model })
		return button, addLabel(button, text or "")
	end
	plot.StandButton, plot.StandButtonLabel = makeButton("Buy_Stand", -24)
	plot.BenchButton = makeButton("Buy_Workbench2", -17, "Workbench #2\n" .. WORKBENCH2_PRICE .. " Gems")
	plot.FastButton = makeButton("Buy_FastUnbox", -10, "Faster Unboxing\n" .. FAST_UNBOX_PRICE .. " Gems")
	plot.BenchButton.Color = Color3.fromRGB(80, 200, 255)
	plot.FastButton.Color = Color3.fromRGB(80, 200, 255)

	plot.StandButton.Touched:Connect(function(hit)
		if not plot.StandButton.CanTouch then return end
		local price = STAND_PRICES[plot.Stands - START_STANDS + 1]
		if not price then return end
		if tryBuy(plot, getPlayerFromHit(hit), "Cash", price, plot.StandButton) then
			plot.Stands += 1
			refresh(plot)
		end
	end)

	plot.BenchButton.Touched:Connect(function(hit)
		if not plot.BenchButton.CanTouch or plot.Upgrades.Workbench2 then return end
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

	-- Claiming
	plot.ClaimPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or plot.Owner or plotOf[player] then return end
		if not dataLoaded[player] then return end -- wait until their save has loaded
		if onCooldown(player, 1) then return end

		resetPlotState(plot)
		local saved = savedPlot[player]
		if saved then
			plot.Stands = math.clamp(saved.Stands or START_STANDS, START_STANDS, START_STANDS + #STAND_PRICES)
			for key, value in pairs(saved.Upgrades or {}) do
				plot.Upgrades[key] = value
			end
			for _, g in ipairs(saved.StandGems or {}) do
				if GEMS[g.Id] and g.Slot and g.Slot >= 1 and g.Slot <= #plot.StandParts then
					plot.StandGems[g.Slot] = { Id = g.Id, Mutation = g.Mutation }
				end
			end
			for _, b in ipairs(saved.Benches or {}) do
				if RARITIES[b.Rarity] and b.Slot and b.Slot >= 1 and b.Slot <= #plot.BenchParts then
					plot.Benches[b.Slot] = { Rarity = b.Rarity, EndsAt = b.EndsAt or 0 }
				end
			end
		end

		plot.Owner = player
		plotOf[player] = plot
		refresh(plot)
	end)

	-- Collecting cash (owner only)
	collectPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or player ~= plot.Owner or plot.Stored <= 0 then return end
		local cash = getStat(player, "Cash")
		if not cash then return end
		cash.Value += plot.Stored
		plot.Stored = 0
		refreshSign(plot)
	end)

	-- Door buttons (owner only)
	local function onDoorButton(hit)
		local player = getPlayerFromHit(hit)
		if not player or player ~= plot.Owner then return end
		if onCooldown(plot, 1) then return end
		if plot.LockedUntil > os.time() then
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

-- Every second: stands earn cash, signs and workbench timers update
task.spawn(function()
	while true do
		task.wait(1)
		for _, plot in ipairs(plots) do
			if plot.Owner then
				plot.Stored += plotIncome(plot)
				refreshSign(plot)
				updateDoor(plot)
				for i = 1, #plot.BenchParts do
					updateBench(plot, i)
				end
			end
		end
	end
end)

------------------------------------------------------------------
-- CRATES
------------------------------------------------------------------
local function spawnCrate()
	local rarity = rollCrateRarity()
	local r = RARITIES[rarity]
	local angle = math.random() * 2 * math.pi
	local distance = 15 + math.random() * (CRATE_SPAWN_RADIUS - 15)

	local crate = makePart({
		Name = "Crate",
		Size = Vector3.new(3, 3, 3),
		Position = Vector3.new(math.cos(angle) * distance, 80, math.sin(angle) * distance),
		Color = r.Color,
		Material = Enum.Material.WoodPlanks,
		Anchored = false,
		Parent = cratesFolder,
	})
	local label = addLabel(crate, r.Name .. " Crate", 150, 35, 3)
	label.TextColor3 = r.Color

	local prompt = makePrompt(crate, "Pick up", 0.5)
	prompt.ObjectText = r.Name .. " Crate"
	prompt.Triggered:Connect(function(player)
		if carrying[player] or crate:GetAttribute("Taken") then return end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root then return end

		crate:SetAttribute("Taken", true)
		prompt:Destroy()
		crate.CanCollide = false
		crate.Massless = true
		crate.CFrame = root.CFrame * CFrame.new(0, 4.5, 0)
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = root
		weld.Part1 = crate
		weld.Parent = crate
		crate.Parent = character
		carrying[player] = { Rarity = rarity, Part = crate }
	end)

	task.delay(CRATE_DESPAWN, function()
		if crate.Parent == cratesFolder then
			crate:Destroy()
		end
	end)
end

task.spawn(function()
	spawnCrate()
	spawnCrate()
	while true do
		task.wait(CRATE_EVERY)
		if #cratesFolder:GetChildren() < MAX_CRATES then
			spawnCrate()
		end
	end
end)

------------------------------------------------------------------
-- SAVING
------------------------------------------------------------------
local store = DataStoreService:GetDataStore(DATASTORE_NAME)

local function keyFor(player)
	return "User_" .. player.UserId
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
			table.insert(standGems, { Slot = slot, Id = gem.Id, Mutation = gem.Mutation })
		end
	end
	for slot = 1, #plot.BenchParts do
		local bench = plot.Benches[slot]
		if bench then
			table.insert(benches, { Slot = slot, Rarity = bench.Rarity, EndsAt = bench.EndsAt })
		end
	end
	for key, value in pairs(plot.Upgrades) do
		upgrades[key] = value
	end
	return { Stands = plot.Stands, Upgrades = upgrades, StandGems = standGems, Benches = benches }
end

local function loadPlayer(player)
	local ok, data = retry(function()
		return store:GetAsync(keyFor(player))
	end)
	if not player.Parent then return end

	if ok then
		data = data or {}
		getStat(player, "Cash").Value = data.Cash or 0
		getStat(player, "Gems").Value = data.Gems or 0
		savedPlot[player] = data.Plot
		saveAllowed[player] = true
		print("[GemTycoon] Loaded " .. player.Name .. ": $" .. formatNumber(data.Cash or 0) .. ", " .. formatNumber(data.Gems or 0) .. " gems")
	else
		warn("[GemTycoon] Could not load " .. player.Name .. "'s data. Progress will NOT be saved this session.")
	end
	dataLoaded[player] = true
end

local function savePlayer(player)
	if not saveAllowed[player] then return end
	local cash = getStat(player, "Cash")
	local gems = getStat(player, "Gems")
	if not cash or not gems then return end

	local plot = plotOf[player]
	local data = {
		Cash = cash.Value + (plot and plot.Stored or 0),
		Gems = gems.Value,
		Plot = plot and serializePlot(plot) or savedPlot[player],
	}
	local userId = player.UserId

	local ok = retry(function()
		return store:UpdateAsync(keyFor(player), function()
			return data, { userId }
		end)
	end)
	if ok then
		print("[GemTycoon] Saved " .. player.Name .. ": $" .. formatNumber(data.Cash) .. ", " .. formatNumber(data.Gems) .. " gems")
	end
end

------------------------------------------------------------------
-- PLAYERS
------------------------------------------------------------------
local function setupPlayer(player)
	if player:FindFirstChild("leaderstats") then return end
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	stats.Parent = player

	local cash = Instance.new("IntValue")
	cash.Name = "Cash"
	cash.Parent = stats

	local gems = Instance.new("IntValue")
	gems.Name = "Gems"
	gems.Parent = stats

	-- Dying or respawning drops whatever crate you were carrying
	player.CharacterRemoving:Connect(function()
		carrying[player] = nil
	end)

	task.spawn(loadPlayer, player)
end

Players.PlayerAdded:Connect(setupPlayer)
for _, player in ipairs(Players:GetPlayers()) do
	setupPlayer(player)
end

Players.PlayerRemoving:Connect(function(player)
	savePlayer(player)
	local plot = plotOf[player]
	if plot then
		releasePlot(plot)
	end
	carrying[player] = nil
	savedPlot[player] = nil
	dataLoaded[player] = nil
	saveAllowed[player] = nil
	cooldowns[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(savePlayer, player)
		end
	end
end)

game:BindToClose(function()
	local pending = 0
	for _, player in ipairs(Players:GetPlayers()) do
		pending += 1
		task.spawn(function()
			savePlayer(player)
			pending -= 1
		end)
	end
	local start = os.clock()
	while pending > 0 and os.clock() - start < 25 do
		task.wait()
	end
end)
