--[[
	Gem Tycoon: big moments outside of crates.
	  - A short island flyover the first time you ever join.
	  - Steal chases: glowing edges, faster music, a line to follow and a big finish.
	  - The "next goal" bar until your first prestige (values come from EarlyGame on the server).
	Everything here is visual. The server decides who caught whom.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 70)
local RED = Color3.fromRGB(255, 60, 60)
local GREEN = Color3.fromRGB(110, 235, 130)
local PING = "rbxasset://sounds/electronicpingshort.wav"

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
local function sound(speed, volume)
	local s = make("Sound", { SoundId = PING, PlaybackSpeed = speed, Volume = volume or 0.6 }, SoundService)
	s:Play()
	Debris:AddItem(s, 4)
end
local function rootOf(who)
	local character = who and who.Character
	return character and character:FindFirstChild("HumanoidRootPart")
end
local function myPlot()
	local index = player:GetAttribute("PlotIndex")
	return index and world:FindFirstChild("Plot" .. index)
end

------------------------------------------------------------------
-- Intro flyover (first visit only)
------------------------------------------------------------------
local function intro()
	local camera = workspace.CurrentCamera
	local deadline = os.clock() + 20
	while (not myPlot() or not rootOf(player)) and os.clock() < deadline do task.wait(0.1) end
	local plot, root = myPlot(), rootOf(player)
	if not plot or not root or calm() then return end

	local screen = make("ScreenGui", { Name = "IntroFlyover", ScreenInsets = Enum.ScreenInsets.None, ResetOnSpawn = false, DisplayOrder = 80 }, playerGui)
	local hidden = {}
	local function clear()
		for g in pairs(hidden) do if g.Parent then g.Enabled = true end end
		camera.CameraType = Enum.CameraType.Custom
		screen:Destroy()
	end
	local ok, err = pcall(function()
		for _, g in ipairs(playerGui:GetChildren()) do
			if g:IsA("ScreenGui") and g ~= screen and g.Enabled then
				hidden[g] = true
				g.Enabled = false
			end
		end
		for _, side in ipairs({ 0, 1 }) do
			make("Frame", { AnchorPoint = Vector2.new(0, side), Position = UDim2.fromScale(0, side), Size = UDim2.fromScale(1, 0.11),
				BackgroundColor3 = Color3.new() }, screen)
		end
		local title = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.fromScale(0.86, 0.13),
			BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = GOLD, Text = "" }, screen)
		make("UIStroke", { Color = INK, Thickness = 4 }, title)
		local pop = make("UIScale", {}, title)
		local skipped = false
		local skip = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -72, 1, -14), Size = UDim2.fromOffset(92, 34),
			BackgroundColor3 = Color3.fromRGB(22, 20, 28), BackgroundTransparency = 0.2, Text = "SKIP", TextColor3 = WHITE,
			Font = Enum.Font.GothamBold, TextSize = 15, ZIndex = 3 }, screen)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, skip)
		skip.Activated:Connect(function() skipped = true end)

		local base = plot:FindFirstChild("CollectPad", true)
		local home = base and base.Position or root.Position
		local out = (home * Vector3.new(1, 0, 1)).Unit -- from the plaza towards your base
		local side = Vector3.new(-out.Z, 0, out.X)
		local shots = {
			{ "STEAL A GEM!", 2,
				CFrame.lookAt(-out * 150 + side * 60 + Vector3.new(0, 95, 0), Vector3.new(0, 5, 0)),
				CFrame.lookAt(-out * 75 + side * 45 + Vector3.new(0, 48, 0), Vector3.new(0, 4, 0)) },
			{ "OPEN CRATES. STEAL GEMS.", 1.7,
				CFrame.lookAt(side * 55 + Vector3.new(0, 26, 0), out * 40 + Vector3.new(0, 4, 0)),
				CFrame.lookAt(out * 45 + side * 34 + Vector3.new(0, 22, 0), home + Vector3.new(0, 8, 0)) },
			{ "THIS IS YOUR BASE", 1.6,
				CFrame.lookAt(home - out * 58 + side * 16 + Vector3.new(0, 24, 0), home + Vector3.new(0, 7, 0)),
				CFrame.lookAt(home - out * 38 + side * 6 + Vector3.new(0, 14, 0), home + Vector3.new(0, 6, 0)) },
		}
		camera.CameraType = Enum.CameraType.Scriptable
		for i, shot in ipairs(shots) do
			if skipped then break end
			title.Text = shot[1]
			pop.Scale = 0.6
			tween(pop, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
			sound(({ 1, 1.26, 1.5 })[i], 0.6)
			local start = os.clock()
			while not skipped and os.clock() - start < shot[2] do
				camera.CFrame = shot[3]:Lerp(shot[4], TweenService:GetValue((os.clock() - start) / shot[2], Enum.EasingStyle.Sine, Enum.EasingDirection.InOut))
				RunService.RenderStepped:Wait()
			end
		end
	end)
	clear()
	if not ok then warn("Intro failed:", err) end
