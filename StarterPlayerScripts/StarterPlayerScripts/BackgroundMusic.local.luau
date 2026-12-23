--[[
	Gem Tycoon: background music. Cheerful acoustic / ukulele tracks from APM Music
	(Roblox's licensed library, free to use in any game). Shuffles through the list.
	A small button under the Menu button turns it on and off.
]]

local Players = game:GetService("Players")
local SoundService = game:GetService("SoundService")

local PLAYLIST = {
	9038622067, -- Lakefront Days (Ukulele Version)
	1839580471, -- Happy Forever Ukulele
	1840007459, -- Sail Boat
	9046672003, -- Strumming Stroll
	1847062807, -- Little Things
}
local VOLUME = 0.25

local sound = Instance.new("Sound")
sound.Name = "BackgroundMusic"
local owner=game:GetService("Players").LocalPlayer
local function adjust()
	sound.Volume=(owner:GetAttribute("MusicVolume") or VOLUME*100)/100
end
owner:GetAttributeChangedSignal("MusicVolume"):Connect(adjust)
adjust()
sound.Parent = SoundService

local order = {}
local index = 0
local function shuffle()
	order = table.clone(PLAYLIST)
	for i = #order, 2, -1 do
		local j = math.random(1, i)
		order[i], order[j] = order[j], order[i]
	end
	index = 0
end

local muted = false
local function playNext()
	index += 1
	if index > #order then shuffle() index = 1 end
	sound.SoundId = "rbxassetid://" .. order[index]
	if not muted then
		sound:Play()
	end
end
sound.Ended:Connect(playNext)
shuffle()
task.delay(2, playNext)

-- Music on/off button
local gui = Instance.new("ScreenGui")
gui.Name = "MusicButton"
gui.ResetOnSpawn = false
gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

local button = Instance.new("TextButton")
button.AnchorPoint = Vector2.new(0, 0.5)
button.Position = UDim2.new(0, 10, 0.5, 46)
button.Size = UDim2.fromOffset(132, 30)
button.BackgroundColor3 = Color3.fromRGB(22, 20, 28)
button.TextColor3 = Color3.fromRGB(255, 210, 80)
button.Font = Enum.Font.GothamBold
button.TextSize = 15
button.Text = "Music: ON"
button.Parent = gui
local corner = Instance.new("UICorner")
corner.CornerRadius = UDim.new(0, 8)
corner.Parent = button

-- "Friends in" button: lets your Roblox friends walk through your locked door (saved)
do
	local shopFunction = game:GetService("ReplicatedStorage"):WaitForChild("ShopFunction")
	local friends = button:Clone()
	friends.Name = "FriendsDoor"
	friends.Position = UDim2.new(0, 10, 0.5, 82)
	friends.Text = "Friends in: ..."
	friends.Parent = gui
	local function show(result)
		if result and result.ok then
			friends.Text = result.on and "Friends in: ON" or "Friends in: OFF"
			friends.TextColor3 = result.on and Color3.fromRGB(120, 235, 130) or Color3.fromRGB(255, 210, 80)
		end
	end
	task.spawn(function()
		task.wait(3) -- let your save load first
		local ok, result = pcall(function() return shopFunction:InvokeServer("FriendsDoor") end)
		if ok then show(result) end
	end)
	friends.MouseButton1Click:Connect(function()
		local ok, result = pcall(function() return shopFunction:InvokeServer("FriendsDoor", "Toggle") end)
		if ok then show(result) end
	end)
	local player=game.Players.LocalPlayer
	local auto=button:Clone()
	auto.Name="AutoOpen" auto.Visible=false auto.Parent=gui
	auto.Activated:Connect(function()
		if auto.Visible then shopFunction:InvokeServer("ToggleAutoOpen") end
	end)
	local menu=player.PlayerGui:WaitForChild("GemIndexUI"):WaitForChild("Panel")
	local more=button:Clone()
	more.Name="QuickMenu"
	more.Parent=gui
	-- Style after cloning so every button gets its own icon and listeners.
	local M=require(script.Parent:WaitForChild("MenuStyle"))
	M.hudButton(button,"Music")
	M.hudButton(friends,"Friends")
	M.hudButton(auto,"AutoOpen")
	M.hudButton(more,"More")
	local expanded=false
	local rewards=player.PlayerGui:WaitForChild("RewardsUI"):WaitForChild("OpenRewards")
	local function layout()
		local compact=gui.AbsoluteSize.Y<520 or gui.AbsoluteSize.X<600
		if not compact or menu.Visible then expanded=false end
		more.Visible=compact and not menu.Visible
		more.Position=UDim2.new(0,10,.5,93)
		more.Size=UDim2.fromOffset(132,42)
		local count=rewards.Text:match("•%s*(%d+)")
		more.Text=expanded and "Close" or (count and "More  •  "..count or "More")
		local on=player:GetAttribute("AutoOpenOn")
		auto.Visible=on~=nil
		auto.Text=on and "Auto Open: ON" or "Auto Open: OFF"
		auto.TextColor3=on and Color3.fromRGB(120,235,130) or Color3.fromRGB(255,210,80)
		local group={button,friends}
		if auto.Visible then table.insert(group,auto) end
		for _,entry in {{"AdminPanel","Open"},{"RewardsUI","OpenRewards"}} do
			local screen=player.PlayerGui:FindFirstChild(entry[1])
			local item=screen and screen:FindFirstChild(entry[2])
			if item then table.insert(group,item) end
		end
		local step=math.clamp(math.floor((gui.AbsoluteSize.Y*.5-78)/#group),36,41)
		for i,item in ipairs(group) do
			if item.Parent==gui then
				item.Visible=not menu.Visible and (not compact or expanded)
			else
				item:SetAttribute("QuickHidden",compact and not expanded)
			end
			item.AnchorPoint=Vector2.new(0,.5)
			item.Position=UDim2.new(0,10,.5,72+(i-.5)*step)
			item.Size=UDim2.fromOffset(132,step-7)
			item.TextSize=math.min(15,step-6)
			if compact then
				local pitch=math.clamp(math.floor((gui.AbsoluteSize.Y-46)/#group),40,49)
				item.Position=UDim2.new(0,152,.5,(i-(#group+1)/2)*pitch-18)
				item.Size=UDim2.fromOffset(math.min(142,gui.AbsoluteSize.X-160),pitch-7)
				item.TextSize=15
			end
		end
	end
	more.Activated:Connect(function() expanded=not expanded layout() end)
	rewards:GetPropertyChangedSignal("Text"):Connect(layout)
	menu:GetPropertyChangedSignal("Visible"):Connect(layout)
	player:GetAttributeChangedSignal("AutoOpenOn"):Connect(layout)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(layout)
	player.PlayerGui.DescendantAdded:Connect(function(o)
		if o.Name=="Open" or o.Name=="OpenRewards" then task.defer(layout) end
	end)
	task.delay(1,layout)
	layout()
end

button.MouseButton1Click:Connect(function()
	muted = not muted
	button.Text = muted and "Music: OFF" or "Music: ON"
	if muted then
		sound:Pause()
	elseif sound.TimePosition > 0 then
		sound:Resume()
	else
		sound:Play()
	end
end)
