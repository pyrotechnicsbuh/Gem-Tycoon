--[[
	Gem Tycoon: what you see when you open a crate.
	  1. A reel of that crate's gems spins and lands on what you got.
	  2. The gem pops out in 3D and its income counts up.
	  3. Legendary, Exotic and Secret gems stay hidden as "???" on the reel, then get their own
	     full-screen reveal. Secrets also light up the sky for the whole server.
	The server decides the gem first; this is just the show. Filler tiles use the real odds.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local HttpService = game:GetService("HttpService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")
local catalogValue = ReplicatedStorage:WaitForChild("GemCatalog")

local DARK = Color3.fromRGB(22, 20, 28)
local INK = Color3.fromRGB(12, 9, 20)
local GOLD = Color3.fromRGB(255, 205, 70)
local WHITE = Color3.new(1, 1, 1)
local PING = "rbxasset://sounds/electronicpingshort.wav"
local CLICK = "rbxasset://sounds/button.wav"

-- Level 3 and up gets the full-screen reveal. Hold = seconds the finished picture stays up.
local SHOWS = {
	Rare = { Level = 1, Color = Color3.fromRGB(70, 140, 255) },
	Epic = { Level = 2, Color = Color3.fromRGB(190, 105, 255) },
	Legendary = { Level = 3, Color = Color3.fromRGB(255, 190, 40), Title = "LEGENDARY", Build = 1.3, Hold = 2 },
	Exotic = { Level = 4, Color = Color3.fromRGB(255, 120, 60), Title = "EXOTIC", Build = 1.6, Hold = 2.2 },
	Mini = { Level = 5, Color = Color3.fromRGB(255, 215, 120), Title = "MINI SECRET", Build = 1.8, Hold = 2.4 },
	Secret = { Level = 6, Color = Color3.fromRGB(235, 240, 255), Title = "SECRET", Build = 2.1, Hold = 2.8 },
	Mega = { Level = 7, Color = Color3.fromRGB(255, 50, 50), Title = "MEGA SECRET", Build = 2.4, Hold = 3.2 },
	Ultra = { Level = 7, Color = Color3.fromRGB(110, 220, 255), Title = "ULTRA SECRET", Build = 2.4, Hold = 3.2 },
}
local PLAIN = { Level = 0 }

local gui = Instance.new("ScreenGui")
gui.Name = "UnboxReel"
gui.ResetOnSpawn = false
gui.DisplayOrder = 5
gui.Parent = player:WaitForChild("PlayerGui")

------------------------------------------------------------------
-- Small helpers
------------------------------------------------------------------
local cleanups = {} -- undone after every crate, also when something fails halfway
local function calm()
	local ok, reduced = pcall(function() return GuiService.ReducedMotionEnabled end)
	return ok and reduced == true
end

local function make(class, props, parent)
	local o = Instance.new(class)
	if o:IsA("GuiObject") then o.BorderSizePixel = 0 end
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function corner(o, r) make("UICorner", { CornerRadius = UDim.new(0, r) }, o) end
local function tween(o, seconds, goal, style, direction)
	local t = TweenService:Create(o, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end
local function label(props, parent)
	props.BackgroundTransparency = props.BackgroundTransparency or 1
	props.Font = props.Font or Enum.Font.GothamBlack
	props.TextColor3 = props.TextColor3 or WHITE
	return make("TextLabel", props, parent)
end
local function sound(id, speed, volume)
	Debris:AddItem((function()
		local s = make("Sound", { SoundId = id, PlaybackSpeed = speed or 1, Volume = volume or 0.5 }, gui)
		s:Play()
		return s
	end)(), 5)
end
-- A little rising tune: more notes for rarer gems
local function fanfare(notes)
	task.spawn(function()
		for i = 1, notes do
			local step = ({ 1, 1.26, 1.5, 2, 2.52, 3 })[i]
			sound(PING, step, 0.7)
			if i > 3 then sound(PING, step / 2, 0.45) end
			task.wait(0.09)
		end
	end)
end

local function short(n)
	n = math.floor(n or 0)
	for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then return (string.format("%.1f", n / s[1]):gsub("%.0$", "")) .. s[2] end
	end
	return tostring(n)
end
local function money(n)
	return "$" .. ((n < 10 and n % 1 ~= 0) and string.format("%.1f", n) or short(n)) .. "/s"
end
local function countUp(text, value, seconds)
	task.spawn(function()
		local start = os.clock()
		while text.Parent do
			local k = math.min(1, (os.clock() - start) / seconds)
			text.Text = money(k == 1 and value or math.floor(value * k * k))
			if k == 1 then break end
			RunService.Heartbeat:Wait()
		end
	end)
end
local function oneIn(chance)
	local n = math.floor(1 / chance + 0.5)
	return "1 IN " .. (tostring(n):reverse():gsub("(%d%d%d)", "%1,"):reverse():gsub("^,", ""))
end

-- Camera: a quick shake and a small zoom. Both always return to normal.
local normalFov = 70 -- nothing else changes the view, and a value read mid-zoom would stick
local function punch(amount, seconds)
	local camera = workspace.CurrentCamera
	if not camera or calm() then return end
	camera.FieldOfView = normalFov - amount
	tween(camera, seconds, { FieldOfView = normalFov }, Enum.EasingStyle.Elastic)
end
local function shake(strength, seconds)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or calm() then return end
	task.spawn(function()
		local start = os.clock()
		while humanoid.Parent do
			local left = 1 - (os.clock() - start) / seconds
			if left <= 0 then break end
			local s = strength * left
			humanoid.CameraOffset = Vector3.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
			RunService.RenderStepped:Wait()
		end
		humanoid.CameraOffset = Vector3.zero
	end)
end

-- The camera glides in on your shaking crate, then hands control straight back.
-- Depends on the crate only, so it never hints at what's inside.
local gliding = false
local function crateZoom(crate, seconds)
	local camera, character = workspace.CurrentCamera, player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if gliding or calm() or not camera or not root or camera.CameraType ~= Enum.CameraType.Custom then return end
	if typeof(crate) ~= "Instance" or not crate:IsA("BasePart") or (crate.Position - root.Position).Magnitude > 22 then return end
	gliding = true
	local target = crate.Position
	local from = camera.CFrame
	local away = (from.Position - target) * Vector3.new(1, 0, 1)
	away = away.Magnitude > 0.1 and away.Unit or Vector3.zAxis
	local to = CFrame.lookAt(target + away * 9.5 + Vector3.new(0, 4, 0), target)
	camera.CameraType = Enum.CameraType.Scriptable
	local start = os.clock()
	pcall(function()
		while character.Parent and os.clock() - start < seconds do
			local k = math.min(1, (os.clock() - start) / seconds)
			local jolt = k * k * 0.35
			camera.CFrame = from:Lerp(to, TweenService:GetValue(k, Enum.EasingStyle.Quart, Enum.EasingDirection.Out))
				* CFrame.new((math.random() - 0.5) * jolt, (math.random() - 0.5) * jolt, 0)
			RunService.RenderStepped:Wait()
		end
	end)
	camera.CameraType = Enum.CameraType.Custom
	gliding = false
end

-- 3D gem in a frame. The camera circles the gem, so nothing has to be rebuilt while it spins.
local function gemView(parts, props, parent)
	if type(parts) ~= "table" or #parts == 0 then return nil end
	local view = make("ViewportFrame", { BackgroundTransparency = 1, Ambient = Color3.fromRGB(214, 206, 235),
		LightColor = WHITE, LightDirection = Vector3.new(-0.6, -1, -0.5) }, nil)
	for k, v in pairs(props) do view[k] = v end
	local model = Instance.new("Model")
	for _, d in ipairs(parts) do
		local p = Instance.new(d[1])
		if d[7] then p.Shape = d[7] end
		if d[8] then Instance.new("SpecialMesh", p).MeshType = Enum.MeshType.Sphere end
		p.Anchored = true
		p.Size, p.CFrame, p.Color, p.Material, p.Transparency = d[2], d[3], d[4], d[5], d[6]
		p.Parent = model
	end
	model.Parent = view
	local cf, size = model:GetBoundingBox()
	local camera = make("Camera", { FieldOfView = 30 }, view)
	view.CurrentCamera = camera
	local item = { View = view }
	function item.look(angle)
		local away = Vector3.new(math.sin(angle), 0.34, math.cos(angle)).Unit
		camera.CFrame = CFrame.lookAt(cf.Position + away * size.Magnitude * 1.62, cf.Position)
	end
	item.look(0.45)
	function item.spin(speed)
		task.spawn(function()
			local start = os.clock()
			while view.Parent do
				item.look(0.45 + (os.clock() - start) * speed)
				RunService.RenderStepped:Wait()
			end
		end)
	end
	view.Parent = parent
	return item
end

-- Little squares flying out of a point (scale coordinates of the parent)
local function confetti(parent, color, amount, reach)
	if calm() then return end
	local bits = {}
	for i = 1, amount do
		local angle, speed = math.random() * math.pi * 2, reach * (0.45 + math.random() * 0.75)
		bits[i] = { math.cos(angle) * speed, math.sin(angle) * speed - reach * 0.35, make("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 8,
			Size = UDim2.fromOffset(math.random(5, 11), math.random(5, 11)), Rotation = math.random(0, 90),
			BackgroundColor3 = color:Lerp(math.random() < 0.5 and WHITE or GOLD, math.random() * 0.6) }, parent) }
	end
	task.spawn(function()
		local start = os.clock()
		while parent.Parent do
			local t = os.clock() - start
			if t > 1.5 then break end
			for _, b in ipairs(bits) do
				b[3].Position = UDim2.new(0.5, b[1] * t, 0.5, b[2] * t + reach * 0.9 * t * t)
				b[3].Rotation += 4
				b[3].BackgroundTransparency = math.max(0, t - 0.9) / 0.6
			end
			RunService.Heartbeat:Wait()
		end
		for _, b in ipairs(bits) do b[3]:Destroy() end
	end)
end

local function ring(parent, color, size, seconds, width)
	local r = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(20, 20), BackgroundTransparency = 1, ZIndex = 4 }, parent)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, r)
	local line = make("UIStroke", { Color = color, Thickness = width }, r)
	tween(r, seconds, { Size = UDim2.fromOffset(size, size) }, Enum.EasingStyle.Quart)
	tween(line, seconds, { Transparency = 1, Thickness = 1 })
	Debris:AddItem(r, seconds)
