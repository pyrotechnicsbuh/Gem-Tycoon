--[[
	Gem Tycoon: how the main loop feels under your fingers.
	  grab a crate -> slam it on the workbench -> it rattles and pops -> the gem flies to its stand -> cash rains in
	Reacts on your own screen the moment you press, without waiting for the server. Purely visual:
	the server still decides everything. Your very first run gets big words on top.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local world = workspace:WaitForChild("GemTycoon")

local INK = Color3.fromRGB(12, 9, 20)
local GOLD = Color3.fromRGB(255, 205, 70)
local GREEN = Color3.fromRGB(126, 238, 138)
local WHITE = Color3.new(1, 1, 1)
local FOV = 70 -- the game's normal view

local gui = Instance.new("ScreenGui")
gui.Name = "Juice"
gui.ResetOnSpawn = false
gui.ScreenInsets = Enum.ScreenInsets.None
gui.DisplayOrder = 4
gui.Parent = playerGui

------------------------------------------------------------------
-- Helpers
------------------------------------------------------------------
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
local function tween(o, seconds, goal, style, direction)
	local t = TweenService:Create(o, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end
local function sound(file, speed, volume)
	local s = make("Sound", { SoundId = "rbxasset://sounds/" .. file, PlaybackSpeed = speed or 1, Volume = volume or 0.5 }, SoundService)
	s:Play()
	Debris:AddItem(s, 3)
end
local PING = "electronicpingshort.wav"
-- a short buzz on phones and controllers that support it
local function buzz(kind)
	pcall(function()
		local h = Instance.new("HapticEffect")
		h.Type = Enum.HapticEffectType[kind]
		h.Parent = workspace
		h:Play()
		Debris:AddItem(h, 1)
	end)
end
local function punch(amount, seconds)
	local camera = workspace.CurrentCamera
	if not camera or calm() or camera.CameraType ~= Enum.CameraType.Custom then return end
	camera.FieldOfView = FOV - amount
	tween(camera, seconds or 0.35, { FieldOfView = FOV }, Enum.EasingStyle.Back)
end
local function root()
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end
local function near(position, range)
	local r = root()
	return r ~= nil and (r.Position - position).Magnitude <= range
end
local function myPlot()
	local index = player:GetAttribute("PlotIndex")
	return index and world:FindFirstChild("Plot" .. index)
end
local function ghost(props)
	props.Anchored, props.CanCollide, props.CanTouch, props.CanQuery, props.CastShadow = true, false, false, false, false
	return make("Part", props, workspace)
end
local function burst(position, color, amount, speed)
	if calm() then amount = math.ceil(amount / 3) end
	local p = ghost({ Name = "JuiceBurst", Size = Vector3.one, Transparency = 1, Position = position })
	local e = make("ParticleEmitter", { Color = ColorSequence.new(color, color:Lerp(WHITE, 0.5)), LightEmission = 0.8, Rate = 0,
		Speed = NumberRange.new(speed * 0.5, speed), SpreadAngle = Vector2.new(180, 180), Acceleration = Vector3.new(0, -speed * 1.4, 0),
		Lifetime = NumberRange.new(0.35, 0.7), Rotation = NumberRange.new(0, 360), RotSpeed = NumberRange.new(-200, 200),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) }) }, p)
	e:Emit(amount)
	Debris:AddItem(p, 1.2)
end
-- a flat ring racing outwards over the floor
local function shockwave(position, color, size)
	local p = ghost({ Name = "JuiceRing", Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = 0.35,
		Size = Vector3.new(0.12, 1, 1), CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2) })
	tween(p, 0.4, { Size = Vector3.new(0.12, size, size), Transparency = 1 }, Enum.EasingStyle.Quart)
	Debris:AddItem(p, 0.45)
