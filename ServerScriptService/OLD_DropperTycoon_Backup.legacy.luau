--[[
	GEM TYCOON - Part 1 (v2): one upgradeable tycoon per player
	------------------------------------------------------------
	Put this in ServerScriptService as a Script.
	It builds a round floating island with 6 tycoon plots in a ring.
	The middle of the island is left open for the gem fields (later part).

	Each player claims ONE plot, then upgrades it from the inside:
	more droppers, a gem upgrader, faster droppers, and tier upgrades
	(Silver -> Gold -> Sapphire -> Emerald -> Diamond) that raise gem value
	and recolor the building.

	It also removes the default Baseplate and SpawnLocation.
]]

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local DataStoreService = game:GetService("DataStoreService")

------------------------------------------------------------------
-- SETTINGS (safe to change these numbers)
------------------------------------------------------------------
local PLOT_COUNT = 6
local PLOT_RADIUS = 115          -- how far plots are from the island center
local BASE_GEM_VALUE = 5         -- a Silver gem is worth this much
local DROP_EVERY = 2             -- seconds between drops
local FAST_DROP_EVERY = 1.2      -- seconds between drops after "Faster Droppers"
local CONVEYOR_SPEED = 12
local GEM_LIFETIME = 30          -- seconds before a stuck gem disappears
local DATASTORE_NAME = "GemTycoon_v1" -- change this to wipe everyone's progress
local AUTOSAVE_EVERY = 60        -- seconds between automatic saves

local TIERS = {
	{ Name = "Silver",   Color = Color3.fromRGB(190, 190, 200), Multiplier = 1,   Price = 0 },
	{ Name = "Gold",     Color = Color3.fromRGB(235, 195, 70),  Multiplier = 4,   Price = 3000 },
	{ Name = "Sapphire", Color = Color3.fromRGB(60, 120, 235),  Multiplier = 15,  Price = 25000 },
	{ Name = "Emerald",  Color = Color3.fromRGB(50, 200, 110),  Multiplier = 50,  Price = 150000 },
	{ Name = "Diamond",  Color = Color3.fromRGB(170, 240, 255), Multiplier = 200, Price = 1000000 },
}

-- Buttons inside the tycoon. "Requires" = must own that first.
local UPGRADES = {
	{ Id = "Dropper2", Label = "Dropper #2",       Price = 100,  Slot = 1 },
	{ Id = "Dropper3", Label = "Dropper #3",       Price = 400,  Slot = 2, Requires = "Dropper2" },
	{ Id = "Dropper4", Label = "Dropper #4",       Price = 1200, Slot = 3, Requires = "Dropper3" },
	{ Id = "Upgrader", Label = "Gem Upgrader x2",  Price = 2000, Slot = 4, Requires = "Dropper2" },
	{ Id = "FastDrop", Label = "Faster Droppers",  Price = 2500, Slot = 5, Requires = "Dropper4" },
}
local TIER_BUTTON_SLOT = 6

------------------------------------------------------------------
-- HELPERS
------------------------------------------------------------------
local RED = Color3.fromRGB(220, 60, 60)

local function formatNumber(n)
	local s = tostring(math.floor(n))
	local formatted = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if formatted:sub(1, 1) == "," then
		formatted = formatted:sub(2)
	end
	return formatted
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

local function getCash(player)
	local stats = player:FindFirstChild("leaderstats")
	return stats and stats:FindFirstChild("Cash")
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
	Size = Vector3.new(4, 320, 320),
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