end

------------------------------------------------------------------
-- The full-screen reveal for Legendary, Exotic and Secret gems
------------------------------------------------------------------
local GLYPHS = "◆◇★#?!%&XZ"
local function cinematic(data, show, onReveal)
	local color, secret = show.Color, show.Level >= 5
	local screen = make("ScreenGui", { Name = "UnboxCinematic", ResetOnSpawn = false, ScreenInsets = Enum.ScreenInsets.None, DisplayOrder = 60 },
		player.PlayerGui)
	local music = game:GetService("SoundService"):FindFirstChild("BackgroundMusic")
	local function musicVolume() return (player:GetAttribute("MusicVolume") or 25) / 100 end
	table.insert(cleanups, function()
		screen:Destroy()
		if music then tween(music, 0.8, { Volume = musicVolume() }) end
	end)
	if music then tween(music, 0.4, { Volume = musicVolume() * 0.2 }) end

	local skipped = false
	local function hold(seconds)
		local finish = os.clock() + seconds
		while not skipped and os.clock() < finish do RunService.Heartbeat:Wait() end
	end

	local shade = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = INK, BackgroundTransparency = 1 }, screen)
	tween(shade, 0.35, { BackgroundTransparency = secret and 0.08 or 0.22 })
	-- movie bars
	for _, side in ipairs({ 0, 1 }) do
		local bar = make("Frame", { AnchorPoint = Vector2.new(0, side), Position = UDim2.fromScale(0, side),
			Size = UDim2.fromScale(1, 0), BackgroundColor3 = Color3.new(), ZIndex = 20 }, screen)
		tween(bar, 0.45, { Size = UDim2.fromScale(1, 0.1) }, Enum.EasingStyle.Quart)
	end
	local skip = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -72, 1, -14), ZIndex = 22,
		Size = UDim2.fromOffset(92, 34), BackgroundColor3 = DARK, BackgroundTransparency = 0.2, Text = "SKIP",
		TextColor3 = WHITE, Font = Enum.Font.GothamBold, TextSize = 15 }, screen)
	corner(skip, 10)
	skip.Activated:Connect(function() skipped = true end)

	local shortSide = math.min(screen.AbsoluteSize.X, screen.AbsoluteSize.Y)
	local size = math.clamp(shortSide * 0.52, 150, 430)
	local stage = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.46),
		Size = UDim2.fromOffset(size, size), BackgroundTransparency = 1 }, screen)

	-- light rays behind the gem
	local rays = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 1 }, stage)
	local beams = {}
	for i = 1, secret and 9 or 6 do
		local ray = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(0, size * (i % 2 == 0 and 0.09 or 0.16), 0, 0), Rotation = i * (180 / (secret and 9 or 6)),
			BackgroundColor3 = i % 2 == 0 and color:Lerp(WHITE, 0.5) or color, BackgroundTransparency = 0.35, ZIndex = 1 }, rays)
		make("UIGradient", { Rotation = 90, Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.5, 0.25), NumberSequenceKeypoint.new(1, 1) }) }, ray)
		beams[i] = ray
	end
	if not calm() then tween(rays, 30, { Rotation = secret and -300 or 220 }, Enum.EasingStyle.Linear) end

	-- the gem starts as a black shape
	local gem = gemView(data.Model, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.6, 0.6), ImageColor3 = Color3.new(), ZIndex = 3 }, stage)
	if not gem then
		gem = { View = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), ZIndex = 3,
			Size = UDim2.fromScale(0.6, 0.6), Text = "◆", TextScaled = true, TextColor3 = Color3.new() }, stage) }
	else
		gem.spin(secret and 1.5 or 1.1)
	end

	local title = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.17), Size = UDim2.fromScale(0.86, 0.12),
		Text = "", TextScaled = true, TextColor3 = color, ZIndex = 10, Font = Enum.Font.FredokaOne }, screen)
	make("UIStroke", { Color = INK, Thickness = 3 }, title)
	local titleScale = make("UIScale", {}, title)

	-- BUILD-UP: rays grow, the gem swells, the drum speeds up
	local build = show.Build
	for i, ray in ipairs(beams) do
		tween(ray, build, { Size = UDim2.new(0, ray.Size.X.Offset, 0, size * (i % 2 == 0 and 2.2 or 3)) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	end
	tween(gem.View, build, { Size = UDim2.fromScale(0.86, 0.86) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	task.spawn(function()
		local start = os.clock()
		while not skipped and screen.Parent and os.clock() - start < build do
			local k = (os.clock() - start) / build
			sound(PING, 0.35 + k * 0.5, 0.35 + k * 0.4)
			shake(0.15 + k * 0.5, 0.18)
			ring(stage, color, size * (1 + k), 0.5, 4)
			-- secrets decode their title out of random signs
			if secret then
				local word = ""
				for c = 1, #show.Title do
					if show.Title:sub(c, c) == " " then word ..= " "
					elseif c / #show.Title < k * 0.8 then word ..= show.Title:sub(c, c)
					else
						local pick = math.random(utf8.len(GLYPHS))
						word ..= GLYPHS:sub(utf8.offset(GLYPHS, pick), utf8.offset(GLYPHS, pick + 1) - 1)
					end
				end
				title.Text = word
			end
			task.wait(0.34 - k * 0.24)
		end
	end)
	hold(build)

	-- REVEAL: one soft flash, then the gem in full colour
	onReveal()
	local flash = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = color:Lerp(WHITE, 0.55),
		BackgroundTransparency = calm() and 0.75 or 0.25, ZIndex = 15 }, screen)
	tween(flash, 0.7, { BackgroundTransparency = 1 })
	if gem.View:IsA("ViewportFrame") then gem.View.ImageColor3 = WHITE else gem.View.TextColor3 = Color3.fromHex(data.Color) end
	gem.View.Size = UDim2.fromScale(1.2, 1.2)
	tween(gem.View, 0.5, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Back)
	punch(show.Level + 6, 0.9)
	shake(1 + show.Level * 0.12, 0.55)
	fanfare(math.min(6, show.Level))
	for i = 1, show.Level >= 6 and 3 or 2 do
		task.delay((i - 1) * 0.13, ring, stage, i == 1 and WHITE or color, size * (1.8 + i * 0.5), 0.8, 9)
	end
	confetti(stage, color, 18 + show.Level * 5, size * 1.15)
	title.Text = show.Title
	titleScale.Scale = 1.9
	tween(titleScale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)

	local name = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.735), Size = UDim2.fromScale(0.86, 0.085),
		Text = (data.Mutation and data.Mutation .. " " or "") .. data.Name, TextScaled = true, ZIndex = 10 }, screen)
	make("UIStroke", { Color = INK, Thickness = 2.5 }, name)
	local income = label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.81), Size = UDim2.fromScale(0.6, 0.065),
		Text = "", TextScaled = true, TextColor3 = Color3.fromRGB(126, 238, 138), ZIndex = 10 }, screen)
	make("UIStroke", { Color = INK, Thickness = 2.5 }, income)
	countUp(income, data.Income, 0.9)
	if data.Odds and data.Odds < 0.1 then -- only worth showing when it's rare
		label({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.868), Size = UDim2.fromScale(0.6, 0.038),
			Text = oneIn(data.Odds) .. " BASE ODDS", TextScaled = true, TextColor3 = Color3.fromRGB(200, 195, 215), Font = Enum.Font.GothamBold,
			ZIndex = 10 }, screen)
	end
	-- Mega and Ultra get two extra bursts
	if show.Level >= 7 then
		for k = 1, 2 do
			task.delay(0.55 * k, function()
				if skipped or not screen.Parent then return end
				confetti(stage, k == 1 and GOLD or color, 34, size * 1.3)
				ring(stage, color, size * 3, 0.9, 7)
				sound(PING, 1.5 + k * 0.5, 0.6)
			end)
		end
	end
	hold(show.Hold)
	for _, o in ipairs(screen:GetDescendants()) do
		if o:IsA("TextLabel") then tween(o, 0.25, { TextTransparency = 1 })
		elseif o:IsA("UIStroke") then tween(o, 0.25, { Transparency = 1 })
		elseif o:IsA("ViewportFrame") then tween(o, 0.25, { ImageTransparency = 1 }) end
	end
	tween(shade, 0.3, { BackgroundTransparency = 1 })
	rays.Visible = false
	task.wait(0.3)
