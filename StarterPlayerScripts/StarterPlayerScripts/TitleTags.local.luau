--[[
	Gem Tycoon: titles above players' heads.
	The server sets each player's "Title" attribute; this draws it with its style:
	  Plain   - one colour
	  Gold    - shining gold (VIP)
	  Money   - green and gold shimmer (Rich)
	  Rainbow - cycling rainbow (RARE HUNTER)
	  Blood   - pulsing red and black (Blood Moon)
	  Storm   - black storm clouds with lightning flashes (Creator)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local catalog = {}
local catalogValue = ReplicatedStorage:WaitForChild("TitleCatalog")
local function loadCatalog()
	local ok, list = pcall(function()
		return HttpService:JSONDecode(catalogValue.Value)
	end)
	if ok and list then
		catalog = {}
		for _, t in ipairs(list) do
			catalog[t.Id] = t
		end
	end
end
loadCatalog()

local function seq(...)
	local colors = { ... }
	local points = {}
	for i, c in ipairs(colors) do
		table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
	end
	return ColorSequence.new(points)
end

local STYLES = {
	Collector={Colors=seq(Color3.fromHex("171320"),Color3.fromHex("59446E"),Color3.fromHex("E6BE76"),Color3.fromHex("221B2A")),Stroke=Color3.fromHex("DBB770"),Speed=.24},
	Gold = { Colors = seq(Color3.fromRGB(200, 140, 20), Color3.fromRGB(255, 240, 150), Color3.fromRGB(200, 140, 20)), Stroke = Color3.fromRGB(80, 50, 0), Speed = 0.6 },
	Money = { Colors = seq(Color3.fromRGB(60, 200, 90), Color3.fromRGB(255, 220, 80), Color3.fromRGB(60, 200, 90)), Stroke = Color3.fromRGB(10, 50, 20), Speed = 0.5 },
	Blood = { Colors = seq(Color3.fromRGB(40, 0, 0), Color3.fromRGB(230, 20, 20), Color3.fromRGB(40, 0, 0)), Stroke = Color3.fromRGB(0, 0, 0), Speed = 0.35 },
	Storm = { Colors = seq(Color3.fromRGB(15, 15, 20), Color3.fromRGB(85, 90, 110), Color3.fromRGB(15, 15, 20)), Stroke = Color3.fromRGB(150, 160, 190), Speed = 0.25 },
	Rainbow = { Stroke = Color3.fromRGB(20, 20, 20), Speed = 0.3 },
	Snow = { Colors = seq(Color3.fromRGB(140, 200, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(140, 200, 255)), Stroke = Color3.fromRGB(20, 50, 90), Speed = 0.4 },
	Diamond = { Colors = seq(Color3.fromRGB(150, 230, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 160, 255), Color3.fromRGB(150, 230, 255)), Stroke = Color3.fromRGB(20, 40, 70), Speed = 0.5 },
	Royal = { Colors = seq(Color3.fromRGB(150, 60, 230), Color3.fromRGB(255, 210, 80), Color3.fromRGB(150, 60, 230)), Stroke = Color3.fromRGB(40, 10, 60), Speed = 0.45 },
	Goat = { Colors = seq(Color3.fromRGB(255, 60, 200), Color3.fromRGB(130, 80, 255), Color3.fromRGB(60, 225, 255), Color3.fromRGB(130, 80, 255), Color3.fromRGB(255, 60, 200)), Stroke = Color3.fromRGB(12, 6, 35), Speed = 0.6 },
	Mint = { Colors = seq(Color3.fromRGB(90, 210, 140), Color3.fromRGB(190, 255, 215), Color3.fromRGB(90, 210, 140)), Stroke = Color3.fromRGB(15, 60, 35), Speed = 0.18 },
	Secret = { Colors=seq(Color3.new(0,0,0),Color3.fromRGB(58,52,79),Color3.new(0,0,0)), Stroke=Color3.fromRGB(202,189,236),Speed=.36 },
	Ninja = { Colors = seq(Color3.fromRGB(40, 40, 48), Color3.fromRGB(210, 30, 40), Color3.fromRGB(40, 40, 48)), Stroke = Color3.fromRGB(230, 230, 235), Speed = 0.8 },
	-- High Noon (rare event title): sunset orange, gold and a white-hot glare sweeping fast, dark leather outline
	HighNoon = { Colors = seq(Color3.fromRGB(190, 70, 10), Color3.fromRGB(255, 170, 40), Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 170, 40), Color3.fromRGB(190, 70, 10)), Stroke = Color3.fromRGB(60, 25, 5), Speed = 1.1 },
	-- Zombified: sickly green with a rotten dark patch, slow
	Zombie = { Colors = seq(Color3.fromRGB(60, 110, 40), Color3.fromRGB(150, 235, 100), Color3.fromRGB(40, 60, 30), Color3.fromRGB(150, 235, 100), Color3.fromRGB(60, 110, 40)), Stroke = Color3.fromRGB(10, 25, 5), Speed = 0.2 },
	-- Friendly: warm peach to pink, soft and friendly
	Friendly = { Colors = seq(Color3.fromRGB(255, 175, 110), Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 175, 110)), Stroke = Color3.fromRGB(70, 20, 40), Speed = 0.3 },
	-- Boss: black and gold with a red heart, heavy outline
	Boss = { Colors = seq(Color3.fromRGB(30, 25, 20), Color3.fromRGB(255, 200, 50), Color3.fromRGB(200, 20, 30), Color3.fromRGB(255, 200, 50), Color3.fromRGB(30, 25, 20)), Stroke = Color3.fromRGB(255, 225, 120), Speed = 0.4 },
	-- On The Grind: electric lime with a white-hot shine sweeping through, black outline
	Grind = { Colors = seq(Color3.fromRGB(70, 190, 0), Color3.fromRGB(170, 255, 30), Color3.fromRGB(245, 255, 200), Color3.fromRGB(170, 255, 30), Color3.fromRGB(70, 190, 0)), Stroke = Color3.fromRGB(8, 20, 0), Speed = 0.9 },
}

local animated = {} -- { Gradient, Label, Style }

local function rainbowAt(t)
	local points = {}
	for i = 0, 6 do
		local hue = (t + i / 6) % 1
		table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(hue, 0.85, 1)))
	end
	return ColorSequence.new(points)
