--[[
	Gem Tycoon: always-on screen info.
	  - Cash and Gems (left side, above the Prestige and Menu buttons)
	  - Active boost timers (bottom-left, above the friends boost): Luck, Speed, Lucky Charm
]]

local Players = game:GetService("Players")
local player = Players.LocalPlayer

local DARK = Color3.fromRGB(22, 20, 28)

local gui = Instance.new("ScreenGui")
gui.Name = "HUD"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

do
	local marker = Instance.new("BillboardGui")
	marker.Name = "YourBase"
	marker.Size = UDim2.fromOffset(136,52)
	marker.StudsOffsetWorldSpace = Vector3.new(0,42,0)
	marker.AlwaysOnTop = true
	marker.Parent = gui
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1,1)
	label.BackgroundTransparency = 1
	label.Text = "YOUR BASE\n▼"
	label.Font = Enum.Font.GothamBlack
	label.TextSize = 20
	label.TextColor3 = Color3.fromRGB(255,215,70)
	local outline = Instance.new("UIStroke")
	outline.Thickness = 2
	outline.Parent = label
	label.Parent = marker
	local function update()
		local index = player:GetAttribute("PlotIndex")
		local world = workspace:FindFirstChild("GemTycoon")
		local plot = index and world and world:FindFirstChild("Plot"..index)
		marker.Adornee = plot and plot:FindFirstChild("Floor") or nil
		marker.Enabled = marker.Adornee ~= nil
	end
	player:GetAttributeChangedSignal("PlotIndex"):Connect(update)
	update()
	task.spawn(function()
		while gui.Parent do
			task.wait(1)
			if not marker.Adornee or not marker.Adornee:IsDescendantOf(workspace) then update() end
		end
	end)
end

-- Drop the exact crate currently held. Never infer a rarity or price on the client.
do
	local input = game:GetService("UserInputService")
	local remote = game:GetService("ReplicatedStorage"):WaitForChild("ShopEvent")
	local button = Instance.new("TextButton")
	button.Name = "DropCrate"
	button.AnchorPoint = Vector2.new(0.5,1)
	button.Position = UDim2.new(0.5,0,1,-105)
	button.Size = UDim2.fromOffset(168,42)
	button.BackgroundColor3 = DARK
	button.Font = Enum.Font.GothamBold
	button.TextColor3 = Color3.fromRGB(255,210,80)
	button.TextSize = 16
	button.Visible = false
	button.Parent = gui
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.Color = button.TextColor3
	edge.Thickness = 2
	edge.Parent = button
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0,10)
	corner.Parent = button
	local function update()
		local mode = player:GetAttribute("CrateCarryMode")
		button.Visible = mode ~= nil
		button.Text = (mode == "Stolen" and "Return crate" or "Drop crate") .. (input.KeyboardEnabled and "  [G]" or "")
	end
	local function drop()
		local held = player.Character and player.Character:FindFirstChild("Crate")
		if button.Visible and held then remote:FireServer("DropCrate", held) end
	end
	button.Activated:Connect(drop)
	input.InputBegan:Connect(function(key, processed)
		if not processed and key.KeyCode == Enum.KeyCode.G and not input:GetFocusedTextBox() then drop() end
	end)
	player:GetAttributeChangedSignal("CrateCarryMode"):Connect(update)
	update()
end

local function short(n)
	n = math.floor(n or 0)
	for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then
			local v = n / s[1]
			return (v >= 100 and string.format("%.0f", v) or string.format("%.2f", v):gsub("%.?0+$", "")) .. s[2]
		end
	end
	return tostring(n)
end

local function box(y, color, icon)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0, 0.5)
	f.Position = UDim2.new(0, 10, 0.5, y)
	f.Size = UDim2.fromOffset(132, 32)
	f.BackgroundColor3 = DARK
	f.BackgroundTransparency = 0.1
	f.Parent = gui
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = f
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = 1.5
	s.Transparency = 0.3
	s.Parent = f
	local i = Instance.new("TextLabel")
	i.Size = UDim2.fromOffset(30, 32)
	i.BackgroundTransparency = 1
	i.Text = icon
	i.TextColor3 = color
	i.Font = Enum.Font.GothamBlack
	i.TextSize = 20
	i.Parent = f
	local t = Instance.new("TextLabel")
	t.Position = UDim2.fromOffset(30, 0)
	t.Size = UDim2.new(1, -38, 1, 0)
	t.BackgroundTransparency = 1
	t.TextColor3 = color
	t.Font = Enum.Font.GothamBlack
	t.TextSize = 18
	t.TextXAlignment = Enum.TextXAlignment.Right
	t.Parent = f
	return t
end

local cashText = box(-134, Color3.fromRGB(110, 235, 120), "$")
local gemsText = box(-98, Color3.fromRGB(110, 190, 255), "\u{25C6}")

