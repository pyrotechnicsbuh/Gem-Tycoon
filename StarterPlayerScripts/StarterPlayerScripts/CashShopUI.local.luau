--[[
	Gem Tycoon: Cash Shop window (opened at the green CASH SHOP stall in the plaza).
	  Crates  - limited stock that restocks every few minutes, buy with Cash or Robux
	  Boosts  - Luck and Speed potions
	  Gems    - trade Cash for Gems
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")

local GOLD = Color3.fromRGB(255, 210, 80)
local GREEN = Color3.fromRGB(90, 200, 100)
local PANEL = Color3.fromRGB(28, 26, 34)
local CARD = Color3.fromRGB(38, 35, 46)
local M=require(script.Parent:WaitForChild("MenuStyle"))

local function money(n)
	for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then
			local v = n / s[1]
			local t = v >= 100 and tostring(math.floor(v)) or string.format("%.1f", v):gsub("%.0$", "")
			return "$" .. t .. s[2]
		end
	end
	return "$" .. math.floor(n)
end
local function clock(s)
	return string.format("%d:%02d", math.floor(s / 60), s % 60)
end

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 10)
	c.Parent = obj
end
local function text(parent, str, size, color, font)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Text = str
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.Font = font or Enum.Font.GothamBold
	l.TextSize = size
	l.Parent = parent
	return l
end
local function button(parent, str, color, textColor)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = color
	b.Text = str
	b.TextColor3 = textColor or Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBlack
	b.TextSize = 15
	b.Parent = parent
	corner(b, 8)
	return b
end

local gui = Instance.new("ScreenGui")
gui.Name = "CashShopUI"
gui.DisplayOrder = 12
gui.ResetOnSpawn = false
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(0.5, 0.5)
frame.Position = UDim2.fromScale(0.5, 0.5)
frame.Size = UDim2.fromOffset(1000, 700)
frame.BackgroundColor3 = PANEL
frame.Parent = gui
corner(frame, 16)
local outline = Instance.new("UIStroke")
outline.Color = GREEN
outline.Thickness = 3
outline.Parent = frame

-- Fit small screens
local scale = Instance.new("UIScale")
scale.Parent = frame
local function rescale()
	local v = workspace.CurrentCamera.ViewportSize
	scale.Scale = math.clamp(math.min(v.X / 1100, v.Y / 780), 0.5, 1)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)

local title = text(frame, "CASH SHOP", 32, GREEN, Enum.Font.GothamBlack)
title.Position = UDim2.fromOffset(0, 12)
title.Size = UDim2.new(1, 0, 0, 40)

local restockLabel = text(frame, "", 17, Color3.fromRGB(200, 200, 200))
restockLabel.Position = UDim2.fromOffset(0, 52)
restockLabel.Size = UDim2.new(1, 0, 0, 22)

local message = text(frame, "", 17, GOLD)
message.AnchorPoint = Vector2.new(0.5, 1)
message.Position = UDim2.new(0.5, 0, 1, -8)
message.Size = UDim2.new(0, 0, 0, 32)
message.AutomaticSize = Enum.AutomaticSize.X
message.BackgroundColor3 = Color3.fromRGB(15, 14, 20)
message.ZIndex = 20
do
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 16)
	pad.PaddingRight = UDim.new(0, 16)
	pad.Parent = message
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(0, 10)
	round.Parent = message
	local function show() -- the pill only shows when there's a message
		message.BackgroundTransparency = message.Text == "" and 1 or 0.05
	end
	message:GetPropertyChangedSignal("Text"):Connect(show)
	show()
end

local close = button(frame, "X", Color3.fromRGB(200, 50, 50))
close.AnchorPoint = Vector2.new(1, 0)
close.Position = UDim2.new(1, -12, 0, 12)
close.Size = UDim2.fromOffset(36, 36)
close.TextSize = 20
close.MouseButton1Click:Connect(function()
	gui.Enabled = false
end)

local function column(x, width, heading)
	local col = Instance.new("Frame")
	col.Position = UDim2.new(x, 8, 0, 84)
	col.Size = UDim2.new(width, -16, 1, -128)
	col.BackgroundTransparency = 1
	col.Parent = frame
	local h = text(col, heading, 20, GOLD, Enum.Font.GothamBlack)
	h.Size = UDim2.new(1, 0, 0, 26)
	local list = Instance.new("ScrollingFrame")
	list.Position = UDim2.fromOffset(0, 32)
	list.Size = UDim2.new(1, 0, 1, -32)
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 5
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = col
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 5)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list
	return list
end