end
-- words that pop out of a spot in the world and float up
local function floatText(position, text, color, seconds)
	local p = ghost({ Name = "JuiceText", Size = Vector3.one * 0.1, Transparency = 1, Position = position })
	local b = make("BillboardGui", { Size = UDim2.fromScale(9, 2.2), LightInfluence = 0, StudsOffset = Vector3.new(0, 0, 3), MaxDistance = 120, Adornee = p }, p)
	local t = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = color, Text = text }, b)
	local line = make("UIStroke", { Color = INK, Thickness = 3 }, t)
	local scale = make("UIScale", { Scale = 0.3 }, t)
	tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	tween(p, seconds or 1.3, { Position = position + Vector3.new(0, 3, 0) })
	task.delay((seconds or 1.3) - 0.35, function()
		tween(t, 0.3, { TextTransparency = 1 })
		tween(line, 0.3, { Transparency = 1 })
	end)
	Debris:AddItem(p, seconds or 1.3)
end
-- first run only: a big word in the middle of the screen
local rookie = player:GetAttribute("TutorialDone") == false
player:GetAttributeChangedSignal("TutorialDone"):Connect(function()
	if player:GetAttribute("TutorialDone") == false then rookie = true end
end)
local function shout(text, color, small)
	local t = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.33), Size = UDim2.fromScale(0.7, 0.13),
		BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = color, Text = text, Rotation = -3 }, gui)
	local line = make("UIStroke", { Color = INK, Thickness = 4 }, t)
	local sub = small and make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 1), Size = UDim2.fromScale(1, 0.55),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Text = small }, t)
	local subLine = sub and make("UIStroke", { Color = INK, Thickness = 3 }, sub)
	local scale = make("UIScale", { Scale = calm() and 1 or 0.2 }, t)
	tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
	local stay = small and 1.9 or 0.8
	task.delay(stay, function()
		for _, o in ipairs({ t, sub }) do tween(o, 0.25, { TextTransparency = 1 }) end
		for _, o in ipairs({ line, subLine }) do tween(o, 0.25, { Transparency = 1 }) end
	end)
	Debris:AddItem(t, stay + 0.3)
end
local function short(n)
	for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then return (string.format("%.1f", math.floor(n / s[1] * 10) / 10):gsub("%.0$", "")) .. s[2] end
	end
	return tostring(math.floor(n))
end

------------------------------------------------------------------
-- 1. Pressing: light up at once, click faster while you hold
------------------------------------------------------------------
local ACTIONS = { ["Place crate"] = "Place", ["Open crate"] = "Open", ["Pick up"] = "Grab" }
local function kindOf(prompt)
	local kind = ACTIONS[prompt.ActionText]
	if not kind and prompt.Parent and prompt.Parent:GetAttribute("PickupPrice") then kind = "Grab" end
	return kind
end
-- the crate a bench prompt is about
local function benchCrate(bench)
	local plot = myPlot()
	local best, distance = nil, 6
	for _, c in ipairs(plot and plot:GetChildren() or {}) do
		if c.Name == "BenchCrate" and c:IsA("BasePart") then
			local d = (c.Position - bench.Position).Magnitude
			if d < distance then best, distance = c, d end
		end
	end
	return best
end

local holding, glow
local function letGo()
	holding = nil
	if glow then glow:Destroy() glow = nil end
end
ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt)
	local kind = kindOf(prompt)
	local target = kind == "Grab" and prompt.Parent or kind == "Open" and benchCrate(prompt.Parent) or nil
	if not kind or not prompt.Parent then return end
	letGo()
	holding = prompt
	if target then
		glow = make("Highlight", { FillColor = WHITE, FillTransparency = 0.75, OutlineColor = GOLD, Adornee = target }, gui)
		tween(glow, math.max(prompt.HoldDuration, 0.1), { FillTransparency = 0.15 })
	end
	task.spawn(function()
		local start = os.clock()
		while holding == prompt and os.clock() - start < prompt.HoldDuration do
			sound("clickfast.wav", 1 + (os.clock() - start) / prompt.HoldDuration, 0.3)
			task.wait(0.07)
		end
	end)
end)
ProximityPromptService.PromptButtonHoldEnded:Connect(letGo)

------------------------------------------------------------------
-- 2. Grab, place, open
------------------------------------------------------------------
local placedAt, openedAt, openedFrom = 0, 0, nil

