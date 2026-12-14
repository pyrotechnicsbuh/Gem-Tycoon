--[[
	Gem Tycoon: Gear Shop window (opened at the GEAR SHOP stall).
	The server sends the list; Buy asks the server (ShopFunction "BuyGear").
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")
local M=require(script.Parent:WaitForChild("MenuStyle"))

local GOLD = Color3.fromRGB(255, 200, 60)
local GREY = Color3.fromRGB(70, 68, 80)

local function short(n)
	local units = { { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }
	for _, u in ipairs(units) do
		if n >= u[1] then
			return (string.format("%.1f", n / u[1]):gsub("%.0$", "")) .. u[2]
		end
	end
	return tostring(n)
end

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 8)
	c.Parent = obj
end

local gui = Instance.new("ScreenGui")
gui.Name = "GearShopUI"
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(660, 504)
panel.BackgroundColor3 = Color3.fromRGB(28, 26, 34)
panel.Parent = gui
gui.DisplayOrder=12
local scale=Instance.new("UIScale",panel)
local function resize() scale.Scale=math.clamp(math.min((gui.AbsoluteSize.X-30)/660,(gui.AbsoluteSize.Y-24)/504),.1,1) end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
resize()
M.tint(panel,Color3.fromHex("32223E"),Color3.fromHex("181520"),80)
corner(panel, 14)
local stroke = Instance.new("UIStroke")
stroke.Color = GOLD
stroke.Thickness = 2
stroke.Parent = panel

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(16, 8)
title.Size = UDim2.new(1, -70, 0, 36)
title.Font = Enum.Font.GothamBlack
title.TextSize = 24
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = GOLD
title.Text = "GEAR SHOP"
title.Parent = panel

local close = Instance.new("TextButton")
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, -10, 0, 10)
close.Size = UDim2.fromOffset(34, 34)
close.BackgroundColor3 = Color3.fromRGB(200, 60, 60)
close.Text = "X"
close.Font = Enum.Font.GothamBlack
close.TextSize = 18
close.TextColor3 = Color3.new(1, 1, 1)
close.Parent = panel
corner(close, 8)
close.MouseButton1Click:Connect(function() gui.Enabled = false end)

local status = Instance.new("TextLabel")
status.BackgroundTransparency = 1
status.AnchorPoint = Vector2.new(0, 1)
status.Position = UDim2.new(0, 16, 1, -8)
status.Size = UDim2.new(1, -32, 0, 22)
status.Font = Enum.Font.GothamBold
status.TextSize = 15
status.TextColor3 = Color3.fromRGB(150, 230, 150)
status.Text = ""
status.Parent = panel

local list = Instance.new("ScrollingFrame")
list.BackgroundTransparency = 1
list.BorderSizePixel = 0
list.Position = UDim2.fromOffset(12, 52)
list.Size = UDim2.new(1, -24, 1, -88)
list.ScrollBarThickness = 6
list.AutomaticCanvasSize = Enum.AutomaticSize.Y
list.CanvasSize = UDim2.new()
list.Parent = panel
local layout = Instance.new("UIListLayout")
layout.Padding = UDim.new(0, 8)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = list

local render
local function buy(id)
	local ok, result = pcall(function()
		return shopFunction:InvokeServer("BuyGear", id)
	end)
	if not ok or not result then
		status.Text = "Something went wrong, try again"
		status.TextColor3 = Color3.fromRGB(255, 120, 120)
		return
	end
	status.Text = result.msg or ""
	status.TextColor3 = result.ok and Color3.fromRGB(150, 230, 150) or Color3.fromRGB(255, 120, 120)
	if result.list then render(result.list) end
end

render = function(items)
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then child:Destroy() end
	end
	for i, g in ipairs(items) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 84)
		row.BackgroundColor3 = Color3.fromRGB(40, 38, 48)
		row.Parent = list
		M.card(row,Color3.fromHex(g.Color))

		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 22)
		swatch.Size = UDim2.fromOffset(40, 40)
		swatch.BackgroundColor3 = Color3.fromHex(g.Color)
		swatch.Parent = row
		corner(swatch, 10)
		local accent=swatch.BackgroundColor3
		swatch.BackgroundColor3=Color3.fromHex("201B2C")
		local kind=g.Id:find("Coil") and "coil" or g.Id=="Trap" and "floor" or g.Id
		M.icon(swatch,kind,-.08,-.08,1.16,1.16,accent)

		local name = Instance.new("TextLabel")
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromOffset(60, 8)
		name.Size = UDim2.new(1, -200, 0, 22)
		name.Font = Enum.Font.GothamBold
		M.fit(name,18)
		name.TextXAlignment = Enum.TextXAlignment.Left
		name.TextColor3 = Color3.new(1, 1, 1)
		name.Text = g.Name .. (g.Count and g.Count > 0 and ("  (have " .. g.Count .. ")") or "")
		name.Parent = row

		local desc = Instance.new("TextLabel")
		desc.BackgroundTransparency = 1
		desc.Position = UDim2.fromOffset(60, 30)
		desc.Size = UDim2.new(1, -200, 0, 48)
		desc.Font = Enum.Font.Gotham
		M.fit(desc,14)
		desc.TextWrapped = true
		desc.TextXAlignment = Enum.TextXAlignment.Left
		desc.TextYAlignment = Enum.TextYAlignment.Top
		desc.TextColor3 = Color3.fromRGB(190, 190, 200)
		desc.Text = g.Desc
		desc.Parent = row

		local button = Instance.new("TextButton")
		button.AnchorPoint = Vector2.new(1, 0.5)
		button.Position = UDim2.new(1, -10, 0.5, 0)
		button.Size = UDim2.fromOffset(120, 40)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 15
		button.TextColor3 = Color3.new(1, 1, 1)
		button.Parent = row
		corner(button, 8)
		local price = (g.Currency == "Cash" and "$" or "") .. short(g.Price) .. (g.Currency == "Gems" and " Gems" or "")
		if g.Owned then
			button.Text = "Owned"
			button.BackgroundColor3 = GREY
			button.AutoButtonColor = false
		elseif g.Locked then
			button.Text = "Prestige " .. g.Prestige
			button.BackgroundColor3 = Color3.fromRGB(110, 60, 160)
			button.AutoButtonColor = false
		else
			button.Text = price
			button.BackgroundColor3 = g.Currency == "Gems" and Color3.fromRGB(50, 120, 220) or Color3.fromRGB(40, 160, 80)
			button.MouseButton1Click:Connect(function() buy(g.Id) end)
		end
	end
