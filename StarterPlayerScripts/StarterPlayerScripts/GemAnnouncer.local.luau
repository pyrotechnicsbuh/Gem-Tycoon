--[[
	Gem Tycoon: shows server-wide announcements when someone unboxes a
	Secret, Mega Secret or Mythic item. Big banner + chat message + sound.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
task.spawn(function()
	while task.wait(math.random(900,1500)) do
		local channels=TextChatService:FindFirstChild("TextChannels")
		local general=channels and channels:FindFirstChild("RBXGeneral")
		if general then general:DisplaySystemMessage('<font color="#FFD868">Enjoying Steal a Gem? Like and favorite the game, and join our community!</font>') end
	end
end)
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local event = ReplicatedStorage:WaitForChild("GemAnnounce")

local STYLES = {
	Milestone = {Title="SERVER MILESTONE!", Color=Color3.fromHex("59E9C0"), Time=6, Event=true, Small=true},
	Discovery = { Title = "GLOBAL DISCOVERY", Color = Color3.fromHex("FFD875"), ChatOnly = true },
	Collector={ Title="THE COLLECTOR", Color=Color3.fromHex("F4C86A"), Event=true, ChatOnly=true },
	Suspicious = { Title="SUSPICIOUS CRATE", Color=Color3.fromRGB(211,147,255), Event=true, ChatOnly=true },
	-- Unbox announcements are chat only (no banner on screen)
	Mega = { Title = "MEGA SECRET!!!", Color = Color3.fromRGB(255, 50, 50), Time = 7, ChatOnly = true },
	Secret = { Title = "SECRET!", Color = Color3.fromRGB(255, 255, 255), Time = 5, ChatOnly = true },
	Mini = { Title = "MINI SECRET!", Color = Color3.fromRGB(255, 215, 120), Time = 4, ChatOnly = true },
	Celestial = { Title = "CELESTIAL!", Color = Color3.fromRGB(150, 190, 255), Time = 5, ChatOnly = true },
	Exotic = { Title = "EXOTIC!", Color = Color3.fromRGB(255, 215, 110), Time = 4, ChatOnly = true },
	Divine = { Title = "DIVINE CRATE", Color = Color3.fromRGB(255, 235, 160), Time = 7, Event = true, ChatOnly = true }, -- chat message only, no banner
	Mutation = { Title = "STACKED MUTATIONS!", Color = Color3.fromRGB(255, 140, 40), Time = 5, ChatOnly = true },
	Gift = { Title = "GIFT!", Color = Color3.fromRGB(255, 120, 210), Time = 5, Verb = "gifted" },
	Prestige = { Title = "PRESTIGE!", Color = Color3.fromRGB(190, 120, 255), Time = 5, Verb = "reached", ChatOnly = true },
	Stock = { Title = "RARE STOCK!", Color = Color3.fromRGB(90, 220, 110), Time = 6, Event = true, Small = true },
	CrateRain = { Title = "CRATE RAIN!", Color = Color3.fromRGB(255, 200, 60), Time = 5, Event = true },
	ServerSpeed = {Title="SERVER UNBOXING x2!",Color=Color3.fromRGB(105,201,255),Time=6,Verb="bought"},
	ServerMutation = {Title="SERVER MUTATION x2!",Color=Color3.fromRGB(235,143,255),Time=6,Verb="bought"},
	ServerLuck = { Title = "SERVER LUCK x2!", Color = Color3.fromRGB(110, 235, 120), Time = 6, Verb = "bought" },
	Summon = { Title = "EVENT SUMMONED!", Color = Color3.fromRGB(255, 170, 60), Time = 6, Verb = "summoned" },
	Title = { Title = "NEW TITLE!", Color = Color3.fromRGB(255, 215, 90), Time = 5, Verb = "unlocked the title" },
	-- event titles are just the event name: the message already says it's starting/ending
	BloodMoon = { Title = "BLOOD MOON", Color = Color3.fromRGB(230, 30, 30), Time = 7, Event = true },
	BloodMoonEnd = { Title = "BLOOD MOON", Color = Color3.fromRGB(210, 140, 140), Time = 4, Event = true },
	Snowstorm = { Title = "SNOWSTORM", Color = Color3.fromRGB(150, 215, 255), Time = 7, Event = true },
	SnowstormEnd = { Title = "SNOWSTORM", Color = Color3.fromRGB(200, 225, 240), Time = 4, Event = true },
	Rain = { Title = "RAIN", Color = Color3.fromRGB(130, 180, 240), Time = 6, Event = true },
	RainEnd = { Title = "RAIN", Color = Color3.fromRGB(180, 200, 225), Time = 4, Event = true },
	HighNoon = { Title = "HIGH NOON", Color = Color3.fromRGB(255, 175, 60), Time = 7, Event = true },
	HighNoonEnd = { Title = "HIGH NOON", Color = Color3.fromRGB(235, 200, 150), Time = 4, Event = true },
	Graveyard = { Title = "GRAVEYARD", Color = Color3.fromRGB(120, 230, 90), Time = 8, Event = true },
	GraveyardEnd = { Title = "GRAVEYARD", Color = Color3.fromRGB(170, 210, 160), Time = 4, Event = true },
	Ultra = { Title = "ULTRA SECRET!!", Color = Color3.fromRGB(110, 220, 255), Time = 6, ChatOnly = true },
}
local DEFAULT_STYLE = { Color = Color3.fromRGB(255, 70, 120), Time = 4, ChatOnly = true }

local gui = Instance.new("ScreenGui")
gui.Name = "GemAnnouncer"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

-- Blood Moon countdown at the top of the screen while the event runs
local timer = Instance.new("TextLabel")
timer.AnchorPoint = Vector2.new(0.5, 0)
timer.Position = UDim2.new(0.5, 0, 0, 10)
timer.Size = UDim2.fromOffset(300, 40)
timer.BackgroundColor3 = Color3.fromRGB(40, 0, 5)
timer.BackgroundTransparency = 0.2
timer.TextColor3 = Color3.fromRGB(255, 70, 70)
timer.Font = Enum.Font.GothamBlack
timer.TextSize = 22
timer.Visible = false
timer.Parent = gui
local timerCorner = Instance.new("UICorner")
timerCorner.CornerRadius = UDim.new(0, 10)
timerCorner.Parent = timer

-- Keep timers above touch controls on short and narrow screens.
local function compactTimers()
	return gui.AbsoluteSize.Y<470 or gui.AbsoluteSize.X<600
end
-- Server Luck timer
local luckTimer = Instance.new("TextLabel")
luckTimer.AnchorPoint = Vector2.new(1, 1)
luckTimer.Position = UDim2.new(1, -12, 1, -50)
luckTimer.Size = UDim2.fromOffset(190, 32)
luckTimer.BackgroundColor3 = Color3.fromRGB(20, 45, 25)
luckTimer.BackgroundTransparency = 0.15
luckTimer.TextColor3 = Color3.fromRGB(130, 245, 140)
luckTimer.Font = Enum.Font.GothamBlack
luckTimer.TextSize = 16
luckTimer.Visible = false
luckTimer.Parent = gui
local luckCorner = Instance.new("UICorner")
luckCorner.CornerRadius = UDim.new(0, 8)
luckCorner.Parent = luckTimer
task.spawn(function()
	local rows={{"ServerLuck","Luck",luckTimer},{"ServerMutation","Mutation",luckTimer:Clone()},{"ServerSpeed","Unboxing",luckTimer:Clone()}}
	for i,row in ipairs(rows) do
		local t=row[3]
		t.Parent=gui
		t.Size=UDim2.fromOffset(228,32)
		if i==2 then t.TextColor3=Color3.fromRGB(235,143,255) t.BackgroundColor3=Color3.fromRGB(46,27,64) end
		if i==3 then t.TextColor3=Color3.fromRGB(105,201,255) t.BackgroundColor3=Color3.fromRGB(19,33,60) end
	end
	while true do
		local compact=compactTimers()
		local y=compact and 46 or -50
		if (workspace:GetAttribute("MilestoneGoal") or 0)>0 then y+=compact and 43 or -43 end
		for _,row in ipairs(rows) do
			local left=math.ceil((workspace:GetAttribute(row[1].."EndsAt") or 0)-workspace:GetServerTimeNow())
			local t=row[3]
			t.Visible=left>0 and not game.Players.LocalPlayer:GetAttribute("MenuCoversBuffs")
			if left>0 then
				t.AnchorPoint=Vector2.new(1,compact and 0 or 1)
				t.Position=UDim2.new(1,-12,compact and 0 or 1,y)
				t.Size=UDim2.fromOffset(compact and 184 or 228,32)
				t.TextSize=compact and 13 or 16
				t.Text=string.format("Server %s x2  %d:%02d",row[2],math.floor(left/60),left%60)
				y+=compact and 36 or -36
			end
		end
		task.wait(.5)
	end
end)

-- Friends boost (bottom-left corner, only while a friend is in the server)
local friendsLabel = Instance.new("TextLabel")
friendsLabel.AnchorPoint = Vector2.new(0, 1)
friendsLabel.Position = UDim2.new(0, 12, 1, -12)
friendsLabel.Size = UDim2.fromOffset(210, 32)
friendsLabel.BackgroundColor3 = Color3.fromRGB(22, 20, 28)
friendsLabel.BackgroundTransparency = 0.2
friendsLabel.TextColor3 = Color3.fromRGB(120, 235, 130)
friendsLabel.Font = Enum.Font.GothamBold
friendsLabel.TextSize = 15
friendsLabel.Visible = false
friendsLabel.Parent = gui
local friendsCorner = Instance.new("UICorner")
friendsCorner.CornerRadius = UDim.new(0, 8)
friendsCorner.Parent = friendsLabel
local function showFriends()
	local boost = player:GetAttribute("FriendsBoost") or 0
	local here = player:GetAttribute("FriendsHere") or 0
	friendsLabel.Visible = boost > 0
	friendsLabel.Text = "Friends boost +" .. boost .. "% (" .. here .. (here == 1 and " friend)" or " friends)")
end
player:GetAttributeChangedSignal("FriendsBoost"):Connect(showFriends)
player:GetAttributeChangedSignal("FriendsHere"):Connect(showFriends)
showFriends()

-- "Next event" countdown in the bottom-right corner (doesn't say which event)
local nextEvent = Instance.new("TextLabel")
nextEvent.AnchorPoint = Vector2.new(1, 1)
nextEvent.Position = UDim2.new(1, -12, 1, -12)
nextEvent.Size = UDim2.fromOffset(190, 32)
nextEvent.BackgroundColor3 = Color3.fromRGB(22, 20, 28)
nextEvent.BackgroundTransparency = 0.2
nextEvent.TextColor3 = Color3.fromRGB(255, 210, 80)
nextEvent.Font = Enum.Font.GothamBold
nextEvent.TextSize = 16
nextEvent.Visible = false
nextEvent.Parent = gui
local nextCorner = Instance.new("UICorner")
nextCorner.CornerRadius = UDim.new(0, 8)
nextCorner.Parent = nextEvent
local milestone=Instance.new("Frame")
milestone.Name="ServerMilestone"
milestone.Visible=false
milestone.BackgroundColor3=Color3.fromRGB(25,23,37)
milestone.BackgroundTransparency=.08
milestone.Parent=gui
nextCorner:Clone().Parent=milestone
local caption=Instance.new("TextLabel")
caption.Name="Count"
caption.BackgroundTransparency=1
caption.Font=Enum.Font.GothamBold
caption.TextColor3=Color3.fromHex("FFE399")
caption.Position=UDim2.fromOffset(5,1)
caption.Size=UDim2.new(1,-10,0,23)
caption.Parent=milestone
local track=Instance.new("Frame")
track.Position=UDim2.fromOffset(10,25)
track.Size=UDim2.new(1,-20,0,5)
track.BackgroundColor3=Color3.fromHex("494358")
track.BorderSizePixel=0
track.Parent=milestone
nextCorner:Clone().Parent=track
local fill=track:Clone()
fill.Name="Progress"
fill.Position=UDim2.new()
fill.BackgroundColor3=Color3.fromHex("59E9C0")
fill.Parent=track
local function placeCountdown()
	local compact=compactTimers()
	local goal=workspace:GetAttribute("MilestoneGoal") or 0
	local count=workspace:GetAttribute("MilestoneOpened") or 0
	local active=goal>0 and not player:GetAttribute("MenuCoversBuffs")
	local width=compact and 162 or 190
	milestone.Visible=active
	milestone.Size=UDim2.fromOffset(width,37)
	milestone.AnchorPoint=Vector2.new(1,compact and 0 or 1)
	milestone.Position=compact and UDim2.new(1,-12,0,8) or UDim2.new(1,-12,1,-50)
	if active then
		caption.TextSize=compact and 13 or 15
		local title=count==goal-1 and "One left!" or "Server crates"
		caption.Text=count>=goal and "Open 1 crate for bonus!" or ("%s   %d/%d"):format(title,count,goal)
		fill.Visible=count>0
		fill.Size=UDim2.fromScale(math.min(1,count/goal),1)
	end
	nextEvent.AnchorPoint=Vector2.new(1,compact and 0 or 1)
	nextEvent.Position=compact and UDim2.new(1,-12,0,active and 51 or 8) or UDim2.new(1,-12,1,-12)
	nextEvent.Size=UDim2.fromOffset(width,32)
	nextEvent.TextSize=compact and 14 or 16
	if compact and active then
		timer.AnchorPoint=Vector2.new(1,0)
		timer.Position=nextEvent.Position
		timer.Size=nextEvent.Size
		timer.TextSize=14
	else
		timer.AnchorPoint=Vector2.new(.5,0)
		timer.Position=UDim2.new(.5,0,0,10)
		timer.Size=UDim2.fromOffset(300,40)
		timer.TextSize=22
	end
end
workspace:GetAttributeChangedSignal("MilestoneOpened"):Connect(placeCountdown)
workspace:GetAttributeChangedSignal("MilestoneGoal"):Connect(placeCountdown)
player:GetAttributeChangedSignal("MenuCoversBuffs"):Connect(placeCountdown)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(placeCountdown)
placeCountdown()

task.spawn(function()
	while true do
		local at = workspace:GetAttribute("NextEventAt")
		local running = workspace:GetAttribute("SnowstormEndsAt") or workspace:GetAttribute("BloodMoonEndsAt")
			or workspace:GetAttribute("HighNoonEndsAt") or workspace:GetAttribute("GraveyardEndsAt")
			or workspace:GetAttribute("RainEndsAt")
		local left = at and (at - workspace:GetServerTimeNow()) or 0
		if running or game.Players.LocalPlayer:GetAttribute("MenuCoversBuffs") then
			nextEvent.Visible = false -- the event's own timer shows at the top
		elseif left > 0 then
			nextEvent.Visible = true
			local h = math.floor(left / 3600)
			local m = math.floor(left % 3600 / 60)
			local s = math.floor(left % 60)
			nextEvent.Text = h > 0 and string.format("Next event in %d:%02d:%02d", h, m, s) or string.format("Next event in %d:%02d", m, s)
		else
			nextEvent.Visible = false
		end
		task.wait(0.5)
	end
end)

task.spawn(function()
	while true do
		-- { attribute, label, background, text colour }
		local EVENT_TIMERS = {
			{ "SnowstormEndsAt", "SNOWSTORM", Color3.fromRGB(20, 35, 55), Color3.fromRGB(170, 225, 255) },
			{ "BloodMoonEndsAt", "BLOOD MOON", Color3.fromRGB(40, 0, 5), Color3.fromRGB(255, 70, 70) },
			{ "HighNoonEndsAt", "HIGH NOON", Color3.fromRGB(60, 35, 10), Color3.fromRGB(255, 190, 80) },
			{ "GraveyardEndsAt", "GRAVEYARD", Color3.fromRGB(15, 35, 15), Color3.fromRGB(140, 240, 110) },
			{ "RainEndsAt", "RAIN", Color3.fromRGB(25, 35, 55), Color3.fromRGB(150, 195, 250) },
		}
		local found, left = nil, 0
		for _, e in ipairs(EVENT_TIMERS) do
			local ends = workspace:GetAttribute(e[1])
			if ends then
				found, left = e, ends - workspace:GetServerTimeNow()
				break
			end
		end
		if found and left > 0 then
			timer.Visible = true
			timer.BackgroundColor3 = found[3]
			timer.TextColor3 = found[4]
			timer.Text = string.format(found[2] .. "  %d:%02d", math.floor(left / 60), math.floor(left % 60))
		else
			timer.Visible = false
		end
		task.wait(0.5)
	end
end)

local bannerQueue, bannerBusy = {}, false

event.OnClientEvent:Connect(function(who, itemName, kind)
	local style = STYLES[kind] or DEFAULT_STYLE
	local title = style.Title or (string.upper(kind) .. "!")
	local message = style.Event and itemName or (who .. " " .. (style.Verb or "unboxed") .. " " .. itemName)

	-- Chat message
	pcall(function()
		local channels = TextChatService:FindFirstChild("TextChannels")
		local general = channels and channels:FindFirstChild("RBXGeneral")
		if general then
			general:DisplaySystemMessage(string.format('<font color="#%s"><b>[%s]</b> %s</font>', style.Color:ToHex(), title, message))
		end
	end)

	if style.ChatOnly then return end -- some announcements only go to chat (e.g. prestige)

	if style.Small then
		require(script.Parent:WaitForChild("MenuStyle")).notice(message,style.Color,style.Time or 6,"SmallNotice")
		return
	end

	-- Banners wait their turn: one at a time, so two at once never overlap
	table.insert(bannerQueue, { Style = style, Title = title, Message = message })
	while #bannerQueue > 5 do
		table.remove(bannerQueue, 1) -- a big pile-up: skip the oldest (chat still has them)
	end
	if not bannerBusy then
		bannerBusy = true
		task.spawn(function()
			while #bannerQueue > 0 do
				local item = table.remove(bannerQueue, 1)
				-- Near the top, just under the event timer: a bold title and a smaller line under it
				local label = Instance.new("TextLabel")
				label.AnchorPoint = Vector2.new(0.5, 0)
				label.Position = UDim2.new(0.5, 0, 0, 56)
				label.Size = UDim2.new(0.7, 0, 0, 24)
				label.BackgroundTransparency = 1
				label.Font = Enum.Font.GothamBlack
				label.TextSize = 22
				label.TextColor3 = item.Style.Color
				label.TextStrokeTransparency = 0
				label.Text = item.Title
				label.Parent = gui
				local sub = Instance.new("TextLabel")
				sub.AnchorPoint = Vector2.new(0.5, 0)
				sub.Position = UDim2.new(0.5, 0, 1, 2)
				sub.Size = UDim2.new(1, 0, 0, 18)
				sub.BackgroundTransparency = 1
				sub.Font = Enum.Font.GothamBold
				sub.TextSize = 15
				sub.TextWrapped = true
				sub.TextColor3 = Color3.new(1, 1, 1)
				sub.TextStrokeTransparency = 0.3
				sub.Text = item.Message
				sub.Parent = label

				local sound = Instance.new("Sound")
				sound.SoundId = "rbxasset://sounds/electronicpingshort.wav"
				sound.Volume = 1
				sound.Parent = gui
				sound:Play()
				Debris:AddItem(sound, 3)

				-- shorter when others are waiting
				task.wait(#bannerQueue > 0 and math.min(item.Style.Time, 3) or item.Style.Time)
				local fade = TweenService:Create(label, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 })
				TweenService:Create(sub, TweenInfo.new(0.5), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
				fade:Play()
				fade.Completed:Wait()
				label:Destroy()
			end
			bannerBusy = false
		end)
	end
end)