end

task.spawn(function()
	while player:GetAttribute("TutorialDone") == nil do task.wait(0.05) end
	if player:GetAttribute("TutorialDone") then return end
	player:SetAttribute("IntroPlaying", true) -- the starter colour picker waits for this
	local ok, err = pcall(intro)
	if not ok then warn("Intro failed:", err) end
	player:SetAttribute("IntroPlaying", nil)
end)

------------------------------------------------------------------
-- Steal chases
------------------------------------------------------------------
do
	local gui = make("ScreenGui", { Name = "Chase", ScreenInsets = Enum.ScreenInsets.None, ResetOnSpawn = false, DisplayOrder = 3 }, playerGui)
	local edges = {}
	for i, e in ipairs({ { 0, 0, 1, 0.16, 90 }, { 0, 0.84, 1, 0.16, 270 }, { 0, 0, 0.1, 1, 0 }, { 0.9, 0, 0.1, 1, 180 } }) do
		local f = make("Frame", { Position = UDim2.fromScale(e[1], e[2]), Size = UDim2.fromScale(e[3], e[4]), BackgroundTransparency = 1 }, gui)
		make("UIGradient", { Rotation = e[5], Transparency = NumberSequence.new(0, 1) }, f)
		edges[i] = f
	end
	local info = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -156), Size = UDim2.new(0.7, 0, 0, 30),
		BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, Visible = false }, gui)
	make("UIStroke", { Color = INK, Thickness = 2.5 }, info)

	local mine = Instance.new("Attachment")
	local theirs = make("Attachment", {}, workspace.Terrain)
	local beam = make("Beam", { Attachment1 = theirs, Width0 = 0.9, Width1 = 0.9, FaceCamera = true, LightEmission = 1, TextureSpeed = 3,
		Texture = "rbxasset://textures/particles/sparkles_main.dds", TextureMode = Enum.TextureMode.Static, TextureLength = 3, Enabled = false },
		workspace.Terrain)

	local function tempo(speed)
		local music = SoundService:FindFirstChild("BackgroundMusic")
		if music then tween(music, 0.6, { PlaybackSpeed = speed }) end
	end
	local function stamp(text, color, good)
		local t = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.36), Size = UDim2.fromScale(0.8, 0.15),
			BackgroundTransparency = 1, Font = Enum.Font.FredokaOne, TextScaled = true, TextColor3 = color, Text = text, Rotation = -4 }, gui)
		local line = make("UIStroke", { Color = INK, Thickness = 5 }, t)
		local scale = make("UIScale", { Scale = calm() and 1 or 2.4 }, t)
		tween(scale, 0.28, { Scale = 1 }, Enum.EasingStyle.Back)
		sound(good and 1.5 or 0.55, 0.9)
		task.delay(0.12, sound, good and 2 or 0.4, 0.9)
		task.delay(1.3, function()
			tween(t, 0.35, { TextTransparency = 1 })
			tween(line, 0.35, { Transparency = 1 })
		end)
		Debris:AddItem(t, 1.8)
	end

	local thieves = {} -- [userId] = true while someone runs off with your loot
	local heist        -- true while you run with someone else's
	local running = false
	local function run()
		if running then return end
		running = true
		tempo(1.22)
		task.spawn(function()
			while heist or next(thieves) do
				local root = rootOf(player)
				local target, text, color
				if heist then
					local plot = myPlot()
					local pad = plot and plot:FindFirstChild("CollectPad", true)
					target, text, color = pad and pad.Position, "RUN HOME!", GOLD
				else
					local thief = Players:GetPlayerByUserId((next(thieves)))
					if not thief then
						thieves[(next(thieves))] = nil -- left the server
						continue
					end
					local r = rootOf(thief)
					target, text, color = r and r.Position, "CATCH " .. thief.DisplayName:upper() .. "!", RED
				end
				local glow = calm() and 0.65 or 0.58 + math.sin(os.clock() * 7) * 0.17
				for _, f in ipairs(edges) do
					f.BackgroundColor3, f.BackgroundTransparency = color, glow
				end
				info.Visible, info.TextColor3 = true, color
				-- phones: above the thief warning, not under it
				info.Position = gui.AbsoluteSize.Y < 500 and UDim2.fromScale(0.5, 0.36) or UDim2.new(0.5, 0, 1, -156)
				if root and target then
					if mine.Parent ~= root then
						mine:Destroy()
						mine = make("Attachment", {}, root)
						beam.Attachment0 = mine
					end
					theirs.WorldPosition = target
					beam.Color, beam.Enabled = ColorSequence.new(color), true
					info.Text = text .. "  " .. math.floor((target - root.Position).Magnitude) .. " studs"
				else
					beam.Enabled = false
					info.Text = text
				end
				RunService.Heartbeat:Wait()
			end
			for _, f in ipairs(edges) do f.BackgroundTransparency = 1 end
			info.Visible, beam.Enabled, running = false, false, false
			tempo(1)
		end)
	end

	shopEvent.OnClientEvent:Connect(function(kind, data)
		if type(data) ~= "table" then return end
		if kind == "StealAlert" and data.Thief then
			thieves[data.Thief] = true
			run()
		elseif kind == "StealEnded" and data.Thief and thieves[data.Thief] then
			thieves[data.Thief] = nil
			stamp(data.Saved and "SAVED!" or "STOLEN!", data.Saved and GREEN or RED, data.Saved)
		elseif kind == "HeistStarted" then
			heist = true
			run()
		elseif kind == "HeistEnded" and heist then
			heist = nil
			stamp(data.Lost and "LOST IT!" or "GOT AWAY!", data.Lost and RED or GOLD, not data.Lost)
		end
	end)