local crateList = column(0, 0.5, "CRATES IN STOCK")
local boostList = column(0.5, 0.25, "BOOSTS")
local gemList = column(0.75, 0.25, "GEMS & BOOSTS")

local restockAt = 0
local refresh

local function clear(list)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("GuiObject") then c:Destroy() end
	end
end

local function act(action, id)
	local ok, result = pcall(function()
		return shopFunction:InvokeServer(action, id)
	end)
	if ok and result and result.message then
		message.Text = result.message
		message.TextColor3 = result.ok and GREEN or Color3.fromRGB(255, 110, 110)
	end
	refresh()
	if ok and result and result.ok and action == "BuyStockCrate" then
		task.delay(1.2, function()
			gui.Enabled = false -- go carry it home
		end)
	end
end

local market=game:GetService("MarketplaceService")
local purple=Color3.fromRGB(126,79,207)
local grey=Color3.fromRGB(60,58,68)
local prices={}
local function priceButton(btn,id,enabled,callback)
	btn.Text="..."
	btn.Active=false
	task.spawn(function()
		local price=prices[id]
		if not price then
			local ok,info=pcall(function() return market:GetProductInfoAsync(id,Enum.InfoType.Product) end)
			if ok and info and info.IsForSale then price=info.PriceInRobux prices[id]=price end
		end
		if not btn.Parent then return end
		btn.Text=price and (tostring(price):reverse():gsub("(%d%d%d)(%d)","%1,%2"):reverse().." R$") or "N/A"
		if not enabled or not price then btn.BackgroundColor3=grey btn.AutoButtonColor=false return end
		btn.Active=true
		btn.Activated:Connect(function() callback(price) end)
	end)
end
local odds=Instance.new("Frame")
odds.Name="CrateOdds"
odds.BackgroundColor3=PANEL
odds.Size=crateList.Size
odds.Position=crateList.Position
odds.Visible=false
odds.Parent=crateList.Parent
corner(odds,12)
local revision=0
local function back()
	revision+=1
	odds.Visible=false
	crateList.Visible=true
end
gui:GetPropertyChangedSignal("Enabled"):Connect(back)
local function preview(i,c,price)
	revision+=1
	local token=revision
	local ok,data=pcall(function() return shopFunction:InvokeServer("StockCrateOdds",i) end)
	if token~=revision or not gui.Enabled then return end
	if not ok or not data or not data.ok then
		message.Text=ok and data and data.message or "Could not load odds"
		return
	end
	for _,o in odds:GetChildren() do if o:IsA("GuiObject") then o:Destroy() end end
	crateList.Visible=false
	odds.Visible=true
	local function line(str,y,h,size,color)
		local t=text(odds,str,size,color)
		t.Position=UDim2.fromOffset(8,y)
		t.Size=UDim2.new(1,-16,0,h)
		t.TextWrapped=true
		return t
	end
	line(c.Name.."   •   Current odds",0,30,19,Color3.fromHex(c.Color))
	line(data.luck.."× luck"..(data.indexBonus>1 and "  •  1.1× Epic+ weights" or "").."  •  Final odds use boosts active at opening.",32,38,14,Color3.fromRGB(200,197,213))
	local function pct(p)
		if p>0 and p<.0001 then return string.format("%.12f",p*100):gsub("0+$",""):gsub("%.$","").."%" end
		return string.format("%.2f",p*100):gsub("0+$",""):gsub("%.$","").."%"
	end
	table.sort(data.gems,function(a,b)return a.chance>b.chance end)
	for k,v in ipairs(data.gems) do
		local t=line("   "..(v.tier or "").."    "..v.name,74+(k-1)*25,23,14)
		t.BackgroundTransparency=0 t.BackgroundColor3=CARD t.TextXAlignment=Enum.TextXAlignment.Left
		local value=line(pct(v.chance).."   ",74+(k-1)*25,23,14,GOLD)
		value.TextXAlignment=Enum.TextXAlignment.Right
	end
	local rolls={}
	for _,m in ipairs(data.mutations) do table.insert(rolls,m.name.." "..pct(m.chance)) end
	line("Independent mutation rolls\n"..table.concat(rolls,"   •   "),408,68,14,GOLD)
	local cancel=button(odds,"Back",grey)
	cancel.Position=UDim2.fromOffset(8,488) cancel.Size=UDim2.fromOffset(130,42)
	cancel.Activated:Connect(back)
	local buy=button(odds,"Buy for "..price.." R$",purple)
	buy.Position=UDim2.fromOffset(150,488) buy.Size=UDim2.new(1,-158,0,42)
	buy.Activated:Connect(function() if token==revision then back() act("BuyStockCrateRobux",i) end end)
end