------------------------------------------------------------------
-- PLOTS
------------------------------------------------------------------
local plots = {}
local plotOf = {} -- [player] = their plot
local savedPlot = {}   -- [player] = { TierIndex, Owned } from their save, applied when they claim
local dataLoaded = {}  -- [player] = true once loading finished (they can claim)
local saveAllowed = {} -- [player] = true only if loading worked (never overwrite a save we couldn't read)

local function refreshSign(plot)
	if plot.Owner then
		plot.SignLabel.Text = string.format(
			"%s's Tycoon\n%s tier\nUncollected: $%s",
			plot.Owner.Name, TIERS[plot.TierIndex].Name, formatNumber(plot.Stored)
		)
	else
		plot.SignLabel.Text = "Empty plot\nStep on the green pad to claim"
	end
end

local function setDoor(plot, open)
	plot.DoorOpen = open
	plot.Door.CanCollide = not open
	plot.Door.Transparency = open and 0.8 or 0
	for _, label in ipairs(plot.DoorLabels) do
		label.Text = open and "Door: OPEN" or "Door: CLOSED"
	end
end

-- Updates everything you can see in a plot to match its state
local function refresh(plot)
	local tier = TIERS[plot.TierIndex]
	local claimed = plot.Owner ~= nil

	for _, wall in ipairs(plot.Walls) do
		wall.Color = tier.Color
	end
	plot.Collector.Color = tier.Color

	for i, dropper in ipairs(plot.Droppers) do
		setShown(dropper, claimed and (i == 1 or plot.Owned["Dropper" .. i] == true))
	end
	setShown(plot.Upgrader, claimed and plot.Owned.Upgrader == true, 0.5)
	plot.DropEvery = plot.Owned.FastDrop and FAST_DROP_EVERY or DROP_EVERY

	for _, up in ipairs(UPGRADES) do
		local available = claimed
			and not plot.Owned[up.Id]
			and (up.Requires == nil or plot.Owned[up.Requires] == true)
		setShown(plot.Buttons[up.Id], available)
	end

	local nextTier = TIERS[plot.TierIndex + 1]
	setShown(plot.TierButton, claimed and nextTier ~= nil)
	if nextTier then
		plot.TierLabel.Text = "Upgrade to " .. nextTier.Name .. "\n$" .. formatNumber(nextTier.Price)
	end

	setShown(plot.ClaimPad, not claimed)
	refreshSign(plot)
end

local function releasePlot(plot)
	if plot.Owner then
		plotOf[plot.Owner] = nil
	end
	plot.Owner = nil
	plot.Owned = {}
	plot.TierIndex = 1
	plot.Stored = 0
	for _, child in ipairs(plot.Model:GetChildren()) do
		if child.Name == "Gem" then
			child:Destroy()
		end
	end
	setDoor(plot, true)
	refresh(plot)
end

local function dropGem(plot, dropperIndex)
	local tier = TIERS[plot.TierIndex]
	local gem = Instance.new("Part")
	gem.Name = "Gem"
	gem.Size = Vector3.new(1.2, 1.2, 1.2)
	gem.Color = tier.Color
	gem.Material = Enum.Material.Neon
	gem.Position = plot.DropPoints[dropperIndex]
	gem:SetAttribute("Value", BASE_GEM_VALUE * tier.Multiplier)
	gem.Parent = plot.Model
	gem:SetNetworkOwner(nil)
	Debris:AddItem(gem, GEM_LIFETIME)
end

-- Owner pays for something. Returns true if it worked.
local function tryBuy(plot, player, price, button)
	if not player or player ~= plot.Owner then return false end
	if onCooldown(button, 0.5) then return false end
	local cash = getCash(player)
	if not cash then return false end
	if cash.Value < price then
		flash(button, RED)
		return false
	end
	cash.Value -= price
	return true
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

	local W, D, H = 60, 50, 12  -- width, depth, wall height
	local wallY = 1 + H / 2
	local gap = 8               -- door width
	local segW = (W - gap) / 2

	local model = Instance.new("Model")
	model.Name = "Plot" .. index
	model.Parent = world

	local plot = {
		Index = index,
		Model = model,
		Owner = nil,
		Stored = 0,
		TierIndex = 1,
		Owned = {},
		DropEvery = DROP_EVERY,
		Walls = {},
		Droppers = {},
		DropPoints = {},
		Buttons = {},
	}

	-- Floor and walls
	makePart({ Name = "Floor", Size = Vector3.new(W, 1, D), CFrame = at(0, 0.5, 0),
		Color = Color3.fromRGB(120, 120, 125), Material = Enum.Material.Concrete, Parent = model })

	local function wall(name, size, cf)
		local w = makePart({ Name = name, Size = size, CFrame = cf, Parent = model })
		table.insert(plot.Walls, w)
	end
	wall("BackWall",   Vector3.new(W, H, 1),    at(0, wallY, D / 2))
	wall("LeftWall",   Vector3.new(1, H, D),    at(-W / 2, wallY, 0))
	wall("RightWall",  Vector3.new(1, H, D),    at(W / 2, wallY, 0))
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
		Color = Color3.fromRGB(60, 220, 90), Material = Enum.Material.Neon, Parent = model })
	addLabel(plot.ClaimPad, "CLAIM TYCOON")

	local doorBtnOut = makePart({ Name = "DoorButtonOutside", Size = Vector3.new(4, 0.4, 4), CFrame = at(8, 0.2, -D / 2 - 6),
		Color = RED, Material = Enum.Material.Neon, Parent = model })

	-- Inside: conveyor line along the back
	local conveyor = makePart({ Name = "Conveyor", Size = Vector3.new(43, 1, 6), CFrame = at(-3.5, 1.5, 10),
		Color = Color3.fromRGB(30, 30, 30), Material = Enum.Material.DiamondPlate, Parent = model })
	conveyor.AssemblyLinearVelocity = base.RightVector * CONVEYOR_SPEED

	makePart({ Name = "RailA", Size = Vector3.new(43, 1, 0.5), CFrame = at(-3.5, 2.5, 6.75),
		Color = Color3.fromRGB(60, 60, 65), Parent = model })
	makePart({ Name = "RailB", Size = Vector3.new(43, 1, 0.5), CFrame = at(-3.5, 2.5, 13.25),
		Color = Color3.fromRGB(60, 60, 65), Parent = model })

	plot.Collector = makePart({ Name = "Collector", Size = Vector3.new(5, 1, 6), CFrame = at(20.5, 1.5, 10),
		Material = Enum.Material.Neon, Parent = model })

	for i, x in ipairs({ -20, -12, -4, 4 }) do
		plot.Droppers[i] = makePart({ Name = "Dropper" .. i, Size = Vector3.new(4, 4, 4), CFrame = at(x, 9, 10),
			Color = Color3.fromRGB(50, 50, 55), Material = Enum.Material.Metal, Parent = model })
		plot.DropPoints[i] = at(x, 6, 10).Position
	end

	plot.Upgrader = makePart({ Name = "Upgrader", Size = Vector3.new(1, 5, 6), CFrame = at(12, 4.5, 10),
		Color = Color3.fromRGB(180, 80, 255), Material = Enum.Material.Neon, CanCollide = false, Parent = model })

	local collectPad = makePart({ Name = "CollectPad", Size = Vector3.new(6, 0.4, 6), CFrame = at(22, 1.2, -8),
		Color = Color3.fromRGB(255, 210, 60), Material = Enum.Material.Neon, Parent = model })
	addLabel(collectPad, "COLLECT CASH")

	local doorBtnIn = makePart({ Name = "DoorButtonInside", Size = Vector3.new(4, 0.4, 4), CFrame = at(8, 1.2, -D / 2 + 4),
		Color = RED, Material = Enum.Material.Neon, Parent = model })

	plot.DoorLabels = { addLabel(doorBtnOut, "Door: OPEN"), addLabel(doorBtnIn, "Door: OPEN") }

	-- Upgrade buttons in a row near the front
	local function slotCFrame(slot)
		return at(-24 + (slot - 1) * 8, 1.2, -10)
	end

	for _, up in ipairs(UPGRADES) do
		local button = makePart({ Name = "Buy_" .. up.Id, Size = Vector3.new(5, 0.4, 5), CFrame = slotCFrame(up.Slot),
			Color = Color3.fromRGB(60, 220, 90), Material = Enum.Material.Neon, Parent = model })
		addLabel(button, up.Label .. "\n$" .. formatNumber(up.Price))
		plot.Buttons[up.Id] = button

		button.Touched:Connect(function(hit)
			if not button.CanTouch or plot.Owned[up.Id] then return end
			if up.Requires and not plot.Owned[up.Requires] then return end
			if tryBuy(plot, getPlayerFromHit(hit), up.Price, button) then
				plot.Owned[up.Id] = true
				refresh(plot)
			end
		end)
	end

	plot.TierButton = makePart({ Name = "Buy_Tier", Size = Vector3.new(5, 0.4, 5), CFrame = slotCFrame(TIER_BUTTON_SLOT),
		Color = Color3.fromRGB(255, 140, 40), Material = Enum.Material.Neon, Parent = model })
	plot.TierLabel = addLabel(plot.TierButton, "")

	plot.TierButton.Touched:Connect(function(hit)
		local nextTier = TIERS[plot.TierIndex + 1]
		if not plot.TierButton.CanTouch or not nextTier then return end
		if tryBuy(plot, getPlayerFromHit(hit), nextTier.Price, plot.TierButton) then
			plot.TierIndex += 1
			refresh(plot)
		end
	end)

	-- Claiming
	plot.ClaimPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or plot.Owner or plotOf[player] then return end
		if not dataLoaded[player] then return end -- wait until their save has loaded
		if onCooldown(player, 1) then return end
		local saved = savedPlot[player]
		plot.Owner = player
		plot.Owned = {}
		plot.TierIndex = 1
		if saved then
			plot.TierIndex = math.clamp(saved.TierIndex or 1, 1, #TIERS)
			for id, owned in pairs(saved.Owned or {}) do
				plot.Owned[id] = owned
			end
		end
		plot.Stored = 0
		plotOf[player] = plot
		refresh(plot)
	end)

	-- Gems hitting the upgrader get doubled once
	plot.Upgrader.Touched:Connect(function(hit)
		if hit.Name ~= "Gem" or not plot.Owned.Upgrader then return end
		if hit:GetAttribute("Upgraded") then return end
		local value = hit:GetAttribute("Value")
		if not value then return end
		hit:SetAttribute("Value", value * 2)
		hit:SetAttribute("Upgraded", true)
		hit.Color = hit.Color:Lerp(Color3.new(1, 1, 1), 0.5)
	end)

	-- Gems reaching the collector
	plot.Collector.Touched:Connect(function(hit)
		if hit.Name ~= "Gem" then return end
		local value = hit:GetAttribute("Value")
		if not value then return end
		hit:SetAttribute("Value", nil)
		hit:Destroy()
		if plot.Owner then
			plot.Stored += value
			refreshSign(plot)
		end
	end)

	-- Collecting cash (owner only for now; stealing comes later)
	collectPad.Touched:Connect(function(hit)
		local player = getPlayerFromHit(hit)
		if not player or player ~= plot.Owner or plot.Stored <= 0 then return end
		local cash = getCash(player)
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
		setDoor(plot, not plot.DoorOpen)
	end
	doorBtnOut.Touched:Connect(onDoorButton)
	doorBtnIn.Touched:Connect(onDoorButton)

	-- Dropper loop
	task.spawn(function()
		while model.Parent do
			task.wait(plot.DropEvery)
			if plot.Owner then
				for i = 1, #plot.Droppers do
					if i == 1 or plot.Owned["Dropper" .. i] then
						dropGem(plot, i)
					end
				end
			end
		end
	end)

	setDoor(plot, true)
	refresh(plot)
	return plot
end

for i = 1, PLOT_COUNT do
	plots[i] = buildPlot(i)
end

------------------------------------------------------------------
-- PLAYERS
------------------------------------------------------------------
------------------------------------------------------------------
-- SAVING (Part 2)
-- Saves: cash (+ any uncollected cash), tier, and bought upgrades.
-- Your plot is restored when you claim any empty plot.
------------------------------------------------------------------
local store = DataStoreService:GetDataStore(DATASTORE_NAME)

local function keyFor(player)
	return "User_" .. player.UserId
end

-- Try a DataStore call a few times before giving up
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

local function loadPlayer(player)
	local ok, data = retry(function()
		return store:GetAsync(keyFor(player))
	end)
	if not player.Parent then return end -- left while loading

	if ok then
		data = data or {}
		local cash = getCash(player)
		if cash then
			cash.Value = data.Cash or 0
		end
		savedPlot[player] = { TierIndex = data.TierIndex or 1, Owned = data.Owned or {} }
		saveAllowed[player] = true
		print("[GemTycoon] Loaded " .. player.Name .. ": $" .. formatNumber(data.Cash or 0))
	else
		warn("[GemTycoon] Could not load " .. player.Name .. "'s data. Progress will NOT be saved this session.")
	end
	dataLoaded[player] = true
end

local function savePlayer(player)
	if not saveAllowed[player] then return end
	local cash = getCash(player)
	if not cash then return end

	local plot = plotOf[player]
	local saved = savedPlot[player] or {}
	local data = {
		Cash = cash.Value + (plot and plot.Stored or 0),
		TierIndex = plot and plot.TierIndex or saved.TierIndex or 1,
		Owned = plot and plot.Owned or saved.Owned or {},
	}
	local userId = player.UserId

	local ok = retry(function()
		return store:UpdateAsync(keyFor(player), function()
			return data, { userId }
		end)
	end)
	if ok then
		print("[GemTycoon] Saved " .. player.Name .. ": $" .. formatNumber(data.Cash) .. ", " .. TIERS[data.TierIndex].Name .. " tier")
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
	cash.Value = 0
	cash.Parent = stats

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
	savedPlot[player] = nil
	dataLoaded[player] = nil
	saveAllowed[player] = nil
	cooldowns[player] = nil
end)

-- Autosave so a crash doesn't lose much
task.spawn(function()
	while true do
		task.wait(AUTOSAVE_EVERY)
		for _, player in ipairs(Players:GetPlayers()) do
			task.spawn(savePlayer, player)
		end
	end
end)

-- When the server shuts down (or you press Stop in Studio), save everyone first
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
