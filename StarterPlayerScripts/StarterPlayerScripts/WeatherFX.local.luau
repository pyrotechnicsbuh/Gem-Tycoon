--[[
	Gem Tycoon: weather effects that only need to exist on your screen.
	Snowstorm: snow falls around your camera while workspace has "SnowstormEndsAt".
]]

local RunService = game:GetService("RunService")
local camera = workspace.CurrentCamera

local snowPart = Instance.new("Part")
snowPart.Name = "SnowFX"
snowPart.Anchored = true
snowPart.CanCollide = false
snowPart.CanQuery = false
snowPart.CanTouch = false
snowPart.Transparency = 1
snowPart.Size = Vector3.new(120, 1, 120)

local snow = Instance.new("ParticleEmitter")
snow.Texture = "rbxasset://textures/particles/sparkles_main.dds"
snow.Color = ColorSequence.new(Color3.new(1, 1, 1))
snow.LightEmission = 0.3
snow.Size = NumberSequence.new(0.35, 0.25)
snow.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.1, 0.1),
	NumberSequenceKeypoint.new(0.9, 0.2),
	NumberSequenceKeypoint.new(1, 1),
})
snow.Lifetime = NumberRange.new(5, 7)
snow.Rate = 400
snow.Speed = NumberRange.new(8, 12)
snow.SpreadAngle = Vector2.new(15, 15)
snow.EmissionDirection = Enum.NormalId.Bottom
snow.Acceleration = Vector3.new(3, 0, 1) -- a little wind
snow.RotSpeed = NumberRange.new(-60, 60)
snow.Enabled = false
snow.Parent = snowPart

-- Rain: thin fast streaks (same cloud part, different emitter) + a soft rain sound
local rain = Instance.new("ParticleEmitter")
rain.Color = ColorSequence.new(Color3.fromRGB(215, 230, 255))
rain.LightEmission = 0.5
rain.Brightness = 2
rain.Size = NumberSequence.new(0.22)
rain.Squash = NumberSequence.new(-4) -- stretched into streaks
rain.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 1),
	NumberSequenceKeypoint.new(0.08, 0.15),
	NumberSequenceKeypoint.new(0.9, 0.2),
	NumberSequenceKeypoint.new(1, 1),
})
rain.Lifetime = NumberRange.new(1, 1.3)
rain.Rate = 1400
rain.Speed = NumberRange.new(45, 55)
rain.SpreadAngle = Vector2.new(4, 4)
rain.EmissionDirection = Enum.NormalId.Bottom
rain.Orientation = Enum.ParticleOrientation.VelocityParallel
rain.Enabled = false
rain.Parent = snowPart
local rainSound = Instance.new("Sound")
rainSound.SoundId = "rbxassetid://9112856394" -- "Rain On Window 1" loop (Pro Sound Effects, free)
rainSound.Looped = true
rainSound.Volume = 0.25
rainSound.Parent = game:GetService("SoundService")

local snowOn, rainOn = false, false
local function update()
	snowOn = workspace:GetAttribute("SnowstormEndsAt") ~= nil
	rainOn = workspace:GetAttribute("RainEndsAt") ~= nil
	snow.Enabled = snowOn
	rain.Enabled = rainOn
	snowPart.Parent = (snowOn or rainOn) and workspace or nil
	if rainOn and not rainSound.IsPlaying then rainSound:Play() elseif not rainOn then rainSound:Stop() end
end
update()
workspace:GetAttributeChangedSignal("SnowstormEndsAt"):Connect(update)
workspace:GetAttributeChangedSignal("RainEndsAt"):Connect(update)

-- Keep the snow cloud above the camera, and stop it when you're under a roof
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local underRoof = false
task.spawn(function()
	while true do
		if snowPart.Parent then
			local character = game:GetService("Players").LocalPlayer.Character
			rayParams.FilterDescendantsInstances = { snowPart, character }
			local hit = workspace:Raycast(camera.CFrame.Position, Vector3.new(0, 60, 0), rayParams)
			underRoof = hit ~= nil and hit.Instance.Transparency < 1
			snow.Enabled = snowOn and not underRoof
			rain.Enabled = rainOn and not underRoof
			rainSound.Volume = underRoof and 0.1 or 0.25 -- muffled indoors
		end
		task.wait(0.3)
	end
end)
RunService.RenderStepped:Connect(function()
	if snowPart.Parent then
		snowPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 35, 0))
	end
end)
