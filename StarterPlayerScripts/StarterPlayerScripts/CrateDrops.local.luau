--[[
	Gem Tycoon: crates falling from the sky.
	While a crate falls: a glowing streak behind it and a target on the ground where it will land.
	On impact: a thud, a dust ring and a small shake if you're close.
	Better crates get a bigger show, and Rare or better keep a beam of light until someone grabs them.
	Only what you see: the server drops the crate and its physics decide where it lands.
]]

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")
local GuiService = game:GetService("GuiService")
local Debris = game:GetService("Debris")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local world = workspace:WaitForChild("GemTycoon")
local crates = world:WaitForChild("Crates")
local WHITE = Color3.new(1, 1, 1)
local VIEW = 260 -- studs: no effects for crates further away than this

-- How special a crate is, by colour: 0 Common, 1 Uncommon, 2 Rare, 3 Epic, 4 Legendary and beyond
local rank = {}
do
	local ok, catalog = pcall(function()
		return HttpService:JSONDecode(game:GetService("ReplicatedStorage"):WaitForChild("GemCatalog").Value)
	end)
	local ranks = { Common = 0, Uncommon = 1, Rare = 2, Epic = 3 }
	for _, c in ipairs(ok and catalog.Crates or {}) do
		rank[c.Color:lower()] = c.Event == "Christmas 2026" and 1 or ranks[c.Name] or 4
	end
end

local function calm()
	local ok, reduced = pcall(function() return GuiService.ReducedMotionEnabled end)
	return ok and reduced == true
end
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do o[k] = v end
	o.Parent = parent
	return o
end
local function ghost(props)
	props.Anchored, props.CanCollide, props.CanTouch, props.CanQuery, props.CastShadow = true, false, false, false, false
	return make("Part", props, workspace)
end
local function tween(o, seconds, goal, style, direction)
	local t = TweenService:Create(o, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
	t:Play()
	return t
end
local function flat(position, size, color, transparency)
	return ghost({ Name = "DropRing", Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = transparency,
		Size = Vector3.new(0.12, size, size), CFrame = CFrame.new(position + Vector3.new(0, 0.12, 0)) * CFrame.Angles(0, 0, math.pi / 2) })
end
local function sound(part, file, speed, volume, reach)
	local s = make("Sound", { SoundId = "rbxasset://sounds/" .. file, PlaybackSpeed = speed, Volume = volume, RollOffMode = Enum.RollOffMode.InverseTapered,
		RollOffMinDistance = 12, RollOffMaxDistance = reach }, part)
	s:Play()
	return s
end

local shaking = false
local function shake(strength)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if shaking or not humanoid or calm() then return end
	shaking = true
	task.spawn(function()
		local start = os.clock()
		while humanoid.Parent and os.clock() - start < 0.3 do
			local s = strength * (1 - (os.clock() - start) / 0.3)
			humanoid.CameraOffset = Vector3.new((math.random() - 0.5) * s, (math.random() - 0.5) * s, 0)
			RunService.RenderStepped:Wait()
		end
		humanoid.CameraOffset = Vector3.zero
		shaking = false
	end)
end

local function distance(position)
	local camera = workspace.CurrentCamera
	return camera and (camera.CFrame.Position - position).Magnitude or math.huge
end

local function impact(crate, ground, color, level)
	local base = ghost({ Name = "DropImpact", Size = Vector3.one, Transparency = 1, Position = ground + Vector3.new(0, 0.6, 0) })
	Debris:AddItem(base, 3)
	sound(base, "collide.wav", 0.75 - level * 0.05, 0.7, 150)
	sound(base, "Kerplunk.wav", 0.6, 0.5, 120)
	if level >= 3 then sound(base, "impact_explosion_03.mp3", 1.25, 0.35 + level * 0.05, 220) end
	local few = calm()
	local dust = make("ParticleEmitter", { Texture = "rbxasset://textures/particles/smoke_main.dds", Rate = 0, Color = ColorSequence.new(Color3.fromRGB(225, 215, 195)),
		Speed = NumberRange.new(9, 17), SpreadAngle = Vector2.new(85, 85), EmissionDirection = Enum.NormalId.Top, Drag = 5, Lifetime = NumberRange.new(0.5, 0.9),
		Transparency = NumberSequence.new(0.45, 1), Rotation = NumberRange.new(0, 360),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4) }) }, base)
	dust:Emit(few and 4 or 10 + level * 2)
	local sparks = make("ParticleEmitter", { Rate = 0, Color = ColorSequence.new(color, color:Lerp(WHITE, 0.5)), LightEmission = 0.8, Speed = NumberRange.new(14, 26 + level * 3),
		SpreadAngle = Vector2.new(60, 60), Acceleration = Vector3.new(0, -45, 0), Lifetime = NumberRange.new(0.5, 0.95),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.75), NumberSequenceKeypoint.new(1, 0) }) }, base)
	sparks:Emit(few and 4 or 12 + level * 8)
	for i = 1, level >= 2 and 2 or 1 do
		task.delay((i - 1) * 0.12, function()
			local r = flat(ground, 2, i == 1 and WHITE or color, 0.3)
			local size = 14 + level * 5
			tween(r, 0.5, { Size = Vector3.new(0.12, size, size), Transparency = 1 }, Enum.EasingStyle.Quart)
			Debris:AddItem(r, 0.55)
		end)
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local away = root and (root.Position - ground).Magnitude or math.huge
	if away < 45 + level * 15 then shake((0.35 + level * 0.15) * (1 - away / (60 + level * 20))) end

	-- Rare or better: a beam marks it until it's taken
	if level >= 2 then
		local width = 0.7 + level * 0.35
		local beam = ghost({ Name = "DropBeam", Shape = Enum.PartType.Cylinder, Material = Enum.Material.Neon, Color = color, Transparency = 1,
			Size = Vector3.new(70, 0.2, 0.2), CFrame = CFrame.new(ground + Vector3.new(0, 35, 0)) * CFrame.Angles(0, 0, math.pi / 2) })
		tween(beam, 0.5, { Size = Vector3.new(70, width, width), Transparency = 0.62 }, Enum.EasingStyle.Back)
		task.spawn(function()
			while crate.Parent == crates and not crate:GetAttribute("Taken") do
				local p = crate.Position
				beam.CFrame = CFrame.new(p.X, ground.Y + 35, p.Z) * CFrame.Angles(0, 0, math.pi / 2)
				task.wait(0.25)
			end
			tween(beam, 0.35, { Transparency = 1, Size = Vector3.new(70, 0.1, 0.1) })
			Debris:AddItem(beam, 0.4)
		end)
	end