ProximityPromptService.PromptTriggered:Connect(function(prompt)
	local kind, part = kindOf(prompt), prompt.Parent
	if not kind or not part or not part:IsA("BasePart") then return end
	local carrying = player:GetAttribute("CrateCarryMode") ~= nil
	letGo()
	if kind == "Grab" then
		local stats = player:FindFirstChild("Stats")
		local cash = stats and stats:FindFirstChild("Cash")
		if carrying or not myPlot() or (part:GetAttribute("PickupPrice") or 0) > (cash and cash.Value or 0) then return end
		sound("swoosh.wav", 1.25, 0.6)
		sound("snap.wav", 1.1, 0.5)
		sound(PING, 1.5, 0.35)
		burst(part.Position, GOLD, 16, 16)
		shockwave(part.Position - Vector3.new(0, part.Size.Y / 2 - 0.1, 0), GOLD, 11)
		punch(6)
		buzz("UIClick")
		if rookie then shout("GOT IT!", GOLD) end
	elseif kind == "Place" and carrying then
		placedAt = os.clock()
		sound("Kerplunk.wav", 0.75, 0.6)
		sound("collide.wav", 0.8, 0.5)
		burst(part.Position + Vector3.new(0, part.Size.Y / 2 + 0.4, 0), Color3.fromRGB(214, 190, 150), 20, 15)
		shockwave(part.Position + Vector3.new(0, part.Size.Y / 2 + 0.1, 0), WHITE, 13)
		punch(5)
		buzz("GameplayCollision")
		if rookie then shout("SLAM!", WHITE) end
	elseif kind == "Open" and not carrying then
		sound("unsheath.wav", 1.2, 0.5)
		buzz("UIClick")
	end
end)

shopEvent.OnClientEvent:Connect(function(kind, data)
	if type(data) ~= "table" then return end
	if kind == "CrateOpening" and typeof(data.Crate) == "Instance" then
		openedFrom = data.Crate.Position
	elseif kind == "UnboxReel" then
		openedAt = os.clock()
	end
end)

------------------------------------------------------------------
-- 3. Crates on your workbenches: drop in, rattle, pop when ready
------------------------------------------------------------------
local benches = {} -- [crate part] = { Home, Born, Drop, Count, Ready }
local function watchCrate(c)
	if c.Name ~= "BenchCrate" or not c:IsA("BasePart") then return end
	benches[c] = { Home = c.CFrame, Born = os.clock(), Drop = os.clock() - placedAt < 1.5 and not calm() }
end

RunService.Heartbeat:Connect(function()
	for c, b in pairs(benches) do
		if not c.Parent then
			benches[c] = nil
			continue
		end
		local endsAt = c:GetAttribute("EndsAt")
		-- once it's being opened the server shakes it
		if not endsAt or c:GetAttribute("Opening") or not near(b.Home.Position, 60) then continue end
		local now, age = os.clock(), os.clock() - b.Born
		local left = endsAt - workspace:GetServerTimeNow()
		if b.Drop and age < 0.42 then
			local k = TweenService:GetValue(age / 0.42, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out)
			c.CFrame = b.Home * CFrame.new(0, 3.2 * (1 - k), 0) * CFrame.Angles(0, (1 - k) * 0.6, 0)
			b.Moved = true
		elseif left > 0 and left < 3.2 then
			-- something wants out
			local force = 1 - left / 3.2
			local second = math.ceil(left)
			if second ~= b.Count and second <= 3 then
				b.Count = second
				sound("switch.wav", 1 + force * 0.8, 0.45)
				if rookie then floatText(b.Home.Position + Vector3.new(0, -0.6, 0), tostring(second), GOLD, 0.9) end
			end
			if not calm() then
				local a = math.rad(2 + force * 7)
				c.CFrame = b.Home * CFrame.new(0, math.abs(math.sin(now * 16)) * force * 0.3, 0) * CFrame.Angles(math.sin(now * 31) * a, 0, math.sin(now * 37) * a)
				b.Moved = true
			end
		elseif left <= 0 then
			if not b.Ready then
				b.Ready = now
				if b.Count then -- it finished while you were here
					sound(PING, 1.26, 0.6)
					task.delay(0.09, sound, PING, 1.9, 0.6)
					burst(b.Home.Position, GOLD, 14, 14)
					buzz("UINotification")
					if rookie then floatText(b.Home.Position + Vector3.new(0, -0.4, 0), "OPEN ME!", GREEN, 1.6) end
				end
			end
			-- a little hop every now and then: come open me
			local t = (now - b.Ready) % 2.6
			if t < 0.5 and not calm() then
				local k = t / 0.5
				c.CFrame = b.Home * CFrame.new(0, math.sin(k * math.pi) * 0.9, 0) * CFrame.Angles(0, 0, math.sin(k * math.pi * 3) * 0.1 * (1 - k))
				b.Moved = true
			elseif b.Moved then
				c.CFrame, b.Moved = b.Home, nil
			end
		elseif b.Moved then
			c.CFrame, b.Moved = b.Home, nil
		end
	end
end)