refresh = function()
	back()
	local ok, info = pcall(function()
		return shopFunction:InvokeServer("CashShop")
	end)
	if not ok or not info or not info.ok then return end
	restockAt = os.clock() + info.restockIn

	clear(crateList)
	for i, c in ipairs(info.crates) do
		local row = Instance.new("Frame")
		row.LayoutOrder = i
		row.Size = UDim2.new(1, -8, 0, 54)
		row.BackgroundColor3 = CARD
		row.Parent = crateList
		M.card(row,Color3.fromHex(c.Color))
		local swatch = Instance.new("Frame")
		swatch.Position = UDim2.fromOffset(10, 11)
		swatch.Size = UDim2.fromOffset(32, 32)
		swatch.BackgroundTransparency=1
		M.icon(swatch,"crate",-.15,-.15,1.3,1.3,Color3.fromHex(c.Color))
		swatch.Parent = row
		corner(swatch, 6)
		local name = text(row, c.Name, 18, Color3.fromHex(c.Color), Enum.Font.GothamBlack)
		name.Position = UDim2.fromOffset(52, 6)
		name.Size = UDim2.new(1, -267, 0, 24)
		name.TextXAlignment = Enum.TextXAlignment.Left
		local stockText = text(row, c.Left > 0 and ("x" .. c.Left .. " in stock") or "Cash sold out", 14,
			c.Left > 0 and Color3.fromRGB(150, 235, 150) or Color3.fromRGB(150, 150, 160))
		stockText.Position = UDim2.fromOffset(52, 30)
		stockText.Size = UDim2.new(0.45, 0, 0, 20)
		stockText.TextXAlignment = Enum.TextXAlignment.Left

		local buy = button(row, money(c.Price), c.Left > 0 and GREEN or Color3.fromRGB(60, 58, 68))
		buy.AnchorPoint = Vector2.new(1, 0.5)
		buy.Position = UDim2.new(1, c.RobuxPrice and -96 or -10, 0.5, 0)
		buy.Size = UDim2.fromOffset(110, 36)
		buy.MouseButton1Click:Connect(function()
			act("BuyStockCrate", i)
		end)
		if c.RobuxPrice then
			local robux=button(row,"...",purple)
			robux.Name="Robux"..i
			robux.AnchorPoint=Vector2.new(1,.5)
			robux.Position=UDim2.new(1,-10,.5,0)
			robux.Size=UDim2.fromOffset(78,36)
			robux.TextSize=14
			priceButton(robux,c.ProductId,true,function(price) preview(i,c,price) end)
		end
	end

	clear(boostList)
	for i, b in ipairs(info.boosts) do
		local card = Instance.new("Frame")
		card.LayoutOrder = i
		card.Size = UDim2.new(1, -8, 0, 136)
		card.BackgroundColor3 = CARD
		card.Parent = boostList
		corner(card, 10)
		local nameColor = b.Id == "Luck" and Color3.fromRGB(120, 230, 120) or b.Id == "Clover" and Color3.fromRGB(190, 255, 120) or Color3.fromRGB(110, 190, 255)
		local name = text(card, b.Name, 19, nameColor, Enum.Font.GothamBlack)
		name.Position = UDim2.fromOffset(0, 8)
		name.Size = UDim2.new(1, 0, 0, 24)
		local desc = text(card, b.Desc .. " for " .. b.Minutes .. " min", 14, Color3.fromRGB(190, 190, 200), Enum.Font.Gotham)
		desc.Position = UDim2.fromOffset(10, 34)
		desc.Size = UDim2.new(1, -20, 0, 36)
		desc.TextWrapped = true
		local active = text(card, b.Left > 0 and ("Active: " .. clock(b.Left)) or "Not active", 14, b.Left > 0 and GOLD or Color3.fromRGB(140, 140, 150))
		active.Position = UDim2.fromOffset(0, 72)
		active.Size = UDim2.new(1, 0, 0, 20)
		local buy = button(card, money(b.Price), GREEN)
		buy.AnchorPoint = Vector2.new(0.5, 1)
		buy.Position = UDim2.new(0.5, 0, 1, -10)
		buy.Size = UDim2.new(0.8, 0, 0, 30)
		buy.MouseButton1Click:Connect(function()
			act("BuyBoost", b.Id)
		end)
	end

	clear(gemList)
	for i, p in ipairs(info.packs) do
		local card = Instance.new("Frame")
		card.LayoutOrder = i
		card.Size = UDim2.new(1, -8, 0, 78)
		card.BackgroundColor3 = CARD
		card.Parent = gemList
		corner(card, 10)
		local name = text(card, p.Amount .. " Gems", 20, Color3.fromRGB(90, 180, 255), Enum.Font.GothamBlack)
		name.Position = UDim2.fromOffset(0, 6)
		name.Size = UDim2.new(1, 0, 0, 26)
		local buy = button(card, money(p.Price), GREEN)
		buy.AnchorPoint = Vector2.new(0.5, 1)
		buy.Position = UDim2.new(0.5, 0, 1, -10)
		buy.Size = UDim2.new(0.8, 0, 0, 34)
		buy.MouseButton1Click:Connect(function()
			act("BuyGems", p.Amount)
		end)
	end
	local note = text(gemList, "Gem prices go up with your income", 13, Color3.fromRGB(150, 150, 160), Enum.Font.Gotham)
	note.LayoutOrder = 10
	note.Size = UDim2.new(1, 0, 0, 18)
	note.TextWrapped = true

	-- Summon an event for the whole server
	for i, s in ipairs(info.summons or {}) do
		local LOOK = {
			Snowstorm = { Color3.fromRGB(30, 42, 58), Color3.fromRGB(170, 225, 255) },
			BloodMoon = { Color3.fromRGB(55, 18, 22), Color3.fromRGB(255, 110, 110) },
			CrateRain = { Color3.fromRGB(55, 45, 20), Color3.fromRGB(255, 210, 90) },
			ServerLuck = { Color3.fromRGB(22, 50, 28), Color3.fromRGB(130, 245, 140) },
			HighNoon = { Color3.fromRGB(60, 38, 14), Color3.fromRGB(255, 190, 80) },
		}
		LOOK.ServerMutation={Color3.fromRGB(52,30,66),Color3.fromRGB(228,155,255)}
		LOOK.ServerSpeed={Color3.fromRGB(24,42,66),Color3.fromRGB(120,196,255)}
		local look = LOOK[s.Id] or LOOK.CrateRain
		local card = Instance.new("Frame")
		card.LayoutOrder = 20 + i
		card.Size = UDim2.new(1, -8, 0, 80)
		card.BackgroundColor3 = look[1]
		card.Parent = gemList
		corner(card, 10)
		local name = text(card, s.Name, 16, look[2], Enum.Font.GothamBlack)
		name.Position = UDim2.fromOffset(0, 4)
		name.Size = UDim2.new(1, 0, 0, 20)
		local GREY = Color3.fromRGB(60, 58, 68)
		local duration=text(card,"Everyone  •  30 minutes",13,Color3.fromRGB(218,215,226))
		duration.Position=UDim2.fromOffset(0,24)
		duration.Size=UDim2.new(1,0,0,18)
		local both = s.Price and s.RobuxPrice
		if s.Price then -- Cash button
			local buy = button(card, s.Blocked or money(s.Price), s.Blocked and GREY or GREEN)
			buy.AnchorPoint = Vector2.new(both and 0 or 0.5, 1)
			buy.Position = both and UDim2.new(0.05, 0, 1, -6) or UDim2.new(0.5, 0, 1, -6)
			buy.Size = UDim2.new(both and 0.52 or 0.85, 0, 0, 28)
			buy.TextSize = 13
			buy.MouseButton1Click:Connect(function()
				act("SummonEvent", s.Id)
			end)
		end
		if s.RobuxPrice then -- Robux button
			local robux = button(card, s.RobuxBlocked or (s.RobuxPrice .. " R$"), s.RobuxBlocked and GREY or Color3.fromRGB(40, 170, 90))
			robux.AnchorPoint = Vector2.new(both and 1 or 0.5, 1)
			robux.Position = both and UDim2.new(0.95, 0, 1, -6) or UDim2.new(0.5, 0, 1, -6)
			robux.Size = UDim2.new(both and 0.36 or 0.85, 0, 0, 28)
			robux.TextSize = 13
			robux.BackgroundColor3=purple
			priceButton(robux,s.ProductId,not s.RobuxBlocked,function() act("SummonEvent",s.Id..":Robux") end)
		end
	end
end

shopEvent.OnClientEvent:Connect(function(kind, _, counter)
	if kind == "CashShop" then
		message.Text = ""
		gui.Enabled = true
		require(ReplicatedStorage:WaitForChild("MarketRange"))(gui, counter)
		refresh()
	elseif kind == "CashShopRestock" and gui.Enabled then
		message.Text = "Restocked!"
		message.TextColor3 = GREEN
		refresh()
	end
end)

-- Countdown
task.spawn(function()
	while true do
		if gui.Enabled then
			restockLabel.Text = "New stock in " .. clock(math.max(0, math.floor(restockAt - os.clock())))
		end
		task.wait(1)
	end
end)