end

local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude

local function watch(crate)
	if not crate:IsA("BasePart") or crate.Name ~= "Crate" then return end
	task.wait() -- let its position arrive
	if crate.Parent ~= crates or distance(crate.Position) > VIEW then return end
	local ignore = { crates }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(ignore, p.Character) end end
	params.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(crate.Position, Vector3.new(0, -300, 0), params)
	if not hit or crate.Position.Y - hit.Position.Y < 14 then return end -- put down by a player, or already here

	local ground, height = hit.Position, crate.Position.Y - hit.Position.Y
	local color = crate.Color
	local level = rank[color:ToHex():lower()] or 0
	local bin = {}
	local function keep(o) table.insert(bin, o) return o end

	-- streak
	local w = 1.1 + level * 0.2
	local a = keep(make("Attachment", { Position = Vector3.new(w, 1, 0) }, crate))
	local b = keep(make("Attachment", { Position = Vector3.new(-w, 1, 0) }, crate))
	keep(make("Trail", { Attachment0 = a, Attachment1 = b, FaceCamera = true, LightEmission = 0.9, LightInfluence = 0, Lifetime = 0.45 + level * 0.08,
		Color = ColorSequence.new(WHITE:Lerp(color, 0.35), color), Transparency = NumberSequence.new(0.15, 1), WidthScale = NumberSequence.new(1, 0.1) }, crate))
	local spark = keep(make("ParticleEmitter", { Rate = calm() and 8 or 25 + level * 14, Color = ColorSequence.new(color:Lerp(WHITE, 0.4)), LightEmission = 0.9,
		Speed = NumberRange.new(1, 4), SpreadAngle = Vector2.new(180, 180), Lifetime = NumberRange.new(0.4, 0.8),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7 + level * 0.12), NumberSequenceKeypoint.new(1, 0) }) }, crate))
	keep(make("PointLight", { Color = color, Range = 16 + level * 4, Brightness = 2 }, crate))
	local whistle = keep(sound(crate, "swoosh.wav", 0.55, 0.5, 110))
	whistle.Looped = level >= 2

	-- landing target
	local target = keep(flat(ground, 13 + level * 3, color, 0.62))
	local core = keep(flat(ground + Vector3.new(0, 0.03, 0), 1, color:Lerp(Color3.new(), 0.25), 0.35))

	local full, deadline, landed = target.Size.Y, os.clock() + 6, false
	while crate.Parent == crates and not crate:GetAttribute("Taken") and os.clock() < deadline do
		local left = crate.Position.Y - ground.Y
		if left < 2.6 then landed = true break end
		local k = 1 - math.clamp(left / height, 0, 1)
		local ring = full * (1 - k) + 4 * k
		target.Size, target.Transparency = Vector3.new(0.12, ring, ring), 0.62 - k * 0.32
		core.Size = Vector3.new(0.12, 1 + k * 3, 1 + k * 3)
		RunService.Heartbeat:Wait()
	end
	spark.Rate = 0
	target:Destroy()
	core:Destroy()
	if landed then impact(crate, ground, color, level) end
	task.wait(0.6)
	for _, o in ipairs(bin) do if o.Parent then o:Destroy() end end
end

crates.ChildAdded:Connect(function(c)
	local ok, err = pcall(watch, c)
	if not ok then warn("Crate drop effect:", err) end
end)