end

------------------------------------------------------------------
-- Next goal bar
------------------------------------------------------------------
do
	local gui = make("ScreenGui", { Name = "NextGoal", ResetOnSpawn = false }, playerGui)
	local bar = make("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 8), Size = UDim2.fromOffset(270, 44),
		BackgroundColor3 = Color3.fromRGB(22, 20, 28), BackgroundTransparency = 0.12, Visible = false }, gui)
	make("UICorner", { CornerRadius = UDim.new(0, 12) }, bar)
	local edge = make("UIStroke", { Color = GOLD, Thickness = 2 }, bar)
	local scale = make("UIScale", {}, bar)
	local text = make("TextLabel", { Position = UDim2.fromOffset(12, 4), Size = UDim2.new(1, -24, 0, 20), BackgroundTransparency = 1,
		Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = WHITE, Text = "" }, bar)
	local track = make("Frame", { Position = UDim2.fromOffset(12, 28), Size = UDim2.new(1, -24, 0, 9), BackgroundColor3 = Color3.fromRGB(62, 56, 78) }, bar)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, track)
	local fill = make("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = GOLD }, track)
	make("UICorner", { CornerRadius = UDim.new(1, 0) }, fill)

	local function short(n)
		for _, s in ipairs({ { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if n >= s[1] then return (string.format("%.1f", math.floor(n / s[1] * 10) / 10):gsub("%.0$", "")) .. s[2] end
		end
		return tostring(math.floor(n))
	end
	local lastGoal, lastNow
	local function update()
		local goal, now, max = player:GetAttribute("GoalText"), player:GetAttribute("GoalNow") or 0, player:GetAttribute("GoalMax") or 1
		local kind = player:GetAttribute("GoalKind")
		-- event timers use the same spot, and open menus need the space
		local announcer = playerGui:FindFirstChild("GemAnnouncer")
		local timer = announcer and announcer:FindFirstChildWhichIsA("TextLabel")
		local low = timer and timer.Visible and timer.AbsolutePosition.Y < 40
		bar.Visible = goal ~= nil and not player:GetAttribute("MenuCoversBuffs") and not playerGui:FindFirstChild("GemTutorial")
		if not goal then lastGoal = nil return end
		bar.Position = UDim2.new(0.5, 0, 0, low and 56 or 8)
		text.Text = kind == "Gems" and ("NEXT: " .. goal .. "  " .. short(math.min(now, max)) .. "/" .. short(max) .. " Gems")
			or kind == "Cash" and ("NEXT: " .. goal .. "  $" .. short(math.min(now, max)) .. "/$" .. short(max)) or goal
		local done = kind == "Gems" and now >= max or kind == "Done"
		if kind == "Gems" and done then text.Text = "BUY " .. goal:upper() .. "! Green pad in your base" end
		edge.Color, fill.BackgroundColor3 = done and GREEN or GOLD, done and GREEN or GOLD
		tween(fill, 0.4, { Size = UDim2.fromScale(math.clamp(now / max, 0, 1), 1) })
		if lastGoal and (lastGoal ~= goal or (done and (lastNow or 0) < max)) then
			scale.Scale = 1.15 -- goal reached, or a new one
			tween(scale, 0.4, { Scale = 1 }, Enum.EasingStyle.Back)
			sound(1.5, 0.4)
		end
		lastGoal, lastNow = goal, now
	end
	task.spawn(function()
		while true do
			local ok, err = pcall(update)
			if not ok then warn("Goal bar:", err) end
			task.wait(0.5)
		end
	end)
end
