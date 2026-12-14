--[[
	Gem Tycoon: shows each player only the prompts meant for them.
	The server tags base prompts "GemPrompt" and sets:
	  Active   = should it be usable right now
	  Audience = "Owner" (base owner only) or "Others" (everyone except the owner)
	  OwnerId  = UserId of the base owner (0 = nobody)
	This only changes what YOU see. The server still checks everything.
]]

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local TAG = "GemPrompt"

local function update(prompt)
	local active = prompt:GetAttribute("Active") == true
	local audience = prompt:GetAttribute("Audience")
	local ownerId = prompt:GetAttribute("OwnerId") or 0
	local isOwner = ownerId ~= 0 and ownerId == player.UserId

	local show = active
		and ((audience == "Owner" and isOwner) or (audience == "Others" and ownerId ~= 0 and not isOwner))
	if show and prompt:GetAttribute("IsSteal") then
		local plot = prompt:FindFirstAncestorOfClass("Model")
		if plot and plot:GetAttribute("DoorLocked") then
			local floor = plot:FindFirstChild("Floor")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local top = plot:GetAttribute("InteriorTop")
			show = false
			if floor and root and top then
				local rel = floor.CFrame:PointToObjectSpace(root.Position)
				local half = floor.Size / 2
				show = math.abs(rel.X) <= half.X and math.abs(rel.Z) <= half.Z
					and rel.Y >= half.Y and rel.Y + half.Y < top
			end
		end
	end
	if prompt.Enabled ~= show then
		prompt.Enabled = show
	end
end

while true do
	for _, prompt in ipairs(CollectionService:GetTagged(TAG)) do
		update(prompt)
	end
	task.wait(0.2)
end