-- Uncollected pad income stays separate from the wallet.
do
	local cash=cashText.Parent
	local ready=Instance.new("TextLabel")
	ready.Name="Uncollected"
	ready.AnchorPoint=Vector2.new(.5,.5)
	ready.Position=UDim2.new(.5,0,1,13)
	ready.Size=UDim2.new(1,0,0,22)
	ready.BackgroundColor3=Color3.fromRGB(44,34,26)
	ready.TextColor3=Color3.fromRGB(255,221,104)
	ready.Font=Enum.Font.GothamBold
	ready.TextScaled=true
	Instance.new("UITextSizeConstraint",ready).MaxTextSize=14
	Instance.new("UICorner",ready).CornerRadius=UDim.new(0,7)
	ready.Parent=cash
	local scale=Instance.new("UIScale",ready)
	local bounce=game:GetService("TweenService"):Create(scale,TweenInfo.new(.32,Enum.EasingStyle.Back,Enum.EasingDirection.Out),{Scale=1})
	local previous=0
	local function update()
		local n=player:GetAttribute("UncollectedCash") or 0
		ready.Visible=n>0
		ready.Text="Collect $"..short(n)
		-- Compress the two counters together on short landscape screens.
		local k=math.clamp((gui.AbsoluteSize.Y*.5-82)/96,.55,1)
		cash.UIScale.Scale=k
		gemsText.Parent.UIScale.Scale=k
		cash.Position=UDim2.new(0,10,.5,-82-(n>0 and 76 or 52)*k)
		gemsText.Parent.Position=UDim2.new(0,10,.5,-82-16*k)
		if n>previous then
			bounce:Cancel()
			scale.Scale=.91
			bounce:Play()
		end
		previous=n
	end
	Instance.new("UIScale",cash)
	Instance.new("UIScale",gemsText.Parent)
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(update) end)
	player:GetAttributeChangedSignal("UncollectedCash"):Connect(update)
	update()
end

local function hook(name, label, prefix)
	local stats = player:WaitForChild("Stats")
	local value = stats:WaitForChild(name)
	local function show() label.Text = (prefix or "") .. short(value.Value) end
	value.Changed:Connect(show)
	show()
end
task.spawn(hook, "Cash", cashText)
task.spawn(hook, "Gems", gemsText)

-- Boost timers, bottom-left (stacked above the friends boost label)
local BOOSTS = {
	{Key="InviteCash",Name="Invite Cash 2x",Color=Color3.fromRGB(105,244,158)},
	{Key="RLuck",Name="Super Luck",Color=Color3.fromRGB(120,235,130)},
	{Key="XmasLuck",Name="Xmas Luck 2x",Color=Color3.fromRGB(85,255,162)},
	{Key="RSpeed",Name="Super Speed",Color=Color3.fromRGB(120,190,255)},
	{Key="RMutation",Name="Mutation",Color=Color3.fromRGB(255,130,225)},
	{ Key = "Luck",   Name = "Luck Potion",  Color = Color3.fromRGB(120, 235, 130) },
	{ Key = "Speed",  Name = "Speed Potion", Color = Color3.fromRGB(120, 190, 255) },
	{ Key = "Clover", Name = "Lucky Charm",  Color = Color3.fromRGB(190, 240, 90) },
	{ Key = "Totem", Name = "Mutation Totem", Color = Color3.fromRGB(255, 130, 225) },
}
local function menuOpen()
	local root=player:FindFirstChildOfClass("PlayerGui")
	if not root then return false end
	for _,name in ipairs({"AdminPanel","GemIndexUI","CashShopUI","GearShopUI","RewardsUI"}) do
		local g=root:FindFirstChild(name)
		if g and g.Enabled then
			if name=="CashShopUI" or name=="GearShopUI" then return true end
			local panel=g:FindFirstChild(name=="RewardsUI" and "Frame" or "Panel")
			if panel and panel.Visible then return true end
		end
	end
	return false
end
local effects=Instance.new("ScrollingFrame",gui)
effects.Name="PersonalBoosts"
effects.BackgroundTransparency=1
effects.BorderSizePixel=0
effects.ScrollBarThickness=3
effects.AnchorPoint=Vector2.new(1,0)
effects.Position=UDim2.new(1,-12,0,12)
effects.Size=UDim2.new(0,182,.35,0)
effects.CanvasSize=UDim2.new()
effects.Visible=false
local labels = {}
for _, b in ipairs(BOOSTS) do
	local l = Instance.new("TextLabel")
	l.AnchorPoint = Vector2.new(0, 1)
	l.Size = UDim2.fromOffset(174, 22)
	l.BackgroundColor3 = DARK
	l.BackgroundTransparency = 0.2
	l.TextColor3 = b.Color
	l.Font = Enum.Font.GothamBold
	l.TextSize = 15
	l.Visible = false
	l.Parent = effects
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 8)
	c.Parent = l
	labels[b.Key] = l
end

task.spawn(function()
	while true do
		local y=22
		for _, b in ipairs(BOOSTS) do
			local ends = player:GetAttribute("Boost_" .. b.Key)
			local left = ends and (ends - workspace:GetServerTimeNow()) or 0
			local l = labels[b.Key]
			if left > 0 then
				l.Visible = true
				l.Position = UDim2.fromOffset(0,y)
				l.Text = string.format("%s  %d:%02d", b.Name, math.floor(left / 60), math.floor(left % 60))
				y += 25
			else
				l.Visible = false
			end
		end
		local hidden=menuOpen()
		if player:GetAttribute("MenuCoversBuffs")~=hidden then player:SetAttribute("MenuCoversBuffs",hidden) end
		effects.Visible=y>22 and not hidden
		effects.CanvasSize=UDim2.fromOffset(0,y-22)
		task.wait(0.15)
	end
end)