------------------------------------------------------------------
-- 4. The gem flies from the crate to its stand
------------------------------------------------------------------
local function landGem(display)
	if display.Name ~= "GemDisplay" or not display:IsA("BasePart") then return end
	if os.clock() - openedAt > 30 or not openedFrom then return end
	local from, to = openedFrom, display.Position
	openedFrom = nil
	local hidden = {}
	local function hide(d)
		if d:IsA("BasePart") then
			hidden[d] = true
			d.LocalTransparencyModifier = 1
		end
	end
	hide(display)
	for _, d in ipairs(display:GetDescendants()) do hide(d) end
	local late = display.DescendantAdded:Connect(hide)
	pcall(function()
		-- big reveals play first
		local limit = os.clock() + 12
		while playerGui:FindFirstChild("UnboxCinematic") and os.clock() < limit do task.wait(0.05) end
		if display.Parent and near(to, 90) and (from - to).Magnitude < 90 then
			local color = display.Color
			local orb = ghost({ Name = "JuiceOrb", Shape = Enum.PartType.Ball, Size = Vector3.one * 1.3, Color = color:Lerp(WHITE, 0.4),
				Material = Enum.Material.Neon, Position = from })
			local a, b = make("Attachment", { Position = Vector3.new(0, 0.5, 0) }, orb), make("Attachment", { Position = Vector3.new(0, -0.5, 0) }, orb)
			make("Trail", { Attachment0 = a, Attachment1 = b, Color = ColorSequence.new(color, WHITE), LightEmission = 1, Lifetime = 0.35,
				Transparency = NumberSequence.new(0.1, 1) }, orb)
			sound("swoosh.wav", 0.95, 0.6)
			local start, seconds = os.clock(), 0.55
			while os.clock() - start < seconds do
				local k = (os.clock() - start) / seconds
				orb.Position = from:Lerp(to, k * k * (3 - 2 * k)) + Vector3.new(0, math.sin(k * math.pi) * 7, 0)
				RunService.Heartbeat:Wait()
			end
			orb.Transparency = 1
			Debris:AddItem(orb, 0.5)
			sound("snap.wav", 0.9, 0.6)
			for i, step in ipairs({ 1, 1.26, 1.5 }) do task.delay((i - 1) * 0.07, sound, PING, step, 0.45) end
			burst(to, color, 24, 18)
			shockwave(to - Vector3.new(0, 2, 0), color:Lerp(WHITE, 0.3), 12)
			punch(4)
			buzz("UINotification")
			if rookie then floatText(to + Vector3.new(0, 6, 0), "IT'S EARNING!", GREEN, 1.8) end
		end
	end)
	late:Disconnect()
	for d in pairs(hidden) do if d.Parent then d.LocalTransparencyModifier = 0 end end
end

