--[[
	Gem Tycoon: when you open a crate, a reel of that crate's items spins and lands on what
	you got (like the Daily Spin). Secrets get a big flash.
	The server decides the gem first; this is just the show.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local catalogValue = ReplicatedStorage:WaitForChild("GemCatalog")

local DARK = Color3.fromRGB(22, 20, 28)
local GOLD = Color3.fromRGB(255, 205, 70)
local SECRET_COLORS = { Mini = Color3.fromRGB(255, 215, 120), Secret = Color3.new(1, 1, 1),
	Ultra = Color3.fromRGB(110, 220, 255), Mega = Color3.fromRGB(255, 50, 50) }
local SECRET_NAMES = { Mini = "MINI SECRET", Secret = "SECRET", Ultra = "ULTRA SECRET", Mega = "MEGA SECRET" }

local gui = Instance.new("ScreenGui")
gui.Name = "UnboxReel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(o, r) local c = Instance.new("UICorner") c.CornerRadius = UDim.new(0, r) c.Parent = o end
local function short(n)
	n = math.floor(n or 0)
	for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then return string.format("%.1f", n / s[1]):gsub("%.0$", "") .. s[2] end
	end
	return tostring(n)
end

local queue, busy = {}, false

local function play(data)
	local ok, catalog = pcall(function() return HttpService:JSONDecode(catalogValue.Value) end)
	if not ok then return end
	local crate = catalog.Crates[data.Rarity]
	if not crate then return end
	local crateColor = Color3.fromHex(crate.Color)

	local popup = Instance.new("Frame")
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.6)
	popup.Size = UDim2.fromOffset(580, 196)
	popup.BackgroundColor3 = DARK
	popup.BackgroundTransparency = 0.05
	popup.Parent = gui
	corner(popup, 14)
	local outline = Instance.new("UIStroke")
	outline.Color = crateColor
	outline.Thickness = 3
	outline.Parent = popup

	local title = Instance.new("TextLabel")
	title.Position = UDim2.fromOffset(0, 6)
	title.Size = UDim2.new(1, 0, 0, 28)
	title.BackgroundTransparency = 1
	title.Text = string.upper(crate.Name) .. " CRATE"
	title.TextColor3 = crateColor
	title.Font = Enum.Font.GothamBlack
	title.TextSize = 22
	title.Parent = popup

	local TILE = 120
	local window = Instance.new("Frame")
	window.Position = UDim2.fromOffset(16, 40)
	window.Size = UDim2.new(1, -32, 0, 86)
	window.BackgroundColor3 = Color3.fromRGB(12, 10, 16)
	window.ClipsDescendants = true
	window.Parent = popup
	corner(window, 10)
	local strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(0, TILE * 40, 1, 0)
	strip.Parent = window
	local marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.Position = UDim2.fromScale(0.5, 0)
	marker.Size = UDim2.new(0, 4, 1, 0)
	marker.BackgroundColor3 = GOLD
	marker.BorderSizePixel = 0
	marker.ZIndex = 5
	marker.Parent = window

	-- weighted random filler from the crate's items, with an occasional secret tease
	local function randomTile()
		if #crate.Secrets > 0 and math.random() < 0.04 then
			local s = crate.Secrets[math.random(#crate.Secrets)]
			return "???", SECRET_COLORS[s.Kind] or Color3.new(1, 1, 1), SECRET_NAMES[s.Kind] or "SECRET"
		end
		local roll, item = math.random(), crate.Items[#crate.Items]
		for _, it in ipairs(crate.Items) do
			roll -= it.Chance
			if roll <= 0 then item = it break end
		end
		return item.Name, Color3.fromHex(item.Color), item.Tier and string.upper(item.Tier) or nil
	end
	local TARGET = 34
	for i = 1, 40 do
		local name, color, sub
		if i == TARGET then
			name = data.Name
			color = data.Secret and (SECRET_COLORS[data.Secret] or Color3.new(1, 1, 1)) or Color3.fromHex(data.Color)
			sub = data.Secret and SECRET_NAMES[data.Secret] or (data.Tier and string.upper(data.Tier))
		else
			name, color, sub = randomTile()
		end
		local tile = Instance.new("Frame")
		tile.Position = UDim2.fromOffset((i - 1) * TILE + 4, 6)
		tile.Size = UDim2.new(0, TILE - 8, 1, -12)
		tile.BackgroundColor3 = Color3.fromRGB(32, 29, 40)
		tile.Parent = strip
		corner(tile, 8)
		local s = Instance.new("UIStroke")
		s.Color = color
		s.Thickness = 2
		s.Transparency = 0.4
		s.Parent = tile
		local n = Instance.new("TextLabel")
		n.Position = UDim2.fromOffset(4, 8)
		n.Size = UDim2.new(1, -8, 0, 36)
		n.BackgroundTransparency = 1
		n.Text = name
		n.TextColor3 = color
		n.Font = Enum.Font.GothamBlack
		n.TextScaled = true
		n.TextWrapped = true
		n.Parent = tile
		if sub then
			local t = Instance.new("TextLabel")
			t.AnchorPoint = Vector2.new(0, 1)
			t.Position = UDim2.new(0, 4, 1, -6)
			t.Size = UDim2.new(1, -8, 0, 16)
			t.BackgroundTransparency = 1
			t.Text = sub
			t.TextColor3 = Color3.fromRGB(170, 170, 180)
			t.Font = Enum.Font.GothamBold
			t.TextScaled = true
			t.Parent = tile
		end
	end

	local result = Instance.new("TextLabel")
	result.Position = UDim2.fromOffset(0, 132)
	result.Size = UDim2.new(1, 0, 0, 56)
	result.BackgroundTransparency = 1
	result.Text = ""
	result.RichText = true
	result.TextColor3 = Color3.new(1, 1, 1)
	result.Font = Enum.Font.GothamBlack
	result.TextSize = 20
	result.Parent = popup

	-- spin: land on the target tile, stopping at a random spot inside it
	local center = window.AbsoluteSize.X / 2
	local landing = (TARGET - 1) * TILE + TILE / 2 + math.random(-TILE * 0.3, TILE * 0.3)
	strip.Position = UDim2.fromOffset(0, 0)
	-- slow and tense: a long crawl past the last few tiles. Rarer crates spin a little longer.
	-- If several are waiting (e.g. Auto Open), they spin faster so they don't pile up.
	local spinTime = (data.Rarity and data.Rarity >= 5) and 4.5 or 4 -- whole popup ~5.5-6 s with the result + fade
	if #queue >= 2 then spinTime = 3 end
	local tween = TweenService:Create(strip, TweenInfo.new(spinTime, Enum.EasingStyle.Quint, Enum.EasingDirection.Out),
		{ Position = UDim2.fromOffset(center - landing, 0) })
	tween:Play()
	-- tick sounds while it rolls
	task.spawn(function()
		local last = 0
		while tween.PlaybackState == Enum.PlaybackState.Playing do
			local idx = math.floor((center - strip.Position.X.Offset) / TILE)
			if idx ~= last then
				last = idx
				local tick = Instance.new("Sound")
				tick.SoundId = "rbxasset://sounds/button.wav"
				tick.Volume = 0.25
				tick.Parent = gui
				tick:Play()
				game:GetService("Debris"):AddItem(tick, 1)
			end
			task.wait()
		end
	end)
	tween.Completed:Wait()

	local color = data.Secret and (SECRET_COLORS[data.Secret] or Color3.new(1, 1, 1)) or Color3.fromHex(data.Color)
	local mutation = data.Mutation and ('<font color="#ffc850">' .. data.Mutation .. "</font> ") or ""
	result.Text = mutation .. '<font color="#' .. color:ToHex() .. '">' .. data.Name .. "</font>"
		.. '  <font color="#8ce68c" size="16">$' .. short(data.Income) .. "/s</font>"
	local win = Instance.new("Sound")
	win.SoundId = "rbxasset://sounds/electronicpingshort.wav"
	win.Volume = 0.8
	win.Parent = gui
	win:Play()
	game:GetService("Debris"):AddItem(win, 2)

	if data.Secret then
		-- the big moment: flash, outline pulse, bigger text
		outline.Color = color
		title.Text = (SECRET_NAMES[data.Secret] or "SECRET") .. "!!!"
		title.TextColor3 = color
		local flash = Instance.new("Frame")
		flash.Size = UDim2.fromScale(1, 1)
		flash.BackgroundColor3 = color
		flash.BackgroundTransparency = 0.3
		flash.ZIndex = 20
		flash.Parent = gui
		TweenService:Create(flash, TweenInfo.new(1.5), { BackgroundTransparency = 1 }):Play()
		game:GetService("Debris"):AddItem(flash, 1.6)
		for k = 1, 3 do
			local s = Instance.new("Sound")
			s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
			s.PlaybackSpeed = 1 + k * 0.2
			s.Volume = 1
			s.Parent = gui
			s:Play()
			game:GetService("Debris"):AddItem(s, 2)
			task.wait(0.15)
		end
		task.wait(3)
	else
		task.wait(1.2)
	end
	TweenService:Create(popup, TweenInfo.new(0.3), { BackgroundTransparency = 1 }):Play()
	task.wait(0.3)
	popup:Destroy()
end

shopEvent.OnClientEvent:Connect(function(kind, data)
	if kind ~= "UnboxReel" or type(data) ~= "table" then return end
	table.insert(queue, data)
	if busy then return end
	busy = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		local ok, err = pcall(play, item)
		if not ok then warn("Unbox reel failed:", err) end
		if item.RevealToken then shopEvent:FireServer("ReelFinished", item.RevealToken) end
	end
	busy = false
end)