end

local function makeTag(player, character)
	local head = character:WaitForChild("Head", 10)
	if not head or player.Character ~= character then return end
	local old = head:FindFirstChild("TitleTag")
	if old then old:Destroy() end

	local title = catalog[player:GetAttribute("Title") or ""]
	local gui = Instance.new("BillboardGui")
	gui.Name = "TitleTag"
	gui.Size = UDim2.fromOffset(210, title and 62 or 39)
	gui.StudsOffsetWorldSpace = Vector3.new(0, head.Size.Y/2 + .65, 0)
	gui.SizeOffset = Vector2.new(0,.5)
	gui.LightInfluence = 0
	gui.MaxDistance = 70
	gui.Adornee = head
	gui.Enabled = not player:GetAttribute("Invisible") -- hidden while their Invisibility Cloak is on
	gui.Parent = head

	local function line(name, text, bottom, height, size, color)
		local row=Instance.new("TextLabel")
		row.Name=name
		row.BackgroundTransparency=1
		row.Position=UDim2.new(0,0,1,-bottom-height)
		row.Size=UDim2.new(1,0,0,height)
		row.Text=text
		row.Font=Enum.Font.GothamBold
		row.TextScaled=true
		row.TextColor3=color
		local limit=Instance.new("UITextSizeConstraint")
		limit.MaxTextSize=size
		limit.Parent=row
		local outline=Instance.new("UIStroke")
		outline.Color=Color3.fromRGB(21,15,34)
		outline.Thickness=1.8
		outline.Parent=row
		row.Parent=gui
	end
	local stats=player:FindFirstChild("Stats")
	local prestige=stats and stats:FindFirstChild("Prestige")
	line("DisplayName",player.DisplayName,0,21,17,Color3.fromRGB(255,253,248))
	line("Prestige",prestige and ("Prestige "..prestige.Value) or "",22,15,12,Color3.fromRGB(221,185,255))
	if not title then return end
	local label = Instance.new("TextLabel")
	label.Name="Title"
	label.Position=UDim2.fromOffset(15,0)
	label.Size = UDim2.fromOffset(180, 22)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = title.Text
	label.TextStrokeTransparency = 0.2
	label.Parent = gui

	local style = STYLES[title.Style]
	if style then
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextStrokeColor3 = style.Stroke
		local gradient = Instance.new("UIGradient")
		gradient.Color = style.Colors or rainbowAt(0)
		gradient.Parent = label
		table.insert(animated, { Gradient = gradient, Label = label, Style = title.Style })
	else
		label.TextColor3 = title.Color and Color3.fromHex(title.Color) or Color3.new(1, 1, 1)
		label.TextStrokeColor3 = Color3.new(0, 0, 0)
	end
end

local function watch(player)
	local function redraw()
		if player.Character then
			task.spawn(makeTag, player, player.Character)
		end
	end
	player.CharacterAdded:Connect(function(character)
		makeTag(player, character)
	end)
	player:GetAttributeChangedSignal("Title"):Connect(redraw)
	task.spawn(function()
		local stats=player:WaitForChild("Stats",30)
		local prestige=stats and stats:WaitForChild("Prestige",30)
		if prestige then
			prestige.Changed:Connect(redraw)
			redraw()
		end
	end)
	-- Invisibility Cloak: hide/show the title
	player:GetAttributeChangedSignal("Invisible"):Connect(function()
		local head = player.Character and player.Character:FindFirstChild("Head")
		local tag = head and head:FindFirstChild("TitleTag")
		if tag then tag.Enabled = not player:GetAttribute("Invisible") end
	end)
	redraw()
end

for _, player in ipairs(Players:GetPlayers()) do
	watch(player)
end
Players.PlayerAdded:Connect(watch)
catalogValue.Changed:Connect(function()
	loadCatalog()
	for _, player in ipairs(Players:GetPlayers()) do
		if player.Character then
			task.spawn(makeTag, player, player.Character)
		end
	end
end)