------------------------------------------------------------------
-- 5. Payday: coins pour from the pad into your wallet
------------------------------------------------------------------
local lastRain = 0
local function payday(amount)
	local plot = myPlot()
	local pad = plot and plot:FindFirstChild("CollectPad")
	local camera = workspace.CurrentCamera
	if not pad or not camera or not near(pad.Position, 16) or os.clock() - lastRain < 2.5 then return end
	lastRain = os.clock()
	local first = rookie
	rookie = false
	shockwave(pad.Position + Vector3.new(0, 0.4, 0), GOLD, 14)
	if not first then floatText(pad.Position + Vector3.new(0, 6, 0), "+$" .. short(amount), GREEN, 1.5) end
	buzz("UINotification")
	punch(first and 8 or 3, 0.5)
	if first then
		sound("victory.wav", 1, 0.6)
		burst(pad.Position + Vector3.new(0, 3, 0), GOLD, 50, 26)
		shout("FIRST PAYDAY!", GOLD, "+$" .. short(amount))
	end

	local hud = playerGui:FindFirstChild("HUD")
	local wallet = hud and hud:FindFirstChild("CashBox")
	if not wallet or calm() then return end
	local point = camera:WorldToScreenPoint(pad.Position + Vector3.new(0, 2, 0))
	local shift = gui.AbsolutePosition
	local from = point.Z > 0 and Vector2.new(point.X, point.Y) or camera.ViewportSize * Vector2.new(0.5, 0.7)
	local to = wallet.AbsolutePosition + Vector2.new(18, wallet.AbsoluteSize.Y / 2)
	local edge = wallet:FindFirstChildOfClass("UIStroke")
	local coins = first and 16 or math.clamp(math.floor(4 + math.log10(math.max(amount, 1))), 4, 10)
	for i = 1, coins do
		task.delay((i - 1) * 0.045, function()
			local spread = Vector2.new(math.random(-90, 90), math.random(-70, 30))
			local coin = make("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.fromOffset(22, 22), BackgroundColor3 = GOLD, ZIndex = 5,
				Position = UDim2.fromOffset(from.X - shift.X, from.Y - shift.Y) }, gui)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, coin)
			make("UIStroke", { Color = Color3.fromRGB(176, 112, 20), Thickness = 2 }, coin)
			make("TextLabel", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true,
				TextColor3 = Color3.fromRGB(150, 92, 12), Text = "$", ZIndex = 6 }, coin)
			tween(coin, 0.2, { Position = UDim2.fromOffset(from.X + spread.X - shift.X, from.Y + spread.Y - shift.Y) })
			task.wait(0.2)
			tween(coin, 0.38, { Position = UDim2.fromOffset(to.X - shift.X, to.Y - shift.Y), Size = UDim2.fromOffset(13, 13) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			task.wait(0.38)
			coin:Destroy()
			sound(PING, 1.2 + i / coins * 0.9, 0.28)
			if wallet.Parent then
				wallet.Rotation = i % 2 == 0 and 4 or -4
				tween(wallet, 0.15, { Rotation = 0 })
				if edge then
					edge.Thickness = 4
					tween(edge, 0.2, { Thickness = 1.5 })
				end
			end
		end)
	end
end
local waiting = player:GetAttribute("UncollectedCash") or 0
player:GetAttributeChangedSignal("UncollectedCash"):Connect(function()
	local now = player:GetAttribute("UncollectedCash") or 0
	local before = waiting
	waiting = now
	if before >= 1 and now < before then payday(before - now) end
end)

------------------------------------------------------------------
-- Follow your own base (it can change, or stream in late)
------------------------------------------------------------------
local link, watched
local function follow()
	local plot = myPlot()
	if plot == watched then return end
	watched = plot
	if link then link:Disconnect() link = nil end
	table.clear(benches)
	if not plot then return end
	for _, c in ipairs(plot:GetChildren()) do watchCrate(c) end
	link = plot.ChildAdded:Connect(function(c)
		watchCrate(c)
		task.spawn(landGem, c)
	end)
end
player:GetAttributeChangedSignal("PlotIndex"):Connect(follow)
task.spawn(function()
	while true do
		follow()
		task.wait(1)
	end
end)