end

-- Mutation Totem: only the player who placed it sees it (built on this screen only)
local myTotem = nil
local function showTotem(position, endsAt)
	if myTotem then myTotem:Destroy() end
	local model = Instance.new("Model")
	model.Name = "MyMutationTotem"
	local function part(props)
		local p = Instance.new("Part")
		p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
		for k, v in pairs(props) do p[k] = v end
		p.Parent = model
		return p
	end
	part({ Name = "Pole", Size = Vector3.new(1, 5, 1), CFrame = CFrame.new(position + Vector3.new(0, 2.5, 0)),
		Color = Color3.fromRGB(90, 50, 110), Material = Enum.Material.Wood })
	local orb = part({ Name = "Orb", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8),
		CFrame = CFrame.new(position + Vector3.new(0, 5.6, 0)), Color = Color3.fromRGB(255, 120, 220), Material = Enum.Material.Neon })
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 120, 220)
	light.Range = 12
	light.Brightness = 1.5
	light.Parent = orb
	local sparkle = Instance.new("ParticleEmitter")
	sparkle.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparkle.Color = ColorSequence.new(Color3.fromRGB(255, 150, 230), Color3.fromRGB(150, 220, 255))
	sparkle.LightEmission = 1
	sparkle.Rate = 6
	sparkle.Lifetime = NumberRange.new(1, 1.6)
	sparkle.Speed = NumberRange.new(1, 2)
	sparkle.SpreadAngle = Vector2.new(180, 180)
	sparkle.Size = NumberSequence.new(0.5, 0)
	sparkle.Parent = orb
	local bb = Instance.new("BillboardGui")
	bb.Size = UDim2.fromOffset(150, 40)
	bb.StudsOffset = Vector3.new(0, 2.2, 0)
	bb.MaxDistance = 60
	bb.Parent = orb
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.3
	label.Text = "Mutation Totem\n1.5x mutations"
	label.Parent = bb
	model.Parent = workspace
	myTotem = model
	task.delay(math.max(0, endsAt - workspace:GetServerTimeNow()), function()
		if myTotem == model then myTotem = nil end
		model:Destroy()
	end)
end

-- Korblox Traps: drawn only on the owner's screen (everyone else can't see them)
local myTraps = {} -- [id] = part
local function showTrap(id, position)
	local p = Instance.new("Part")
	p.Name = "MyKorbloxTrap"
	p.Anchored, p.CanCollide, p.CanTouch, p.CanQuery = true, false, false, false
	p.Size = Vector3.new(3, 0.4, 3)
	p.CFrame = CFrame.new(position + Vector3.new(0, 0.1, 0)) * CFrame.Angles(math.rad(-90), 0, 0)
	p.Transparency = 0.35 -- a bit see-through so you know it's yours and hidden
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.FileMesh
	mesh.MeshId = "rbxassetid://59713741"
	mesh.TextureId = "rbxassetid://59711291"
	mesh.Scale = Vector3.new(2, 2, 2)
	mesh.Parent = p
	p.Parent = workspace
	myTraps[id] = p
end

shopEvent.OnClientEvent:Connect(function(kind, data, counter)
	if kind == "TrapPlaced" and type(data) == "table" then
		showTrap(data.Id, data.Position)
		return
	end
	if kind == "TrapGone" and type(data) == "table" then
		if myTraps[data.Id] then myTraps[data.Id]:Destroy() myTraps[data.Id] = nil end
		return
	end
	if kind == "TotemPlaced" and type(data) == "table" then
		showTotem(data.Position, data.EndsAt)
		return
	end
	if kind ~= "GearShop" or type(data) ~= "table" then return end
	status.Text = ""
	render(data)
	gui.Enabled = true
	require(ReplicatedStorage:WaitForChild("MarketRange"))(gui, counter)
end)