-- Animate the fancy titles
local flashUntil = {}
RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for i = #animated, 1, -1 do
		local a = animated[i]
		if not a.Gradient.Parent then
			table.remove(animated, i)
		else
			local style = STYLES[a.Style]
			if a.Style == "Rainbow" then
				a.Gradient.Color = rainbowAt(now * style.Speed)
			else
				-- slide the shine back and forth
				a.Gradient.Offset = Vector2.new(math.sin(now * style.Speed * math.pi * 2) * 0.6, 0)
			end
			if a.Style == "Blood" then
				a.Label.TextStrokeTransparency = 0.15 + (math.sin(now * 4) + 1) * 0.2
			elseif a.Style == "Storm" then
				-- random lightning flashes
				if not flashUntil[a.Label] and math.random() < 0.006 then
					flashUntil[a.Label] = now + 0.12
				end
				local flashing = flashUntil[a.Label] and now < flashUntil[a.Label]
				if flashUntil[a.Label] and now >= flashUntil[a.Label] + 0.05 then
					flashUntil[a.Label] = nil
				end
				a.Label.TextStrokeColor3 = flashing and Color3.fromRGB(210, 230, 255) or style.Stroke
				a.Label.TextStrokeTransparency = flashing and 0 or 0.3
				a.Gradient.Color = flashing and seq(Color3.fromRGB(180, 200, 255), Color3.new(1, 1, 1), Color3.fromRGB(180, 200, 255)) or style.Colors
			end
		end
	end
end)

------------------------------------------------------------------
-- Titles in chat: [Title] in front of the speaker's name
------------------------------------------------------------------
local TextChatService = game:GetService("TextChatService")

local function hex(c)
	return string.format("#%02X%02X%02X", math.floor(c.R * 255), math.floor(c.G * 255), math.floor(c.B * 255))
end

-- Each letter gets its own colour so fancy titles still look fancy in chat
local CHAT_LETTERS = {
	Collector={Color3.fromHex("BA95E1"),Color3.fromHex("E8BE72")},
	Gold = { Color3.fromRGB(255, 200, 40), Color3.fromRGB(255, 235, 140) },
	Money = { Color3.fromRGB(80, 220, 110), Color3.fromRGB(255, 220, 80) },
	Blood = { Color3.fromRGB(230, 20, 20), Color3.fromRGB(120, 0, 0) },
	Storm = { Color3.fromRGB(110, 115, 140), Color3.fromRGB(60, 62, 75), Color3.fromRGB(190, 205, 255) },
	Snow = { Color3.fromRGB(150, 210, 255), Color3.fromRGB(235, 248, 255) },
	Diamond = { Color3.fromRGB(160, 235, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 170, 255) },
	Royal = { Color3.fromRGB(180, 90, 255), Color3.fromRGB(255, 210, 80) },
	Ninja = { Color3.fromRGB(110, 110, 120), Color3.fromRGB(220, 40, 50) },
	Mint = { Color3.fromRGB(110, 225, 155), Color3.fromRGB(185, 250, 210) },
	Goat = { Color3.fromRGB(255, 80, 205), Color3.fromRGB(150, 100, 255), Color3.fromRGB(80, 225, 255) },
	Grind = { Color3.fromRGB(150, 255, 20), Color3.fromRGB(220, 255, 150) },
	Friendly = { Color3.fromRGB(255, 175, 110), Color3.fromRGB(255, 120, 180) },
	HighNoon = { Color3.fromRGB(255, 140, 30), Color3.fromRGB(255, 235, 150) },
	Zombie = { Color3.fromRGB(90, 170, 60), Color3.fromRGB(160, 240, 110) },
	Boss = { Color3.fromRGB(255, 200, 50), Color3.fromRGB(220, 30, 40) },
}

local function chatTitle(title)
	local text = title.Text
	local letters = {}
	local i = 0
	for _, ch in utf8.codes(text) do
		i += 1
		local char = utf8.char(ch)
		local color
		if title.Style == "Rainbow" then
			color = Color3.fromHSV((i - 1) / math.max(#text, 1), 0.8, 1)
		elseif CHAT_LETTERS[title.Style] then
			local list = CHAT_LETTERS[title.Style]
			color = list[(i - 1) % #list + 1]
		else
			color = title.Color and Color3.fromHex(title.Color) or Color3.new(1, 1, 1)
		end
		table.insert(letters, '<font color="' .. hex(color) .. '">' .. char .. "</font>")
	end
	return "<b>[" .. table.concat(letters) .. "]</b>"
end

TextChatService.OnIncomingMessage = function(message)
	local source = message.TextSource
	if not source then return end
	local speaker = Players:GetPlayerByUserId(source.UserId)
	local title = speaker and catalog[speaker:GetAttribute("Title") or ""]
	if not title then return end
	local props = Instance.new("TextChatMessageProperties")
	props.PrefixText = chatTitle(title) .. " " .. message.PrefixText
	return props
end
