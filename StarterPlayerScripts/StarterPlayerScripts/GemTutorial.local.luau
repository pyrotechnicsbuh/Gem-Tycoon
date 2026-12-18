--[[
	Gem Tycoon: first-time tutorial.
	Shows a hint at the top of the screen and a glowing line from you to where
	you need to go, step by step:
	  1. Grab a crate in the plaza
	  2. Take it to your workbench
	  3. Wait for it to unbox, then open it
	  4. Collect your cash on the yellow pad
	Finishes (and never shows again) once you collect cash for the first time.
]]

local Players = game:GetService("Players")

local player = Players.LocalPlayer
local world = workspace:WaitForChild("GemTycoon")

-- Wait until the server says whether we've done the tutorial
while player:GetAttribute("TutorialDone") == nil do
	task.wait(0.5)
end
if player:GetAttribute("TutorialDone") then
	return
end

-- Hint label
local gui = Instance.new("ScreenGui")
gui.Name = "GemTutorial"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local hint = Instance.new("TextLabel")
hint.AnchorPoint = Vector2.new(0.5, 0)
hint.Position = UDim2.new(0.5, 0, 0, 60)
hint.Size = UDim2.new(0.6, 0, 0, 50)
hint.BackgroundColor3 = Color3.fromRGB(22, 20, 28)
hint.BackgroundTransparency = 0.15
hint.TextColor3 = Color3.fromRGB(255, 210, 80)
hint.Font = Enum.Font.GothamBlack
hint.TextScaled = true
hint.TextWrapped = true
hint.Text = ""
hint.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 12)
corner.Parent = hint
local pad = Instance.new("UIPadding")
pad.PaddingLeft = UDim.new(0, 14)
pad.PaddingRight = UDim.new(0, 14)
pad.PaddingTop = UDim.new(0, 8)
pad.PaddingBottom = UDim.new(0, 8)
pad.Parent = hint
local limit = Instance.new("UITextSizeConstraint")
limit.MaxTextSize = 26
limit.Parent = hint

-- Guide line from the player to the target
local beam = Instance.new("Beam")
beam.Color = ColorSequence.new(Color3.fromRGB(255, 210, 80))
beam.LightEmission = 1
beam.Width0 = 0.6
beam.Width1 = 0.6
beam.FaceCamera = true
beam.TextureSpeed = 2
beam.Texture = "rbxasset://textures/particles/sparkles_main.dds"
beam.TextureMode = Enum.TextureMode.Static
beam.TextureLength = 3
local fromAttachment = Instance.new("Attachment")
local toAttachment = Instance.new("Attachment")
toAttachment.Parent=workspace.Terrain
beam.Attachment0 = fromAttachment
beam.Attachment1 = toAttachment

local function pointAt(part)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not part then
		beam.Parent = nil
		return
	end
	if fromAttachment.Parent~=root then
		fromAttachment:Destroy()
		fromAttachment=Instance.new("Attachment",root)
		beam.Attachment0=fromAttachment
	end
	toAttachment.WorldPosition=part.Position
	beam.Parent=workspace.Terrain
end

local function myPlot()
	local index = player:GetAttribute("PlotIndex")
	return index and world:FindFirstChild("Plot" .. index)
end

local function nearestCrate()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local best, bestDistance = nil, math.huge
	for _, crate in ipairs(world:WaitForChild("Crates"):GetChildren()) do
		if root and crate:IsA("BasePart") and not crate:GetAttribute("Taken") and crate:GetAttribute("PickupPrice")==0 then
			local d = (crate.Position - root.Position).Magnitude
			if d < bestDistance then
				best, bestDistance = crate, d
			end
		end
	end
	return best
end

local function hasGemOnStand(plot)
	for _, child in ipairs(plot:GetChildren()) do
		if child.Name == "GemDisplay" then
			return true
		end
	end
	return false
end

while not player:GetAttribute("TutorialDone") do
	local plot = myPlot()
	local character = player.Character
	if plot and character then
		local carryingCrate = player:GetAttribute("CrateCarryMode") ~= nil
		local benchCrate = plot:FindFirstChild("BenchCrate")
		if hasGemOnStand(plot) then
			hint.Text = "4/4  Walk onto the yellow pad to collect your gem's earnings"
			pointAt(plot:FindFirstChild("CollectPad"))
		elseif benchCrate then
			hint.Text = "3/4  When it says READY, hold ‘Open crate’ at your workbench"
			pointAt(benchCrate)
		elseif carryingCrate then
			hint.Text = "2/4  Take the crate to your workbench and hold Place crate"
			pointAt(plot:FindFirstChild("Workbench1"))
		else
			local crate=nearestCrate()
			hint.Text = crate and "1/4  Follow the line to a free crate and hold Pick up" or "1/4  Wait for a free crate to drop in the plaza"
			pointAt(crate)
		end
	else
		beam.Parent=nil
		hint.Text=""
	end
	task.wait(0.5)
end

-- Finished
beam:Destroy()
fromAttachment:Destroy()
toAttachment:Destroy()
hint.Text = "You've got it! Upgrade your base, prestige, and watch out for thieves"
task.delay(6, function()
	gui:Destroy()
end)
