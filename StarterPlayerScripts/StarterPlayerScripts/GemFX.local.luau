--[[
	Gem Tycoon: gentle animation for gems on display stands (only on your screen,
	so it costs the server nothing).
	  - every gem slowly spins and bobs
	  - Rainbow gems' outlines cycle through colours
	Gems being carried (not anchored) are left alone.
]]

local RunService = game:GetService("RunService")
local world = workspace:WaitForChild("GemTycoon")

local orbits={}
local gems = {} -- [part] = { Base = CFrame, Phase = number, BaseColor = Color3 }

local function track(part)
	if part:IsA("BasePart") and part.Name=="GemPiece" and part.Parent and part.Parent.Name=="GemDisplay" then
		local speed=part:GetAttribute("OrbitSpeed")
		local weld=part:FindFirstChildOfClass("Weld")
		if speed and weld then orbits[weld]={base=weld.C0,speed=speed,root=part.Parent} end
	end
	if part.Name ~= "GemDisplay" or not part:IsA("BasePart") or gems[part] then return end
	gems[part] = { Base = part.CFrame, Phase = math.random() * math.pi * 2, BaseColor = part.Color }
end

for _, d in ipairs(world:GetDescendants()) do
	track(d)
end
world.DescendantAdded:Connect(track)

-- Luxury "Rainbow" base items (trim, lanterns) are tagged RainbowFX by the server
local CollectionService = game:GetService("CollectionService")

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	local hue = (t * 0.12) % 1
	for _, part in ipairs(CollectionService:GetTagged("RainbowFX")) do
		local c = Color3.fromHSV(hue, 0.75, 1)
		part.Color = c
		local light = part:FindFirstChildOfClass("PointLight")
		if light then light.Color = c end
	end
	local camera=workspace.CurrentCamera
	local eye=camera and camera.CFrame.Position
	for weld,orbit in pairs(orbits) do
		local root=orbit.root
		if not weld.Parent or not root:IsDescendantOf(world) then orbits[weld]=nil
		elseif root.Anchored and eye and (root.Position-eye).Magnitude<105 then
			weld.C0=CFrame.Angles(0,t*orbit.speed,0)*orbit.base
		end
	end
	for part, info in pairs(gems) do
		if not part.Parent then
			gems[part] = nil
		elseif part.Anchored and eye then
			-- Far displays keep their pose. Sample visible distant animation at 10 Hz.
			local distance=(info.Base.Position-eye).Magnitude
			if distance>105 then
				if distance>300 or t<(info.nextFrame or 0) then continue end
				info.nextFrame=t+.1
				if not select(2,camera:WorldToViewportPoint(info.Base.Position)) then continue end
			end
			-- slow float: drifts up and down about 0.35 studs every ~7 seconds, slow turn
			local bob = math.sin(t * 0.9 + info.Phase) * 0.35
			local spin = (t * 0.3 + info.Phase) % (math.pi * 2)
			part.CFrame = CFrame.new(info.Base.Position + Vector3.new(0, bob, 0))
				* CFrame.Angles(0, spin, 0) * info.Base.Rotation
			if part:GetAttribute("Rainbow") then
				-- Rainbow gems slowly shift through colours (blended with their own colour) and glow along
				local c = Color3.fromHSV((t * 0.2 + info.Phase) % 1, 0.7, 1)
				if info.BaseColor then
					part.Color = info.BaseColor:Lerp(c, 0.45)
				end
				-- built gem models: the gem-coloured pieces (tagged Tint) shift too
				if not info.Pieces then
					local found = {}
					for _, d in ipairs(part:GetChildren()) do
						if d:IsA("BasePart") and d:GetAttribute("Tint") then found[d] = d.Color end
					end
					if next(found) or part.Transparency < 1 then info.Pieces = found end -- wait until pieces arrive
				end
				if info.Pieces then
					for d, base in pairs(info.Pieces) do
						d.Color = base:Lerp(c, 0.45)
					end
				end
				local glow = part:FindFirstChild("MutationGlow")
				if glow then glow.Color = c end
			end
		end
	end
end)