end

------------------------------------------------------------------
-- The reel
------------------------------------------------------------------
local meshes = {} -- [crate page] = gem models, loaded once per crate type
catalogValue.Changed:Connect(function() table.clear(meshes) end)
local queue, busy = {}, false

local function play(data, finished)
	local catalog = HttpService:JSONDecode(catalogValue.Value)
	local crate = catalog.Crates[data.Rarity]
	if not crate then return end
	local crateColor = Color3.fromHex(crate.Color)
	local show = SHOWS[data.Secret or data.Tier or ""] or PLAIN
	local first = data.First and show.Level < 3 -- your very first gem always gets the big reveal
	local hurry = #queue >= 2 -- several waiting (Auto Open): keep them moving

	-- the odds shown are the crate's base odds, before luck
	for _, item in ipairs(crate.Items) do
		if not data.Secret and item.Name == data.Name then data.Odds = item.Chance end
	end
	for _, s in ipairs(crate.Secrets) do
		if s.Kind == data.Secret then data.Odds = s.Chance end
	end

	local popup = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.64),
		Size = UDim2.fromOffset(580, 196), BackgroundColor3 = DARK, BackgroundTransparency = 0.05 }, gui)
	corner(popup, 14)
	table.insert(cleanups, function() popup:Destroy() end)
	local fit = math.min(1, (gui.AbsoluteSize.X - 20) / 580)
	local scale = make("UIScale", { Scale = fit * 0.8 }, popup)
	tween(scale, 0.25, { Scale = fit }, Enum.EasingStyle.Back)
	local outline = make("UIStroke", { Color = crateColor, Thickness = 3 }, popup)
	local title = label({ Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 28), TextSize = 22, TextColor3 = crateColor,
		Text = string.upper(crate.Name) .. (crate.FullName and "" or " CRATE") }, popup)

	local TILE, TARGET, COUNT = 120, 34, 40
	local window = make("Frame", { Position = UDim2.fromOffset(16, 40), Size = UDim2.new(1, -32, 0, 86), BackgroundColor3 = INK,
		ClipsDescendants = true }, popup)
	corner(window, 10)
	local strip = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0, TILE * COUNT, 1, 0) }, window)
	local markers = {}
	for i = 0, 1 do -- two pointers, so the winning gem stays uncovered
		markers[i + 1] = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, i), Size = UDim2.fromOffset(16, 16),
			Rotation = 45, BackgroundColor3 = GOLD, ZIndex = 5 }, window)
	end

	-- Filler tiles follow the crate's real odds, secrets included. Returns the item index, or the secret's kind.
	local function randomTile()
		for _, s in ipairs(crate.Secrets) do
			if math.random() < s.Chance then return nil, s.Kind end
		end
		local roll = math.random()
		for i, it in ipairs(crate.Items) do
			roll -= it.Chance
			if roll <= 0 then return i end
		end
		return #crate.Items
	end
	local pictures = {}
	for i = 1, COUNT do
		local index, kind
		if i == TARGET then
			kind = data.Secret
			for j, it in ipairs(crate.Items) do if it.Name == data.Name then index = j end end
		else
			index, kind = randomTile()
		end
		local item = not kind and crate.Items[index or 0] or nil
		local tier = kind or (i == TARGET and data.Tier) or (item and item.Tier)
		local special = SHOWS[tier or ""]
		local hidden = special ~= nil and special.Level >= 3
		local color = special and special.Color or Color3.fromRGB(150, 150, 165)
		local gemColor = item and Color3.fromHex(item.Color) or Color3.fromHex(data.Color)
		local tile = make("Frame", { Position = UDim2.fromOffset((i - 1) * TILE + 4, 6), Size = UDim2.new(0, TILE - 8, 1, -12),
			BackgroundColor3 = Color3.fromRGB(32, 29, 40):Lerp(color, hidden and 0.3 or 0.12) }, strip)
		corner(tile, 8)
		make("UIStroke", { Color = color, Thickness = 2, Transparency = hidden and 0 or 0.4 }, tile)
		local mark = label({ Position = UDim2.fromOffset(4, 3), Size = UDim2.new(1, -8, 0, 40), Text = hidden and "?" or "◆", TextScaled = true,
			TextColor3 = hidden and color or gemColor }, tile)
		label({ Position = UDim2.fromOffset(4, 44), Size = UDim2.new(1, -8, 0, 16), TextScaled = true, TextColor3 = hidden and color or WHITE,
			Text = hidden and "???" or (i == TARGET and data.Name or item and item.Name or "?") }, tile)
		label({ Position = UDim2.fromOffset(4, 60), Size = UDim2.new(1, -8, 0, 11), TextScaled = true, Font = Enum.Font.GothamBold,
			TextColor3 = color, Text = hidden and special.Title or string.upper(tier or "") }, tile)
		if not hidden and (i <= 4 or math.abs(i - TARGET) <= 3) then
			table.insert(pictures, { Tile = tile, Mark = mark, Index = index, Win = i == TARGET })
		end
	end
	-- Real gem models on the tiles you can actually read: the first few and the slow last ones
	task.spawn(function()
		local page = data.Rarity
		if not meshes[page] then
			local ok, result = pcall(function() return shopFunction:InvokeServer("IndexModels", page) end)
			if ok and type(result) == "table" then meshes[page] = result end
		end
		for _, p in ipairs(pictures) do
			if not p.Tile.Parent then return end
			local parts = p.Win and data.Model or meshes[page] and p.Index and meshes[page].gems[p.Index]
			if gemView(parts, { Position = UDim2.fromOffset(16, 1), Size = UDim2.new(1, -32, 0, 44) }, p.Tile) then p.Mark.Visible = false end
		end
	end)

	local result = label({ Position = UDim2.fromOffset(0, 130), Size = UDim2.new(1, 0, 0, 30), Text = "", RichText = true, TextSize = 21 }, popup)
	local income = label({ Position = UDim2.fromOffset(0, 158), Size = UDim2.new(1, 0, 0, 26), Text = "", TextSize = 19,
		TextColor3 = Color3.fromRGB(140, 230, 140) }, popup)

	-- Spin time depends on the crate only, never on the result, so it can't give the gem away
	local center = (580 - 32) / 2
	local landing = (TARGET - 1) * TILE + TILE / 2 + math.random(-36, 36)
	local seconds = hurry and 1.8 or first and 2.2 or data.Rarity <= 2 and 2.8 or data.Rarity <= 4 and 3.4 or 4.2
	local spin = tween(strip, seconds, { Position = UDim2.fromOffset(center - landing, 0) }, Enum.EasingStyle.Quint)
	local last = 0
	while spin.PlaybackState == Enum.PlaybackState.Playing or spin.PlaybackState == Enum.PlaybackState.Begin do
		local index = math.floor((center - strip.Position.X.Offset) / TILE)
		if index ~= last then
			last = index
			sound(CLICK, 0.9 + index / TARGET * 0.5, 0.22)
			for _, m in ipairs(markers) do
				m.Size = UDim2.fromOffset(23, 23)
				tween(m, 0.12, { Size = UDim2.fromOffset(16, 16) })
			end
		end
		RunService.Heartbeat:Wait()
	end

	if show.Level >= 3 then
		-- the reel stopped on ???
		outline.Color = show.Color
		title.Text, title.TextColor3 = "WAIT... WHAT?!", show.Color
		sound(PING, 0.4, 1)
		tween(scale, 0.12, { Scale = fit * 1.08 })
		task.wait(0.14)
		tween(scale, 0.3, { Scale = fit }, Enum.EasingStyle.Bounce)
		task.wait(0.4)
		popup.Visible = false
		cinematic(data, show, finished)
		return
	end

	if first then
		local shine = show.Color or Color3.fromHex(data.Color):Lerp(GOLD, 0.6)
		sound(PING, 1.5, 0.7)
		task.wait(0.35)
		popup.Visible = false
		cinematic(data, { Level = 4, Color = shine, Title = "YOUR FIRST GEM!", Build = 1, Hold = 2.2 }, finished)
		return
	end

	-- Ordinary gems: a quick pop, so the next crate is never far away
	finished()
	local gemColor = Color3.fromHex(data.Color)
	result.Text = (data.Mutation and '<font color="#ffc850">' .. data.Mutation .. "</font> " or "")
		.. '<font color="#' .. gemColor:Lerp(WHITE, 0.25):ToHex() .. '">' .. data.Name .. "</font>"
	countUp(income, data.Income, 0.45)
	fanfare(1 + show.Level + (data.Mutation and 1 or 0))
	local holder = make("Frame", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0, 18), Size = UDim2.fromOffset(150, 150),
		BackgroundTransparency = 1 }, popup)
	local pop = gemView(data.Model, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(0, 0),
		ZIndex = 6 }, holder)
	if pop then
		pop.spin(2.2)
		tween(pop.View, 0.4, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Back)
	end
	ring(holder, show.Color or gemColor, 220, 0.5, 5)
	confetti(holder, show.Color or gemColor, 8 + show.Level * 9, 150)
	if show.Level >= 1 then punch(2 + show.Level * 2, 0.5) end
	task.wait(hurry and 0.7 or 1.25 + show.Level * 0.25)
	tween(scale, 0.18, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	task.wait(0.18)
end

------------------------------------------------------------------
-- Someone revealed a Secret: a pillar of light over their base, seen by the whole server
------------------------------------------------------------------
local skyToken = 0
local function secretSky(info)
	local show = SHOWS[info.Kind or ""]
	if not show or typeof(info.Position) ~= "Vector3" then return end
	local seconds = show.Level >= 7 and 7 or show.Level == 6 and 5.5 or 4
	local pillar = make("Part", { Name = "SecretPillar", Anchored = true, CanCollide = false, CanTouch = false, CanQuery = false, CastShadow = false,
		Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = show.Color, Transparency = 0.35,
		Size = Vector3.new(420, 1, 1), CFrame = CFrame.new(info.Position + Vector3.new(0, 205, 0)) * CFrame.Angles(0, 0, math.pi / 2) }, workspace)
	tween(pillar, 0.6, { Size = Vector3.new(420, show.Level + 3, show.Level + 3) }, Enum.EasingStyle.Back)
	task.delay(seconds - 1, function() tween(pillar, 1, { Transparency = 1, Size = Vector3.new(420, 0.2, 0.2) }) end)
	Debris:AddItem(pillar, seconds + 0.2)
	-- the sky darkens for real Secrets and up
	if show.Level >= 6 then
		skyToken += 1
		local mine = skyToken
		local tint = Lighting:FindFirstChild("SecretTint") or make("ColorCorrectionEffect", { Name = "SecretTint" }, Lighting)
		tween(tint, 0.6, { Brightness = -0.28, Contrast = 0.2, TintColor = WHITE:Lerp(show.Color, 0.35) })
		task.delay(seconds - 1, function()
			if mine ~= skyToken then return end
			tween(tint, 1.2, { Brightness = 0, Contrast = 0, TintColor = WHITE })
			task.wait(1.3)
			if mine == skyToken then tint:Destroy() end
		end)
	end
	if info.UserId ~= player.UserId then
		sound(PING, 0.5, 0.6)
		require(script.Parent:WaitForChild("MenuStyle")).notice((info.Finder or "Someone") .. " found " .. (info.Kind == "Ultra" and "an " or "a ") .. show.Title .. "!", show.Color, 5, "SecretFound")
	end
end

shopEvent.OnClientEvent:Connect(function(kind, data)
	if kind == "SecretSky" and type(data) == "table" then return secretSky(data) end
	if kind == "CrateOpening" and type(data) == "table" then
		-- quick crates stay quick: only your first few and Rare or better get the camera
		if not busy and #queue == 0 and (data.First or (data.Rarity or 1) >= 3) then crateZoom(data.Crate, 1.05) end
		return
	end
	if kind ~= "UnboxReel" or type(data) ~= "table" then return end
	table.insert(queue, data)
	if busy then return end
	busy = true
	while #queue > 0 do
		local item = table.remove(queue, 1)
		local told = false
		-- The gem lands on its stand the moment you see it, not after the show
		local function finished()
			if told then return end
			told = true
			if item.RevealToken then shopEvent:FireServer("ReelFinished", item.RevealToken) end
		end
		local ok, err = pcall(play, item, finished)
		if not ok then warn("Unbox reel failed:", err) end
		finished()
		for _, undo in ipairs(cleanups) do pcall(undo) end
		table.clear(cleanups)
	end
	busy = false
end)
