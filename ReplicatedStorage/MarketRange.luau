-- One session per stall window. Ordinary menu opens have no range restriction.
local player = game:GetService("Players").LocalPlayer
local active = {}
return function(window, counter, page)
	if typeof(counter) ~= "Vector3" then return end
	local session = {}
	active[window] = session
	local screen = window:IsA("ScreenGui")
	local function endSession()
		if active[window] == session then active[window] = nil end
	end
	local state = window:GetPropertyChangedSignal(screen and "Enabled" or "Visible"):Connect(endSession)
	local tab = page and page:GetPropertyChangedSignal("Visible"):Connect(endSession)
	local character = player.Character
	task.spawn(function()
		while active[window] == session and window.Parent do
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not root or character ~= player.Character or (root.Position - counter).Magnitude > 13 then
				if screen then window.Enabled = false
				elseif page then window.Visible = false
				else window:Destroy() end
				break
			end
			task.wait(0.15)
		end
		endSession()
		state:Disconnect()
		if tab then tab:Disconnect() end
	end)
end