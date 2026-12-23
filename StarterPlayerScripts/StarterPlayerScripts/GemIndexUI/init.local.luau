--[[
	Gem Tycoon: SHOP and MY STUFF, with a separate Prestige shortcut.
	Shows every crate's drop chance and unbox time, every item with its
	income and odds, secrets as ??? with hints, and mutations.
	Data comes from ReplicatedStorage.GemCatalog (written by the server).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HttpService = game:GetService("HttpService")

local player = Players.LocalPlayer
local catalogValue = ReplicatedStorage:WaitForChild("GemCatalog")
local M=require(script.Parent:WaitForChild("MenuStyle"))

local GOLD = Color3.fromRGB(255, 210, 80)
local DARK = Color3.fromRGB(22, 20, 28)


------------------------------------------------------------------
-- Formatting
------------------------------------------------------------------
local function formatMoney(n)
	if n < 10 and n ~= math.floor(n) then
		return string.format("%.1f", n)
	end
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if s:sub(1, 1) == "," then
		s = s:sub(2)
	end
	return s
end



local function formatTime(seconds)
	if seconds < 60 then
		return seconds .. "s"
	end
	local m, s = math.floor(seconds / 60), seconds % 60
	if s == 0 then
		return m .. " min"
	end
	return string.format("%d:%02d", m, s)
end

------------------------------------------------------------------
-- UI helpers
------------------------------------------------------------------
local function corner(parent, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius or 10)
	c.Parent = parent
end

local function stroke(parent, color, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 2
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
end

local function label(parent, text, height, color, maxSize, order)
	local l = Instance.new("TextLabel")
	l.Size = UDim2.new(1, 0, 0, height)
	l.BackgroundTransparency = 1
	l.Text = text
	l.TextColor3 = color or Color3.new(1, 1, 1)
	l.Font = Enum.Font.GothamBold
	l.TextScaled = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.LayoutOrder = order or 0
	l.Parent = parent
	local limit = Instance.new("UITextSizeConstraint")
	limit.MaxTextSize = maxSize or 16
	limit.Parent = l
	return l
end

------------------------------------------------------------------
-- Build the button and the (hidden) panel
------------------------------------------------------------------
local gui = Instance.new("ScreenGui")
gui.Name = "GemIndexUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local openButton = Instance.new("TextButton")
openButton.Name = "OpenGemIndex"
openButton.AnchorPoint = Vector2.new(0, 0.5)
openButton.Position = UDim2.new(0, 10, 0.5, 42)
openButton.Size = UDim2.fromOffset(132, 43)
openButton.BackgroundColor3 = DARK
openButton.Text = "MY STUFF"
openButton.TextColor3 = GOLD
openButton.Font = Enum.Font.GothamBlack
openButton.TextSize = 20
openButton.Parent = gui
corner(openButton, 12)
stroke(openButton, GOLD, 2)
local shopButton=openButton:Clone()
shopButton.Name="OpenShop"
shopButton.Position=UDim2.new(0,10,.5,-8)
shopButton.Text="SHOP"
shopButton.Parent=gui
M.menuButton(openButton,"Backpack")
openButton.Title.TextScaled=false
openButton.Title.TextWrapped=false
openButton.Title.TextSize=17
M.menuButton(shopButton,"Shop")
M.select(openButton,true,false)
M.select(shopButton,true,true)

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromScale(0.92, 0.82)
panel.BackgroundColor3 = DARK
panel.BackgroundTransparency = 0.05
panel.Visible = false
panel.Parent = gui
corner(panel, 16)
stroke(panel, GOLD, 3)
local sizeLimit = Instance.new("UISizeConstraint")
sizeLimit.MaxSize = Vector2.new(1250, 680)
sizeLimit.Parent = panel

------------------------------------------------------------------
-- Tabs: each tab has a page; only one page shows at a time
------------------------------------------------------------------
local pages, tabButtons = {}, {}
local TAB_OFF = Color3.fromRGB(45, 42, 55)

local tabBar = Instance.new("ScrollingFrame")
tabBar.Name="MenuTabs"
tabBar.CanvasSize=UDim2.new()
tabBar.ScrollingDirection=Enum.ScrollingDirection.X
tabBar.ScrollBarThickness=2
tabBar.BorderSizePixel=0
tabBar.BackgroundTransparency = 1
tabBar.Position = UDim2.fromOffset(12, 10)
tabBar.Size = UDim2.new(1, -70, 0, 44)
tabBar.Parent = panel
local tabLayout = Instance.new("UIListLayout")
tabLayout.FillDirection = Enum.FillDirection.Horizontal
tabLayout.Padding = UDim.new(0, 8)
tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
tabLayout.Parent = tabBar
local tabInset=Instance.new("UIPadding",tabBar)
tabInset.PaddingTop=UDim.new(0,3)
tabInset.PaddingLeft=UDim.new(0,4)
tabInset.PaddingRight=UDim.new(0,4)

-- Keep legacy page keys for the stalls, Prestige and existing refresh handlers.
local menu={last={Shop="Shop",Stuff="Gem Index"},active="Stuff",
	paths={Shop="Shop",Store="Shop",Prestige="Prestige"},
	order={["Gem Index"]=1,Backpack=2,Quests=3,Titles=4,Achievements=5,Stats=6,Settings=7,Shop=1,Store=2},
	names={Shop="Base Decor",Store="Robux Store"}}
function menu.resizeTabs()
	local count=menu.active=="Shop" and 2 or 7
	local titleWidth=panel.AbsoluteSize.X>=1060 and 146 or 0
	panel.MenuTitle.Visible=titleWidth>0
	tabBar.Position=UDim2.fromOffset(10+titleWidth,7)
	tabBar.Size=UDim2.new(1,-68-titleWidth,0,50)
	local w=math.max(1,panel.AbsoluteSize.X-68-titleWidth-8)
	local width=math.max(menu.active=="Shop" and 100 or 124,math.floor((w+8)/count)-8)
	for _,tab in pairs(tabButtons) do tab.Size=UDim2.fromOffset(width,42) end
	tabBar.CanvasSize=UDim2.fromOffset(count*(width+8),0)
end
local function showTab(name)
	local group=menu.paths[name] or "Stuff"
	local changed=menu.active~=group
	menu.active=group
	panel:SetAttribute("MenuGroup",group)
	M.shell(panel,group)
	if group~="Prestige" then menu.last[group]=name end
	for tabName,page in pairs(pages) do
		local on=tabName==name
		local tab=tabButtons[tabName]
		tab.Visible=group~="Prestige" and (menu.paths[tabName] or "Stuff")==group
		M.select(tab,on,group=="Shop")
		page.Visible=on
	end
	menu.resizeTabs()
	if changed or not panel.Visible then
		local offset=(menu.order[name] or 1)-1
		tabBar.CanvasPosition=Vector2.new(offset*(tabButtons[name].Size.X.Offset+8),0)
	end
end

local function makePage(name, order)
	local page = Instance.new("Frame")
	page.Name = name
	page.BackgroundTransparency = 1
	page.Size = UDim2.fromScale(1, 1)
	page.Visible = false
	page.Parent = panel
	pages[name] = page

	local tab = Instance.new("TextButton")
	tab.Size = UDim2.fromOffset(124,40)
	tab.Visible = (menu.paths[name] or "Stuff")==menu.active
	tab.LayoutOrder = menu.order[name] or order
	tab.BackgroundColor3 = TAB_OFF
	tab.Text = menu.names[name] or name
	tab.Name = name.."Tab"
	tab.TextColor3 = Color3.new(1, 1, 1)
	tab.Font = Enum.Font.GothamBlack
	tab.TextScaled = true
	local tabText = Instance.new("UITextSizeConstraint")
	tabText.MaxTextSize = 16
	tabText.Parent = tab
	tab.Parent = tabBar
	M.menuButton(tab,name)
	M.select(tab,false,false)
	tabButtons[name] = tab
	tab.MouseButton1Click:Connect(function()
		showTab(name)
	end)
	return page
end

local indexPage = makePage("Gem Index", 1)
local rebirthPage = makePage("Prestige", 2)



showTab("Gem Index")

local closeButton = Instance.new("TextButton")
closeButton.AnchorPoint = Vector2.new(1, 0)
closeButton.Position = UDim2.new(1, -10, 0, 10)
closeButton.Size = UDim2.fromOffset(42, 42)
closeButton.BackgroundColor3 = Color3.fromRGB(200, 50, 50)
closeButton.Text = "X"
closeButton.TextColor3 = Color3.new(1, 1, 1)
closeButton.Font = Enum.Font.GothamBlack
closeButton.TextSize = 20
closeButton.ZIndex=9
closeButton.Parent = panel
corner(closeButton, 12)
closeButton.Font=Enum.Font.FredokaOne
closeButton.TextSize=24

require(script:WaitForChild("CollectionView"))(indexPage,panel,catalogValue,
	ReplicatedStorage:WaitForChild("ShopFunction"),formatMoney,formatTime,M)

openButton.Activated:Connect(function()
	showTab(menu.last.Stuff)
	panel.Visible=true
end)
-- CollectionView refreshes when the Index is shown.
closeButton.MouseButton1Click:Connect(function()
	panel.Visible = false
end)

-- Prestige has its own button above Menu (not a menu tab any more)
do
	local prestigeButton = Instance.new("TextButton")
	prestigeButton.Name = "PrestigeButton"
	prestigeButton.AnchorPoint = Vector2.new(0, 0.5)
	prestigeButton.Position = UDim2.new(0, 10, 0.5, -56)
	prestigeButton.Size = UDim2.fromOffset(132, 36)
	prestigeButton.BackgroundColor3 = Color3.fromRGB(120, 60, 200)
	prestigeButton.Text = "Prestige"
	prestigeButton.TextColor3 = Color3.new(1, 1, 1)
	prestigeButton.Font = Enum.Font.GothamBlack
	prestigeButton.TextSize = 18
	prestigeButton.Parent = gui
	corner(prestigeButton, 10)
	stroke(prestigeButton, Color3.fromRGB(200, 160, 255), 2)
	M.hudButton(prestigeButton,"Titles")
	prestigeButton.MouseButton1Click:Connect(function()
		if panel.Visible and pages.Prestige and pages.Prestige.Visible then
			panel.Visible = false
		else
			showTab("Prestige")
			panel.Visible = true
		end
	end)
	if tabButtons.Prestige then
		tabButtons.Prestige.Visible = false
	end
end


------------------------------------------------------------------
-- SHOP tab: base paints & materials. Opened from the market stalls.
-- Buying only works near the market; equipping works anywhere.
------------------------------------------------------------------
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")
local shopEvent = ReplicatedStorage:WaitForChild("ShopEvent")
local shopCatalog = HttpService:JSONDecode(ReplicatedStorage:WaitForChild("ShopCatalog").Value)
local shopState = { Owned = {}, Equipped = {} }
local currentSlot = shopCatalog.Slots[1].Id

local shopPage = makePage("Shop", 3)

local categoryList = Instance.new("ScrollingFrame") -- scrolls if there are more categories than fit
categoryList.BorderSizePixel = 0
categoryList.ScrollBarThickness = 4
categoryList.AutomaticCanvasSize = Enum.AutomaticSize.Y
categoryList.CanvasSize = UDim2.new()
categoryList.BackgroundTransparency = 1
categoryList.Position = UDim2.fromOffset(12, 60)
categoryList.Size = UDim2.new(0, 146, 1, -110)
categoryList.Parent = shopPage
local catLayout = Instance.new("UIListLayout")
catLayout.Padding = UDim.new(0, 5)
catLayout.SortOrder = Enum.SortOrder.LayoutOrder
catLayout.Parent = categoryList

local grid = Instance.new("ScrollingFrame")
grid.BackgroundColor3 = Color3.fromRGB(35, 32, 42)
grid.BorderSizePixel = 0
grid.Position = UDim2.fromOffset(170, 104)
grid.Size = UDim2.new(1, -182, 1, -154)
grid.ScrollBarThickness = 6
grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
grid.CanvasSize = UDim2.new()
grid.Parent = shopPage
corner(grid, 10)
local gridPad = Instance.new("UIPadding")
gridPad.PaddingLeft = UDim.new(0, 10)
gridPad.PaddingTop = UDim.new(0, 10)
gridPad.PaddingRight = UDim.new(0, 10)
gridPad.PaddingBottom = UDim.new(0, 10)
gridPad.Parent = grid
local gridLayout = Instance.new("UIGridLayout")
gridLayout.CellSize = UDim2.new(.2,-10,0,188)
gridLayout.CellPadding = UDim2.fromOffset(10, 10)
gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
gridLayout.Parent = grid

local status = Instance.new("TextLabel")
status.AnchorPoint = Vector2.new(0, 1)
status.Position = UDim2.new(0, 12, 1, -10)
status.Size = UDim2.new(1, -24, 0, 34)
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 18
status.TextColor3 = GOLD
status.Text = ""
M.fit(status,18)
status.Parent = shopPage

local function priceText(item)
	if item.Price == 0 then
		return "FREE"
	end
	if item.Currency == "Gems" then
		return formatMoney(item.Price) .. " Gems"
	end
	return "$" .. formatMoney(item.Price)
end

local categoryButtons = {}
local renderGrid -- defined below

local function refreshShopState()
	local ok, result = pcall(function()
		return shopFunction:InvokeServer("GetState")
	end)
	if ok and result and result.ok and result.state then
		shopState = result.state
	end
end

local function shopAction(action, itemId)
	local ok, result = pcall(function()
		return shopFunction:InvokeServer(action, itemId)
	end)
	if not ok or not result then
		status.Text = "Something went wrong, try again"
		status.TextColor3 = Color3.fromRGB(255, 120, 120)
		return false
	end
	if result.state then
		shopState = result.state
	end
	status.Text = result.msg or ""
	status.TextColor3 = result.ok and Color3.fromRGB(150, 230, 150) or Color3.fromRGB(255, 120, 120)
	renderGrid()
	return result.ok
end

do
local selectedFilter="All"
local filters={}
local groups={
	{"Walls","WallColor","WallMaterial","TrimColor","TowerStyle"},
	{"Floors","FloorMaterial","CarpetColor","StairStyle","PathStyle"},
	{"Lights","LanternColor","LampStyle"},
}
local sections,groupOf,slotNames={},{},{}
local function navButton(parent,name,text)
	local b=Instance.new("TextButton")
	b.Name=name
	b.Text=text
	b.Size=UDim2.new(1,-6,0,42)
	b.Font=Enum.Font.GothamBold
	b.BorderSizePixel=0
	M.fit(b,16)
	corner(b,9)
	b.Parent=parent
	return b
end
local heading=M.text(shopPage,"",0,0,0,0,19,GOLD)
heading.Name="CategoryTitle"
local filter=navButton(shopPage,"Filter","Filter")
filter.AnchorPoint=Vector2.new(1,0)
filter.Position=UDim2.new(1,-12,0,59)
filter.Size=UDim2.fromOffset(114,40)
filter.BackgroundColor3=Color3.fromHex("544569")
filter.TextColor3=M.white
local options=Instance.new("ScrollingFrame")
options.Name="FilterOptions"
options.AnchorPoint=Vector2.new(1,0)
options.Position=UDim2.new(1,-12,0,103)
options.Visible=false
options.ZIndex=6
options.BackgroundColor3=DARK
options.BorderSizePixel=0
options.ScrollBarThickness=4
options.CanvasSize=UDim2.fromOffset(0,232)
options.Parent=shopPage
corner(options,10)
local function choose(slot,key)
	options.Visible=false
	currentSlot=slot
	selectedFilter=key
	grid.CanvasPosition=Vector2.zero
	status.Text=""
	renderGrid()
end
filter.Activated:Connect(function() options.Visible=not options.Visible end)
shopPage:GetPropertyChangedSignal("Visible"):Connect(function() options.Visible=false end)
panel:GetPropertyChangedSignal("Visible"):Connect(function() options.Visible=false end)
for i,key in ipairs({"All","Cash","Gems","Owned","Unlocked"}) do
	local b=navButton(options,key.."Filter",key)
	b.ZIndex=7
	b.Size=UDim2.new(1,-14,0,41)
	b.Position=UDim2.fromOffset(5,5+(i-1)*45)
	filters[key]=b
	b.Activated:Connect(function() choose(currentSlot,key) end)
end
local empty=navButton(shopPage,"ClearFilter","No matches. Show all")
empty.BackgroundColor3=Color3.fromHex("383047")
empty.TextColor3=GOLD
empty.Visible=false
empty.Activated:Connect(function() choose(currentSlot,"All") end)
categoryList.Name="DecorCategories"
grid.Name="DecorItems"
for i,group in ipairs(groups) do
	local name=group[1]
	local b=navButton(categoryList,name,name)
	b.LayoutOrder=i*10
	sections[name]=b
	M.menuButton(b,name,true)
	for j=2,#group do groupOf[group[j]]={name=name,order=i*10+j} end
	b.Activated:Connect(function()
		if groupOf[currentSlot].name~=name then choose(group[2],selectedFilter) end
		categoryList.CanvasPosition=Vector2.new(0,(i-1)*47)
	end)
end
for _,slot in ipairs(shopCatalog.Slots) do
	local b=navButton(categoryList,slot.Id,slot.Name)
	b.LayoutOrder=groupOf[slot.Id].order
	categoryButtons[slot.Id]=b
	slotNames[slot.Id]=slot.Name
	b.Activated:Connect(function() choose(slot.Id,selectedFilter) end)
end
function menu.layoutDecor()
	local w=panel.AbsoluteSize.X
	local rail=math.clamp(math.floor(w*.24),100,150)
	local left=rail+18
	local columns=math.clamp(math.floor((w-left-30)/145),1,5)
	categoryList.Size=UDim2.new(0,rail,1,-105)
	grid.Position=UDim2.fromOffset(left,105)
	grid.Size=UDim2.new(1,-left-10,1,-148)
	-- Keep the purchase button on screen in short landscape viewports.
	local height=math.clamp(panel.AbsoluteSize.Y-161,146,188)
	gridLayout.CellSize=UDim2.new(1/columns,-10,0,height)
	empty.Position=UDim2.fromOffset(left+6,115)
	empty.Size=UDim2.new(1,-left-22,0,44)
	options.Size=UDim2.fromOffset(140,math.clamp(panel.AbsoluteSize.Y-114,65,232))
	heading.Position=UDim2.fromOffset(left,59)
	heading.Size=UDim2.new(1,-left-132,0,40)
	heading.Visible=w>=400
	filter.Size=UDim2.fromOffset(w>=400 and 114 or w-left-12,40)
end
panel:GetPropertyChangedSignal("AbsoluteSize"):Connect(menu.layoutDecor)
renderGrid = function()
	local section=groupOf[currentSlot].name
	for name,b in pairs(sections) do
		local active=name==section
		M.select(b,active,true)
		b.Title.Text=name..(active and "  −" or "  +")
	end
	heading.Text=slotNames[currentSlot]
	filter.Text="Filter · "..selectedFilter
	for key,b in pairs(filters) do
		local active=key==selectedFilter
		b.BackgroundColor3=active and GOLD or Color3.fromHex("342F42")
		b.TextColor3=active and DARK or Color3.fromHex("EFE9FF")
	end
	empty.Visible=true
	for slotId, button in pairs(categoryButtons) do
		button.Visible=groupOf[slotId].name==section
		local on = slotId == currentSlot
		button.BackgroundColor3 = on and Color3.fromHex("915020") or Color3.fromHex("342C48")
		button.TextColor3 = on and Color3.fromHex("FFF391") or M.white
	end
	for _, child in ipairs(grid:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	for order, item in ipairs(shopCatalog.Items) do
		if item.Slot == currentSlot and (not (item.Collector or item.RewardOnly) or shopState.Owned[item.Id]) then
			local owned = shopState.Owned[item.Id] == true
			local equipped = shopState.Equipped[item.Slot] == item.Id
			local prestigeLocked = item.Prestige ~= nil and not owned and (shopState.Prestige or 0) < item.Prestige
			local EVENT_ATTR = { Rain = "RainEndsAt", Snowstorm = "SnowstormEndsAt", ["Blood Moon"] = "BloodMoonEndsAt", ["High Noon"] = "HighNoonEndsAt", Graveyard = "GraveyardEndsAt" }
			local EVENT_COLOR = { Rain = Color3.fromRGB(102,186,255), Snowstorm = Color3.fromRGB(150, 215, 255), ["High Noon"] = Color3.fromRGB(255, 175, 60), Graveyard = Color3.fromRGB(120, 230, 90) }
			local eventRunning = item.Event ~= nil and workspace:GetAttribute(EVENT_ATTR[item.Event] or "BloodMoonEndsAt") ~= nil
			local eventLocked = item.Event ~= nil and not owned and not eventRunning
			local eventColor = EVENT_COLOR[item.Event] or Color3.fromRGB(230, 40, 40)
			if selectedFilter=="Owned" and not owned then continue end
			if selectedFilter=="Unlocked" and (eventLocked or prestigeLocked) then continue end
			if (selectedFilter=="Cash" or selectedFilter=="Gems") and (item.Price==0 or item.Currency~=selectedFilter) then continue end
			empty.Visible=false

			local card = Instance.new("Frame")
			card.Name=item.Id
			card.LayoutOrder = order
			card.BackgroundColor3 = Color3.fromRGB(28, 26, 34)
			card.Parent = grid
			corner(card, 10)
			if item.Event or item.RewardOnly or item.Collector or (item.Prestige or 0)>=5 then M.shine(card) end
			if equipped then
				stroke(card, GOLD, 2)
			elseif item.Event then
				stroke(card, eventColor, 2)
			end

			local swatch = Instance.new("TextLabel")
			swatch.Position = UDim2.fromOffset(8, 8)
			swatch.Size = UDim2.new(1, -16, 1, -118)
			swatch.BackgroundColor3 = item.Color and Color3.fromHex(item.Color) or Color3.fromRGB(120, 120, 125)
			M.card(card,equipped and GOLD or item.Event and eventColor or swatch.BackgroundColor3)
			swatch.Text = ""
			swatch.TextColor3 = Color3.new(1, 1, 1)
			swatch.TextStrokeTransparency = 0.3
			swatch.Font = Enum.Font.GothamBold
			swatch.TextSize = 16
			swatch.Parent = card
			corner(swatch, 8)
			if item.Slot=="LampStyle" or item.Slot=="PathStyle" or item.Id=="Carpet_Stars" or item.Id=="Tower_Beacon" then
				local tint=Color3.fromRGB(255,200,120)
				for _,choice in ipairs(shopCatalog.Items) do
					if choice.Id==shopState.Equipped.LanternColor then
						tint=Color3.fromHex(choice.Color)
						break
					end
				end
				require(game.ReplicatedStorage:WaitForChild("BaseDecor")).preview(swatch,item,tint)
			elseif item.Accent then
				local g=Instance.new("UIGradient")
				local first,second=swatch.BackgroundColor3,Color3.fromHex(item.Accent)
				g.Color=ColorSequence.new({
					ColorSequenceKeypoint.new(0,first),ColorSequenceKeypoint.new(.495,first),
					ColorSequenceKeypoint.new(.505,second),ColorSequenceKeypoint.new(1,second),
				})
				g.Rotation=25
				swatch.BackgroundColor3=Color3.new(1,1,1)
				g.Parent=swatch
			elseif item.Material and not item.Animated then
				local col=swatch.BackgroundColor3
				swatch.BackgroundColor3=Color3.fromHex("201B2B")
				local sample=M.icon(swatch,"floor",.09,0,.82,1,col)
				for _,block in ipairs(sample:GetChildren()) do
					if block:IsA("BasePart") then block.Material=Enum.Material[item.Material] end
				end

			end
			if item.Animated == "Rainbow" then
				local g = Instance.new("UIGradient")
				g.Color = ColorSequence.new({
					ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 80, 80)),
					ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 230, 80)),
					ColorSequenceKeypoint.new(0.66, Color3.fromRGB(80, 210, 255)),
					ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 100, 255)),
				})
				swatch.BackgroundColor3 = Color3.new(1, 1, 1)
				g.Parent = swatch
			end
			if item.Event then
				local tag = Instance.new("TextLabel")
				tag.Position = UDim2.fromOffset(4, 4)
				tag.Size = UDim2.new(.5,-6,0,18)
				tag.BackgroundColor3 = eventColor
				tag.Text = string.upper(item.Event)
				tag.TextColor3 = DARK
				tag.Font = Enum.Font.GothamBlack
				tag.TextScaled = true
				tag.Parent = swatch
				corner(tag, 5)
			end

			local name = Instance.new("TextLabel")
			name.Position = UDim2.new(0,8,1,-106)
			name.Size = UDim2.new(1, -16, 0, 24)
			name.BackgroundTransparency = 1
			name.Text = item.Name
			name.TextColor3 = Color3.new(1, 1, 1)
			name.Font = Enum.Font.GothamBold
			name.TextScaled = true
			name.Parent = card
			local nameLimit = Instance.new("UITextSizeConstraint")
			nameLimit.MaxTextSize = 17
			nameLimit.Parent = name

			local price = Instance.new("TextLabel")
			price.Position = UDim2.new(0,8,1,-82)
			price.Size = UDim2.new(1, -16, 0, 20)
			price.BackgroundTransparency = 1
			price.Text = owned and "Owned" or (prestigeLocked and ("Unlocks at Prestige " .. item.Prestige))
				or (eventLocked and (item.Event .. " only")) or priceText(item)
			price.TextColor3 = owned and Color3.fromHex("C5BFD3") or (prestigeLocked or eventLocked) and GOLD
				or item.Currency=="Gems" and Color3.fromHex("70E6FF") or Color3.fromHex("96E696")
			price.Font = Enum.Font.Gotham
			price.TextSize = 15
			M.fit(price,15)
			price.Parent = card

			local action = Instance.new("TextButton")
			action.Position = UDim2.new(0,8,1,-56)
			action.Size = UDim2.new(1, -16, 0, 48)
			action.Font = Enum.Font.FredokaOne
			action.TextSize = 16
			M.fit(action,16)
			action.TextColor3 = Color3.new(1, 1, 1)
			action.Parent = card
			corner(action, 8)
			if equipped then
				action.Text = "EQUIPPED"
				action.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
				action.AutoButtonColor = false
			elseif owned then
				action.Text = "Equip"
				action.BackgroundColor3 = Color3.fromRGB(60, 120, 220)
				action.MouseButton1Click:Connect(function()
					shopAction("Equip", item.Id)
				end)
			elseif prestigeLocked or eventLocked then
				action.Text = eventLocked and "Event only" or "Locked"
				action.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
				action.AutoButtonColor = false
			else
				action.Text = "Buy"
				action.BackgroundColor3 = Color3.fromRGB(40, 170, 80)
				action.MouseButton1Click:Connect(function()
					shopAction("Buy", item.Id)
				end)
			end
		end
	end
end

end
local function openDecor(counter)
	status.Text=""
	showTab("Shop")
	panel.Visible=true
	if counter then require(ReplicatedStorage:WaitForChild("MarketRange"))(panel,counter,shopPage) end
	refreshShopState()
	renderGrid()
end
shopButton.Activated:Connect(function()
	if menu.last.Shop=="Shop" then openDecor() else showTab("Store") panel.Visible=true end
end)
tabButtons["Shop"].MouseButton1Click:Connect(function()
	refreshShopState()
	renderGrid()
end)
-- Event items unlock/lock live when an event starts or ends
for _, attr in ipairs({ "SnowstormEndsAt", "BloodMoonEndsAt", "HighNoonEndsAt", "GraveyardEndsAt", "RainEndsAt" }) do
	workspace:GetAttributeChangedSignal(attr):Connect(function()
		if shopPage.Visible then
			renderGrid()
		end
	end)
end

------------------------------------------------------------------
-- Free starter color pick (shown the first time you claim a base)
------------------------------------------------------------------
local function showStarterPicker()
	if gui:FindFirstChild("StarterPicker") then return end

	local modal = Instance.new("Frame")
	modal.Name = "StarterPicker"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromOffset(560, 300)
	M.tint(modal,Color3.fromHex("352449"),DARK,80)
	modal.Parent = gui
	corner(modal, 16)
	stroke(modal, GOLD, 3)

	local heading = Instance.new("TextLabel")
	heading.Size = UDim2.new(1, 0, 0, 50)
	heading.Position = UDim2.fromOffset(0, 10)
	heading.BackgroundTransparency = 1
	heading.Text = "Pick your base color!"
	heading.TextColor3 = GOLD
	heading.Font = Enum.Font.GothamBlack
	heading.TextSize = 28
	heading.Parent = modal

	local sub = Instance.new("TextLabel")
	sub.Size = UDim2.new(1, 0, 0, 24)
	sub.Position = UDim2.fromOffset(0, 56)
	sub.BackgroundTransparency = 1
	sub.Text = "It's free. Buy more paints and materials at the market in the plaza."
	sub.TextColor3 = Color3.fromRGB(200, 200, 200)
	sub.Font = Enum.Font.Gotham
	sub.TextSize = 15
	sub.Parent = modal

	local row = Instance.new("Frame")
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(20, 96)
	row.Size = UDim2.new(1, -40, 0, 130)
	row.Parent = modal
	local rowLayout = Instance.new("UIGridLayout")
	rowLayout.CellSize = UDim2.fromOffset(78, 118)
	rowLayout.CellPadding = UDim2.fromOffset(9, 0)
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowLayout.Parent = row

	for _, item in ipairs(shopCatalog.Items) do
		if item.Starter then
			local pick = Instance.new("TextButton")
			pick.BackgroundColor3 = Color3.fromHex(item.Color)
			pick.Text = ""
			pick.Parent = row
			corner(pick, 10)
			stroke(pick, Color3.new(1, 1, 1), 2)
			local pickName = Instance.new("TextLabel")
			pickName.AnchorPoint = Vector2.new(0.5, 1)
			pickName.Position = UDim2.new(0.5, 0, 1, -6)
			pickName.Size = UDim2.new(1, -8, 0, 30)
			pickName.BackgroundTransparency = 1
			pickName.Text = item.Name
			pickName.TextColor3 = Color3.new(1, 1, 1)
			pickName.TextStrokeTransparency = 0.2
			pickName.Font = Enum.Font.GothamBold
			pickName.TextScaled = true
			pickName.Parent = pick
			pick.MouseButton1Click:Connect(function()
				shopAction("PickStarter", item.Id)
				modal:Destroy()
			end)
		end
	end

	local skip = Instance.new("TextButton")
	skip.AnchorPoint = Vector2.new(0.5, 1)
	skip.Position = UDim2.new(0.5, 0, 1, -14)
	skip.Size = UDim2.fromOffset(160, 34)
	skip.BackgroundColor3 = Color3.fromRGB(60, 58, 70)
	skip.Text = "Keep default"
	skip.TextColor3 = Color3.new(1, 1, 1)
	skip.Font = Enum.Font.GothamBold
	skip.TextSize = 16
	skip.Parent = modal
	corner(skip, 8)
	skip.MouseButton1Click:Connect(function()
		pcall(function()
			shopFunction:InvokeServer("SkipStarter")
		end)
		modal:Destroy()
	end)
end

------------------------------------------------------------------
-- Codes popup (opened from the Codes stall in the plaza)
------------------------------------------------------------------
local function showCodesPopup()
	local existing = gui:FindFirstChild("CodesPopup")
	if existing then existing:Destroy() end

	local popup = Instance.new("Frame")
	popup.Name = "CodesPopup"
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.5)
	popup.Size = UDim2.new(1,-28,0,252)
	local limits=Instance.new("UISizeConstraint")
	limits.MaxSize=Vector2.new(420,252)
	limits.Parent=popup
	M.tint(popup,Color3.fromHex("352449"),DARK,80)
	popup.Parent = gui
	corner(popup, 16)
	stroke(popup, GOLD, 3)

	local heading = Instance.new("TextLabel")
	heading.Position = UDim2.fromOffset(0, 12)
	heading.Size = UDim2.new(1, 0, 0, 40)
	heading.BackgroundTransparency = 1
	heading.Text = "ENTER CODE"
	heading.TextColor3 = GOLD
	heading.Font = Enum.Font.GothamBlack
	heading.TextSize = 28
	heading.Parent = popup

	local box = Instance.new("TextBox")
	box.Position = UDim2.fromOffset(30, 64)
	box.Size = UDim2.new(1, -60, 0, 46)
	box.BackgroundColor3 = Color3.fromRGB(40, 38, 50)
	box.PlaceholderText = "Type a code..."
	box.Text = ""
	box.ClearTextOnFocus = false
	box.TextColor3 = Color3.new(1, 1, 1)
	box.Font = Enum.Font.GothamBold
	box.TextSize = 22
	box.Parent = popup
	corner(box, 10)

	local message = Instance.new("TextLabel")
	message.Position = UDim2.fromOffset(20, 116)
	message.Size = UDim2.new(1, -40, 0, 64)
	message.TextWrapped = true
	message.TextScaled = true
	local fontLimit=Instance.new("UITextSizeConstraint")
	fontLimit.MinTextSize=11
	fontLimit.MaxTextSize=17
	fontLimit.Parent=message
	message.BackgroundTransparency = 1
	message.Text = ""
	message.TextColor3 = Color3.fromRGB(200, 200, 200)
	message.Font = Enum.Font.GothamBold
	message.TextSize = 17
	message.Parent = popup

	local redeem = Instance.new("TextButton")
	redeem.Position = UDim2.new(0, 30, 1, -66)
	redeem.Size = UDim2.new(0.5, -40, 0, 44)
	redeem.BackgroundColor3 = Color3.fromRGB(40, 170, 80)
	redeem.Text = "Redeem"
	redeem.TextColor3 = Color3.new(1, 1, 1)
	redeem.Font = Enum.Font.GothamBlack
	redeem.TextSize = 20
	redeem.Parent = popup
	corner(redeem, 10)

	local close = Instance.new("TextButton")
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -30, 1, -66)
	close.Size = UDim2.new(0.5, -40, 0, 44)
	close.BackgroundColor3 = Color3.fromRGB(70, 68, 80)
	close.Text = "Close"
	close.TextColor3 = Color3.new(1, 1, 1)
	close.Font = Enum.Font.GothamBlack
	close.TextSize = 20
	close.Parent = popup
	corner(close, 10)

	local busy = false
	local function submit()
		if busy then return end
		busy = true
		message.Text = "Checking..."
		message.TextColor3 = Color3.fromRGB(200, 200, 200)
		local ok, result = pcall(function()
			return shopFunction:InvokeServer("Redeem", box.Text)
		end)
		if ok and result then
			message.Text = result.msg or ""
			message.TextColor3 = result.ok and Color3.fromRGB(150, 230, 150) or Color3.fromRGB(255, 120, 120)
		else
			message.Text = "Something went wrong, try again"
			message.TextColor3 = Color3.fromRGB(255, 120, 120)
		end
		busy = false
	end
	redeem.MouseButton1Click:Connect(submit)
	box.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			submit()
		end
	end)
	close.MouseButton1Click:Connect(function()
		popup:Destroy()
	end)
end

------------------------------------------------------------------
-- Small notices at the top of the screen ("VIP unlocked!" etc.)
------------------------------------------------------------------
local TweenService = game:GetService("TweenService")

local function toast(text)
	local isAdmin=tostring(text):lower():match("^admin[%s:]")
	M.notice(text,isAdmin and Color3.fromHex("D7ADFF") or M.white,5)
end

------------------------------------------------------------------
-- Daily Spin popup: a reel that rolls and stops on your prize
------------------------------------------------------------------
local spinCatalog = HttpService:JSONDecode(ReplicatedStorage:WaitForChild("SpinCatalog").Value)

local function formatDuration(seconds)
	seconds = math.max(0, math.floor(seconds))
	return string.format("%d:%02d:%02d", math.floor(seconds / 3600), math.floor(seconds % 3600 / 60), seconds % 60)
end

local spinPopupUpdate -- set while the spin popup is open, so purchases can refresh it
local function oddsText(weights)
	local parts,total={},0
	for i,r in ipairs(spinCatalog.Rewards) do total+=(weights and weights[i] or r.Weight) end
	for i,r in ipairs(spinCatalog.Rewards) do
		local w=weights and weights[i] or r.Weight
		local pct=string.format("%.2f",100*w/total):gsub("0+$",""):gsub("%.$","")
		table.insert(parts,r.Name.." "..pct.."%")
	end
	return "Odds: " .. table.concat(parts, "  |  ")
end

local function showSpinPopup(info)
	info = info or {}
	local existing = gui:FindFirstChild("SpinPopup")
	if existing then existing:Destroy() end

	local popup = Instance.new("Frame")
	popup.Name = "SpinPopup"
	popup.AnchorPoint = Vector2.new(0.5, 0.5)
	popup.Position = UDim2.fromScale(0.5, 0.5)
	popup.Size = UDim2.fromOffset(640, 380)
	M.tint(popup,Color3.fromHex("352449"),DARK,80)
	popup.Parent = gui
	corner(popup, 16)
	stroke(popup, GOLD, 3)

	local heading = Instance.new("TextLabel")
	heading.Position = UDim2.fromOffset(0, 12)
	heading.Size = UDim2.new(1, 0, 0, 40)
	heading.BackgroundTransparency = 1
	heading.Text = "DAILY SPIN"
	heading.TextColor3 = GOLD
	heading.Font = Enum.Font.GothamBlack
	heading.TextSize = 30
	heading.Parent = popup

	-- The reel window
	local TILE = 140
	local window = Instance.new("Frame")
	window.Position = UDim2.fromOffset(20, 60)
	window.Size = UDim2.new(1, -40, 0, 96)
	window.BackgroundColor3 = Color3.fromRGB(14, 12, 18)
	window.ClipsDescendants = true
	window.Parent = popup
	corner(window, 10)

	local strip = Instance.new("Frame")
	strip.BackgroundTransparency = 1
	strip.Size = UDim2.new(0, TILE * 40, 1, 0)
	strip.Parent = window

	local marker = Instance.new("Frame")
	marker.AnchorPoint = Vector2.new(0.5, 0)
	marker.Position = UDim2.fromScale(0.5, 0)
	marker.Size = UDim2.new(0, 4, 1, 0)
	marker.BackgroundColor3 = GOLD
	marker.BorderSizePixel = 0
	marker.ZIndex = 5
	marker.Parent = window

	local function fillStrip(targetIndex, targetSlot)
		for _, child in ipairs(strip:GetChildren()) do
			child:Destroy()
		end
		for i = 1, 40 do
			local reward
			if i == targetSlot and targetIndex then
				reward = spinCatalog.Rewards[targetIndex]
			else
				reward = spinCatalog.Rewards[math.random(#spinCatalog.Rewards)]
			end
			local tile = Instance.new("TextLabel")
			tile.Position = UDim2.fromOffset((i - 1) * TILE + 4, 8)
			tile.Size = UDim2.new(0, TILE - 8, 1, -16)
			tile.BackgroundColor3 = Color3.fromRGB(35, 32, 42)
			tile.Text = reward.Name
			tile.TextColor3 = Color3.fromHex(reward.Color)
			tile.Font = Enum.Font.GothamBlack
			tile.TextScaled = true
			tile.Parent = strip
			M.card(tile,tile.TextColor3)
			M.box(tile,"Band",.08,.86,.84,.04,tile.TextColor3)
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 22
			limit.Parent = tile
		end
	end
	fillStrip(nil, nil)

	-- Odds are always visible (required before any paid re-spin)
	local odds = Instance.new("TextLabel")
	odds.Position = UDim2.fromOffset(20, 162)
	odds.Size = UDim2.new(1, -40, 0, 40)
	odds.BackgroundTransparency = 1
	odds.Text = oddsText(info.weights)
	odds.TextColor3 = Color3.fromRGB(170, 170, 170)
	odds.Font = Enum.Font.Gotham
	odds.TextScaled = true
	odds.TextWrapped = true
	odds.Parent = popup
	local oddsLimit = Instance.new("UITextSizeConstraint")
	oddsLimit.MaxTextSize = 14
	oddsLimit.Parent = odds

	local message = Instance.new("TextLabel")
	message.Position = UDim2.fromOffset(20, 208)
	message.Size = UDim2.new(1, -40, 0, 50)
	message.BackgroundTransparency = 1
	message.Text = ""
	message.TextColor3 = Color3.fromRGB(220, 220, 220)
	message.Font = Enum.Font.GothamBold
	message.TextScaled = true
	message.Parent = popup
	local messageLimit = Instance.new("UITextSizeConstraint")
	messageLimit.MaxTextSize = 20
	messageLimit.Parent = message

	local function makeButton(text, color, xScale, xOffset, width)
		local b = Instance.new("TextButton")
		b.Position = UDim2.new(xScale, xOffset, 1, -70)
		b.Size = UDim2.new(width, -20, 0, 48)
		b.BackgroundColor3 = color
		b.Text = text
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBlack
		b.TextScaled = true
		b.Parent = popup
		corner(b, 10)
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 20
		limit.Parent = b
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 8)
		pad.PaddingRight = UDim.new(0, 8)
		pad.Parent = b
		return b
	end
	local spin = makeButton("SPIN!", Color3.fromRGB(40, 170, 80), 0, 20, 0.4)
	local respin = makeButton("Spin again", Color3.fromRGB(0, 176, 111), 0.4, 10, 0.35)
	local close = makeButton("Close", Color3.fromRGB(70, 68, 80), 0.75, 0, 0.25)

	-- State, refreshed by the server after each spin or purchase
	local readyAt = os.clock() + (info.nextIn or 0)
	local extra = info.extra or 0
	local canRespin = info.canRespin == true
	local respinPrice = info.respinPrice or 49
	local spinning = false

	local function updateButtons()
		local left = readyAt - os.clock()
		if spinning then
			spin.Text = "Spinning..."
			spin.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
		elseif left <= 0 then
			spin.Text = "SPIN!"
			spin.BackgroundColor3 = Color3.fromRGB(40, 170, 80)
		elseif extra > 0 then
			spin.Text = "SPIN! (" .. extra .. " extra)"
			spin.BackgroundColor3 = Color3.fromRGB(40, 170, 80)
		else
			spin.Text = "Free spin in " .. formatDuration(left)
			spin.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
		end
		respin.Visible = canRespin and not spinning and left > 0 and extra == 0
		respin.Text = "Spin again (" .. respinPrice .. " R$)"
	end

	local function applyInfo(newInfo)
		if not newInfo then return end
		odds.Text=oddsText(newInfo.weights)
		readyAt = os.clock() + (newInfo.nextIn or 0)
		extra = newInfo.extra or 0
		canRespin = newInfo.canRespin == true
		respinPrice = newInfo.respinPrice or respinPrice
		updateButtons()
	end
	spinPopupUpdate = applyInfo

	updateButtons()
	task.spawn(function()
		while popup.Parent do
			updateButtons()
			task.wait(1)
		end
		if spinPopupUpdate == applyInfo then
			spinPopupUpdate = nil
		end
	end)

	spin.MouseButton1Click:Connect(function()
		if spinning then return end
		if readyAt - os.clock() > 0 and extra <= 0 then return end
		spinning = true
		updateButtons()
		message.Text = ""
		local ok, result = pcall(function()
			return shopFunction:InvokeServer("Spin")
		end)
		if not ok or not result or not result.ok then
			message.Text = (ok and result and result.msg) or "Something went wrong, try again"
			message.TextColor3 = Color3.fromRGB(255, 120, 120)
			spinning = false
			if ok and result then applyInfo(result.info) end
			updateButtons()
			return
		end

		-- Roll the reel so the prize tile stops under the marker
		local targetSlot = 34
		fillStrip(result.index, targetSlot)
		strip.Position = UDim2.fromOffset(0, 0)
		local offset = math.random(-TILE * 0.3, TILE * 0.3)
		local finalX = -(targetSlot-.5)*TILE + offset
		local tween = TweenService:Create(strip, TweenInfo.new(4.5, Enum.EasingStyle.Quart, Enum.EasingDirection.Out),
			{ Position = UDim2.new(.5, finalX, 0, 0) })
		tween:Play()
		tween.Completed:Wait()
		if result.token then
			local completed,receipt=pcall(shopFunction.InvokeServer,shopFunction,"FinishSpin",result.token)
			if completed and receipt and receipt.ok then result=receipt else result.msg="Reward is being delivered" end
		end
		message.Text = result.msg or ""
		message.TextColor3 = GOLD
		spinning = false
		applyInfo(result.info)
	end)

	respin.MouseButton1Click:Connect(function()
		pcall(function()
			shopFunction:InvokeServer("BuyRespin")
		end)
	end)

	close.MouseButton1Click:Connect(function()
		popup:Destroy()
	end)
end

-- VIP is available from the Store.

------------------------------------------------------------------
-- Steal alarm: flash, sound, and a red outline on the thief
------------------------------------------------------------------
local thiefHighlights = {}

local theftNotices={}
local function stealAlert(data)
	local key="StealBanner_"..tostring(data.Thief)
	local banner=M.notice("THIEF! "..tostring(data.ThiefName).." is stealing your "..tostring(data.Item).."!\nHit them with your bat!", Color3.fromHex("FF8585"),30,key,true)
	theftNotices[key]=banner
	banner.Destroying:Connect(function()
		if theftNotices[key]==banner then theftNotices[key]=nil end
	end)
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(255, 0, 0)
	flash.BackgroundTransparency = 0.55
	flash.ZIndex = 50
	flash.Parent = gui
	TweenService:Create(flash, TweenInfo.new(1.2), { BackgroundTransparency = 1 }):Play()
	game:GetService("Debris"):AddItem(flash, 1.3)
	task.spawn(function()
		for _ = 1, 3 do
			local s = Instance.new("Sound")
			s.SoundId = "rbxasset://sounds/electronicpingshort.wav"
			s.PlaybackSpeed = 0.6
			s.Volume = 1
			s.Parent = gui
			s:Play()
			game:GetService("Debris"):AddItem(s, 2)
			task.wait(0.35)
		end
	end)
	local thief = Players:GetPlayerByUserId(data.Thief)
	if thief and thief.Character then
		local old = thiefHighlights[data.Thief]
		if old then old:Destroy() end
		local highlight = Instance.new("Highlight")
		highlight.FillColor = Color3.fromRGB(255, 0, 0)
		highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency = 0.4
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
		highlight.Parent = thief.Character
		thiefHighlights[data.Thief] = highlight
	end
end

local function stealEnded(data)
	local banner = theftNotices["StealBanner_" .. tostring(data.Thief)]
	if banner then banner:Destroy() end
	local highlight = thiefHighlights[data.Thief]
	if highlight then
		highlight:Destroy()
		thiefHighlights[data.Thief] = nil
	end
end

shopEvent.OnClientEvent:Connect(function(kind, extra, counter)
	if kind == "StealAlert" then
		stealAlert(extra)
	elseif kind == "StealEnded" then
		stealEnded(extra)
	elseif kind == "Notify" then
		toast(extra)
	elseif kind == "Knockdown" then
		-- Hit by a bat: tip over with a little push, then get back up
		local character = Players.LocalPlayer.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if humanoid and root and humanoid.Health > 0 then
			humanoid.PlatformStand = true
			local push = (extra and extra.Push) or Vector3.zero
			root:ApplyImpulse((push * ((extra and extra.Power) or 35) + Vector3.new(0, (extra and extra.Lift) or 25, 0)) * root.AssemblyMass) -- Power/Lift: Midas Hand
			root:ApplyAngularImpulse(Vector3.new(push.Z, 0, -push.X) * 8 * root.AssemblyMass)
			task.delay((extra and extra.Time) or 1.5, function()
				if humanoid.Parent then
					humanoid.PlatformStand = false
					humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
				end
			end)
		end
	elseif kind == "Spin" then
		showSpinPopup(extra)
	elseif kind == "SpinRefresh" then
		if spinPopupUpdate then
			spinPopupUpdate(extra)
		end
		toast("+1 spin added!")
	elseif kind == "Codes" then
		showCodesPopup()
		require(ReplicatedStorage:WaitForChild("MarketRange"))(gui.CodesPopup, counter)
	elseif kind == "Open" then
		openDecor(counter)
	elseif kind == "StarterPick" then
		task.wait(0.3) -- the first-visit flyover goes first (Showtime)
		while Players.LocalPlayer:GetAttribute("IntroPlaying") do task.wait(0.1) end
		showStarterPicker()
	end
end)

------------------------------------------------------------------
-- Store sections stay mounted. Navigation jumps within the same scrolling frame.
------------------------------------------------------------------
do
	local MarketplaceService = game:GetService("MarketplaceService")
	local Store = require(ReplicatedStorage:WaitForChild("RobuxStore"))
	local storeCatalog = HttpService:JSONDecode(ReplicatedStorage:WaitForChild("StoreCatalog").Value)
	local storePage = makePage("Store", 4)
	local originalOrder = gui.DisplayOrder
	local starterGui=game:GetService("StarterGui")
	local restoreList=false
	local function layerStore()
		local active = panel.Visible
		-- An expanded Roblox player list intercepts clicks over the close button.
		if active and starterGui:GetCoreGuiEnabled(Enum.CoreGuiType.PlayerList) then
			starterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList,false)
			restoreList=true
		elseif not active and restoreList then
			starterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList,true)
			restoreList=false
		end
		gui.DisplayOrder = active and math.max(10, originalOrder) or originalOrder
		gui.PrestigeButton.Visible = not active
		openButton.Visible = not active
		shopButton.Visible = not active
	end
	storePage:GetPropertyChangedSignal("Visible"):Connect(layerStore)
	indexPage:GetPropertyChangedSignal("Visible"):Connect(layerStore)
	layerStore()
	panel:GetPropertyChangedSignal("Visible"):Connect(layerStore)
	local GREEN = Color3.fromRGB(0, 176, 111)
	local CARD = Color3.fromRGB(35, 32, 42)

	local list = Instance.new("ScrollingFrame")
	list.BackgroundTransparency = 1
	list.BorderSizePixel = 0
	list.Name = "StoreList"
	-- Leave room for the card strokes outside the rounded edges.
	list.Position = UDim2.fromOffset(10, 110)
	list.Size = UDim2.new(1, -25, 1, -122)
	local inset = Instance.new("UIPadding")
	inset.Name = "CardInset"
	inset.PaddingLeft = UDim.new(0, 5)
	inset.PaddingTop = UDim.new(0, 5)
	inset.PaddingBottom = UDim.new(0, 5)
	inset.Parent = list
	list.ScrollingDirection = Enum.ScrollingDirection.Y
	list.ScrollBarThickness = 6
	list.AutomaticCanvasSize = Enum.AutomaticSize.Y
	list.CanvasSize = UDim2.new()
	list.Parent = storePage
	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 12)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = list

	local function label(parent, text, size, color, font, h)
		local l = Instance.new("TextLabel")
		l.BackgroundTransparency = 1
		l.Size = UDim2.new(1, 0, 0, h or size + 6)
		l.Text = text
		l.TextColor3 = color or Color3.new(1, 1, 1)
		l.Font = font or Enum.Font.GothamBold
		l.TextSize = size
		l.TextWrapped = true
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.Parent = parent
		return l
	end
	local function buyButton(parent, text, color)
		local b = Instance.new("TextButton")
		b.BackgroundColor3 = color or GREEN
		b.Text = text
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Font = Enum.Font.GothamBlack
		b.TextSize = 18
		b.Parent = parent
		corner(b, 10)
		return b
	end
	-- the real Robux price from Roblox (falls back to the catalog's price)
	local function showPrice(button, prefix, productId, fallback)
		button.Text = prefix .. fallback .. " R$"
		task.spawn(function()
			local ok, info = pcall(function() return MarketplaceService:GetProductInfo(productId, Enum.InfoType.Product) end)
			if ok and info and info.PriceInRobux and button.Active then button.Text = prefix .. info.PriceInRobux .. " R$" end
		end)
	end
	local function promptProduct(id)
		MarketplaceService:PromptProductPurchase(player, id)
	end

	-- ICONS -----------------------------------------------------------------
	-- a real game model (ReplicatedStorage.StoreIcons, built by the server) in a small 3D view
	local storeIcons = ReplicatedStorage:WaitForChild("StoreIcons", 10)
	-- camera angle + zoom per model (the Trap is a flat plate, the coil's mesh is long and thin)
	local VIEWS = {
		Trap = { Dir = Vector3.new(0, 0.25, 1), Dist = 4.6, Bright = true },
		FusionCoil = { Dir = Vector3.new(1, 0.35, 0.25), Dist = 5, Bright = true },
		Gem = { Dist = 2.6 },
	}
	local function viewIcon(parent, name)
		local view = VIEWS[name] or {}
		local vp = Instance.new("ViewportFrame")
		vp.BackgroundTransparency = 1
		vp.Size = UDim2.fromScale(1, 1)
		vp.Ambient = view.Bright and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(190, 190, 190)
		vp.LightColor = Color3.new(1, 1, 1)
		vp.LightDirection = Vector3.new(-1, -1.5, -1)
		vp.Parent = parent
		local src = storeIcons and storeIcons:FindFirstChild(name)
		if not src then return vp end
		local model = Instance.new("Model")
		src:Clone().Parent = model
		model.Parent = vp
		local cf, size = model:GetBoundingBox()
		local cam = Instance.new("Camera")
		cam.FieldOfView = 30
		cam.Parent = vp
		vp.CurrentCamera = cam
		local dist = view.Dist or (size.Magnitude / 2) / math.tan(math.rad(15)) * 1.02
		cam.CFrame = CFrame.lookAt(cf.Position + (view.Dir or Vector3.new(1, 0.6, 1)).Unit * dist, cf.Position)
		return vp
	end
	-- old-school green banknotes, fanned; more bills for bigger packs
	local function cashIcon(parent, bills)
		for k = 1, bills do
			local bill = Instance.new("Frame")
			bill.AnchorPoint = Vector2.new(0.5, 0.5)
			bill.Size = UDim2.fromScale(0.86, 0.46)
			bill.Position = UDim2.fromScale(0.5 + (k - (bills + 1) / 2) * 0.06, 0.62 - (k - 1) * 0.11)
			bill.Rotation = bills == 1 and -8 or (k % 2 == 0 and 7 or -7)
			bill.BackgroundColor3 = Color3.fromRGB(96, 178, 74)
			bill.ZIndex = 2 + k * 3
			bill.Parent = parent
			corner(bill, 4)
			stroke(bill, Color3.fromRGB(36, 92, 30), 2)
			local oval = Instance.new("Frame")
			oval.AnchorPoint = Vector2.new(0.5, 0.5)
			oval.Position = UDim2.fromScale(0.5, 0.5)
			oval.Size = UDim2.fromScale(0.42, 0.78)
			oval.BackgroundColor3 = Color3.fromRGB(150, 214, 118)
			oval.ZIndex = bill.ZIndex + 1
			oval.Parent = bill
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = oval
			local sign = Instance.new("TextLabel")
			sign.BackgroundTransparency = 1
			sign.Size = UDim2.fromScale(1, 1)
			sign.Text = "$"
			sign.TextScaled = true
			sign.Font = Enum.Font.GothamBlack
			sign.TextColor3 = Color3.fromRGB(36, 92, 30)
			sign.ZIndex = bill.ZIndex + 2
			sign.Parent = oval
		end
	end
	-- the icon you upload for a gamepass / product on Roblox (nothing until there is one)
	local function productIcon(parent, id, infoType)
		task.spawn(function()
			local ok, info = pcall(function() return MarketplaceService:GetProductInfo(id, infoType) end)
			local image = ok and info and info.IconImageAssetId
			if image and image ~= 0 then
				local img = Instance.new("ImageLabel")
				img.BackgroundTransparency = 1
				img.Size = UDim2.fromScale(1, 1)
				img.Image = "rbxassetid://" .. image
				img.Parent = parent
			end
		end)
	end

	local state = { starterBought = false }

	-- STARTER PACK -----------------------------------------------------
	local starter = Store.StarterPack
	do
		local card = Instance.new("Frame")
		card.Name = "StarterPack"
		card.LayoutOrder = 1
		card.Size = UDim2.new(1, -8, 0, 186)
		card.BackgroundColor3 = Color3.fromRGB(60, 45, 20)
		card.Parent = list
		corner(card, 14)
		stroke(card, GOLD, 3)
		local inner = Instance.new("Frame")
		inner.BackgroundTransparency = 1
		inner.Position = UDim2.fromOffset(16, 10)
		inner.Size = UDim2.new(0.74, -24, 1, -20)
		inner.Parent = card
		local il = Instance.new("UIListLayout")
		il.Padding = UDim.new(0, 2)
		il.Parent = inner
		il.SortOrder = Enum.SortOrder.LayoutOrder
		label(inner, "STARTER PACK", 26, GOLD, Enum.Font.GothamBlack).LayoutOrder = 1
		label(inner, "One time only!", 14, Color3.fromRGB(255, 220, 150)).LayoutOrder = 2
		local tiles = Instance.new("Frame")
		tiles.BackgroundTransparency = 1
		tiles.Size = UDim2.new(1, 0, 0, 104)
		tiles.LayoutOrder = 3
		tiles.Parent = inner
		local tl2 = Instance.new("UIListLayout")
		tl2.FillDirection = Enum.FillDirection.Horizontal
		tl2.Padding = UDim.new(0, 8)
		tl2.SortOrder = Enum.SortOrder.LayoutOrder
		tl2.Parent = tiles
		local function tile(order, drawIcon, caption)
			local t = Instance.new("Frame")
			t.LayoutOrder = order
			t.BackgroundColor3 = Color3.fromRGB(95, 72, 30)
			t.Size = UDim2.new(0.25, -6, 0, 104)
			t.Parent = tiles
			corner(t, 10)
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Position = UDim2.new(0.5, -31, 0, 4)
			holder.Size = UDim2.fromOffset(62, 62)
			holder.Parent = t
			drawIcon(holder)
			local cap = label(t, caption, 12, Color3.new(1, 1, 1), Enum.Font.GothamBold, 32)
			cap.Position = UDim2.fromOffset(4, 68)
			cap.Size = UDim2.new(1, -8, 0, 32)
			cap.TextXAlignment = Enum.TextXAlignment.Center
			cap.TextYAlignment = Enum.TextYAlignment.Top
			cap.TextScaled = true
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 13
			limit.Parent = cap
		end
		tile(1, function(h) cashIcon(h, 2) end, "$" .. formatMoney(starter.Cash) .. " Cash")
		tile(2, function(h) viewIcon(h, "Gem") end, starter.Gems .. " Gems")
		tile(3, function(h) viewIcon(h, "FusionCoil") end, "Fusion Coil\n(forever!)")
		tile(4, function(h) viewIcon(h, "EpicCrate") end, "Epic Crate\n(30s unbox)")
		local buy = buyButton(card, "", GREEN)
		buy.AnchorPoint = Vector2.new(1, 0.5)
		buy.Position = UDim2.new(1, -16, 0.5, 0)
		local function fitStarter()
			local narrow=storePage.AbsoluteSize.X<530
			card.Size=UDim2.new(1,-8,0,narrow and 242 or 186)
			inner.Size=UDim2.new(narrow and 1 or .74,narrow and -32 or -24,1,-20)
			buy.Position=narrow and UDim2.new(1,-16,1,-33) or UDim2.new(1,-16,.5,0)
			buy.Size=narrow and UDim2.new(1,-32,0,44) or UDim2.new(.26,-16,0,56)
		end
		storePage:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitStarter)
		fitStarter()
		local function disable(text)
			buy.Text = text
			buy.Active = false
			buy.AutoButtonColor = false
			buy.BackgroundColor3 = TAB_OFF
		end
		if starter.ProductId == 0 then
			disable("Unavailable")
		else
			disable("Checking...")
			local checking,requesting=false,false
			local function locked()
				if state.starterBought or player:GetAttribute("StarterOwned") then
					state.starterBought=true
					disable("Owned")
					return true
				end
				if requesting or player:GetAttribute("StarterPending") then
					disable("Pending...")
					return true
				end
				return false
			end
			local function refreshStarter()
				if locked() or checking or not panel.Visible or not storePage.Visible then return end
				checking=true
				disable("Checking...")
				local ok,result=pcall(function() return shopFunction:InvokeServer("StoreState") end)
				checking=false
				if locked() then return end
				if not ok or not result or not result.ok then
					task.delay(2,refreshStarter)
				elseif result.starterBought then
					state.starterBought=true
					disable("Owned")
				elseif result.starterAllowed==false then
					disable("Unavailable")
				else
					buy.Active=true
					buy.AutoButtonColor=true
					buy.BackgroundColor3=GREEN
					showPrice(buy,"Buy ",starter.ProductId,starter.Price)
				end
			end
			panel:GetPropertyChangedSignal("Visible"):Connect(refreshStarter)
			storePage:GetPropertyChangedSignal("Visible"):Connect(refreshStarter)
			player:GetAttributeChangedSignal("StarterOwned"):Connect(refreshStarter)
			player:GetAttributeChangedSignal("StarterPending"):Connect(refreshStarter)
			task.defer(refreshStarter)
			buy.Activated:Connect(function()
				if not buy.Active or locked() then return end
				requesting=true
				disable("Pending...")
				local ok,result=pcall(function() return shopFunction:InvokeServer("PromptStarter") end)
				requesting=false
				if not ok or not result or not result.ok then
					refreshStarter()
				else
					-- Handle a quick cancellation that replicated during InvokeServer.
					task.delay(1,refreshStarter)
				end
			end)
		end
	end

	-- MYTHIC CRATE PACKS -------------------------------------------------
	local packs = {}
	for _, p in ipairs(Store.Mythic.Packs) do if p.ProductId ~= 0 then table.insert(packs, p) end end
	if #packs > 0 then
		local pink = Color3.fromRGB(255,117,185)
		local card = Instance.new("Frame")
		card.Name = "MythicPacks"
		card.LayoutOrder = 2
		card.Size = UDim2.new(1,-8,0,202)
		card.BackgroundColor3 = Color3.new(1,1,1)
		card.Parent = list
		corner(card,14)
		stroke(card,pink,2)
		local gradient = Instance.new("UIGradient")
		gradient.Color = ColorSequence.new(Color3.fromRGB(94,24,71),Color3.fromRGB(37,20,55))
		gradient.Rotation = 18
		gradient.Parent = card
		local preview = Instance.new("Frame")
		preview.Size = UDim2.new(.18,0,0,174)
		preview.Position = UDim2.fromOffset(0,14)
		preview.BackgroundTransparency = 1
		preview.Parent = card
		viewIcon(preview,"MythicCrate")
		local function textAt(parent, value, x, y, width, height, size, color)
			local t = label(parent,value,size,color,Enum.Font.GothamBlack)
			t.Position = UDim2.new(x,0,0,y)
			t.Size = UDim2.new(width,0,0,height)
			t.TextScaled = true
			t.TextXAlignment = Enum.TextXAlignment.Center
			local max = Instance.new("UITextSizeConstraint")
			max.MaxTextSize = size
			max.Parent = t
			return t
		end
		textAt(card,"MYTHIC CRATES",.18,10,.39,32,25,pink).TextXAlignment = Enum.TextXAlignment.Left
		textAt(card,"0s on bench   •   "..Store.Mythic.MutationMult.."× mutation chance   •   "..Store.Mythic.SecretMult.."× secret chance",.18,43,.79,22,15).TextXAlignment = Enum.TextXAlignment.Left
		local queueHint=textAt(card,"",.58,12,.40,28,14,Color3.fromRGB(255,206,233))
		queueHint.TextXAlignment=Enum.TextXAlignment.Right
		local function queueLabel()
			local n=player:GetAttribute("MythicQueued") or 0
			queueHint.Text="Bench → Stash → Queue"..(n>0 and ("  •  "..n.." waiting") or "")
		end
		queueLabel()
		local connection=player:GetAttributeChangedSignal("MythicQueued"):Connect(queueLabel)
		card.Destroying:Connect(function() connection:Disconnect() end)
		local row = Instance.new("Frame")
		row.BackgroundTransparency = 1
		row.Position = UDim2.new(.18,0,0,79)
		row.Size = UDim2.new(.82,-16,0,105)
		row.Parent = card
		local layout = Instance.new("UIGridLayout")
		layout.CellSize = UDim2.new(1/#packs,-9,1,0)
		layout.CellPadding = UDim2.fromOffset(11,0)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = row

		local detail = Instance.new("Frame")
		detail.BackgroundColor3 = Color3.fromRGB(36,18,42)
		detail.Position = UDim2.fromOffset(14,198)
		detail.Size = UDim2.new(1,-28,0,256)
		detail.Visible = false
		detail.Parent = card
		corner(detail,10)
		local title = textAt(detail,"",.02,6,.64,26,17,pink)
		title.TextXAlignment = Enum.TextXAlignment.Left
		local tint = {Common="D2D1DD",Uncommon="7DE397",Rare="72BCFF",Epic="C592FF",
			Legendary="FFCD55",Mini="FF9D59",Secret="FF89CC",Mega="FF626F",Ultra="7AF4FF"}
		local rows = {}
		local function oddsRow(i)
			if rows[i] then return rows[i] end
			local f=Instance.new("Frame")
			f.BackgroundColor3=Color3.fromRGB(57,36,64)
			f.Size=UDim2.new(.475,0,0,26)
			f.Position=UDim2.new(i<=6 and .017 or .508,0,0,41+((i-1)%6)*29)
			f.Parent=detail
			corner(f,6)
			local tier=textAt(f,"",.02,0,.27,26,12)
			tier.TextXAlignment=Enum.TextXAlignment.Left
			local name=textAt(f,"",.3,0,.49,26,14)
			name.Font=Enum.Font.GothamBold
			name.TextXAlignment=Enum.TextXAlignment.Left
			local chance=textAt(f,"",.79,0,.19,26,14)
			chance.TextXAlignment=Enum.TextXAlignment.Right
			rows[i]={frame=f,tier=tier,name=name,chance=chance}
			return rows[i]
		end
		local mutations = textAt(detail,"",.02,216,.96,32,14,GOLD)
		mutations.TextXAlignment = Enum.TextXAlignment.Left
		local buy = buyButton(detail,"",GREEN)
		buy.Position = UDim2.new(.68,0,0,6)
		buy.Size = UDim2.new(.30,0,0,30)
		buy.TextSize = 15
		local options, prices = {}, {}
		local selected, quote
		local revision = 0
		local function paint()
			for _,p in ipairs(packs) do
				local opt, price = options[p], prices[p.Count]
				opt.button.BackgroundColor3 = selected == p and Color3.fromRGB(165,43,117) or Color3.fromRGB(67,35,79)
				opt.price.Text = price and (formatMoney(price) .. " R$") or "Unavailable"
				local base = prices[1]
				local discount = base and base > 0 and price and math.floor(100*(1-price/(base*p.Count))+.5)
				opt.badge.Text = discount and discount>0 and (discount.."% OFF!") or (p.Count==1 and "SINGLE" or "BUNDLE")
			end
		end
		local function close()
			selected, quote = nil,nil
			revision += 1
			detail.Visible = false
			card.Size = UDim2.new(1,-8,0,202)
			paint()
		end
		local function percent(chance)
			-- Below 0.1%: "1 in 2,500" (a percentage needs too many decimals to read)
			if chance>0 and chance<.001 then
				local count=tostring(math.floor(1/chance+.5)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
				return "1 in "..count
			end
			return string.format("%.2f",chance*100):gsub("0+$",""):gsub("%.$","").."%"
		end
		local function comparison(a,b)
			if a > 0 and b > 0 and math.min(a,b) < .0001 then
				local function oneIn(p) return "1 in "..formatMoney(math.floor(1/p + .5)) end
				return oneIn(a).." → "..oneIn(b)
			end
			return percent(a).." → "..percent(b)
		end
		local function drawOdds(data)
			local order={Common=1,Uncommon=2,Rare=3,Epic=4,Legendary=5,Mini=6,Secret=7,Mega=8,Ultra=9}
			table.sort(data.gems,function(a,b)
				if a.tier == b.tier then return a.chance > b.chance end
				return (order[a.tier] or 10)<(order[b.tier] or 10)
			end)
			for i,v in ipairs(data.gems) do
				local row=oddsRow(i)
				local color=Color3.fromHex(tint[v.tier] or "FFFFFF")
				local tag = v.tier or "Other"
				if tag=="Mini" or tag=="Mega" or tag=="Ultra" then tag=tag.." Secret" end
				row.tier.Text=tag:upper()
				row.tier.TextColor3=color
				row.name.Text=v.name
				row.chance.Text=percent(v.chance)
				if v.normalChance then
					local f=row.frame
					f.Position=UDim2.new(.508,0,0,99+(i-9)*38)
					f.Size=UDim2.new(.475,0,0,35)
					row.name.Size=UDim2.new(.49,0,0,18)
					row.tier.Size=UDim2.new(.27,0,0,18)
					row.chance.Size=UDim2.new(.19,0,0,35)
					row.chance.TextColor3=GOLD
					if not row.compare then
						row.boost=textAt(f,"",.02,17,.27,17,12,GOLD)
						row.boost.TextXAlignment=Enum.TextXAlignment.Left
						row.compare=textAt(f,"",.3,17,.49,17,12,Color3.fromRGB(228,215,236))
						row.compare.TextXAlignment=Enum.TextXAlignment.Left
						row.compare.Font=Enum.Font.GothamMedium
					end
					row.boost.Text=Store.Mythic.SecretMult.."× ROLL"
					row.compare.Text=comparison(v.normalChance,v.chance)
				end
				row.frame.BackgroundColor3=Color3.fromRGB(38,25,48):Lerp(color,.11)
				row.frame.Visible=true
			end
			local parts={}
			for _,v in ipairs(data.mutations) do table.insert(parts,v.name.."  "..percent(v.chance)) end
			mutations.Text="Independent mutation rolls    •    "..table.concat(parts,"     /     ")
		end
		local function check(p, purchase)
			revision += 1
			local token = revision
			selected = p
			paint()
			buy.Visible = false
			detail.Visible = true
			card.Size = UDim2.new(1,-8,0,468)
			if not purchase then
				list.CanvasPosition = Vector2.new(0,card.AbsolutePosition.Y-list.StarterPack.AbsolutePosition.Y)
			end
			title.Text = "Checking odds..."
			for _,row in ipairs(rows) do row.frame.Visible=false end
			mutations.Text=""
			local ok, data = pcall(function() return shopFunction:InvokeServer("MythicOdds") end)
			if revision ~= token then return end
			if not ok or not data or not data.ok then
				title.Text = ok and data and data.msg or "Odds unavailable. Try again."
				return
			end
			local changed = quote and (quote.indexBonus~=data.indexBonus or quote.luck ~= data.luck or quote.mult ~= data.mult or quote.bonus ~= data.bonus)
			quote = data
			title.Text = (changed and "Updated odds" or "Odds") .. "  •  "..data.luck.."× luck"..(data.indexBonus>1 and "  •  1.1× Epic+" or "").."  •  +"..formatMoney(data.bonus * p.Count).." Gems total"
			drawOdds(data)
			buy.Text = "Buy ×"..p.Count.."  ·  "..formatMoney(prices[p.Count]).." R$"
			buy.Visible = true
			if purchase and not changed then promptProduct(p.ProductId) end
		end
		for i,p in ipairs(packs) do
			local b = buyButton(row,"",Color3.fromRGB(67,35,79))
			b.Name = p.Key
			b.LayoutOrder = i
			stroke(b,p.Count==10 and GOLD or pink,2)
			local badge = textAt(b,"",.05,6,.9,22,14,p.Count==1 and pink or GOLD)
			textAt(b,"×"..p.Count,.05,28,.9,36,29)
			local price = textAt(b,"Loading...",.05,67,.90,30,19,Color3.fromRGB(115,255,194))
			options[p] = {button=b,badge=badge,price=price}
			b.Activated:Connect(function()
				if selected == p then close() return end
				if prices[p.Count] then quote=nil check(p,false) end
			end)
		end
		for _,p in ipairs(packs) do
			task.spawn(function()
				local ok,info = pcall(function() return MarketplaceService:GetProductInfoAsync(p.ProductId,Enum.InfoType.Product) end)
				if ok and info and info.IsForSale and info.PriceInRobux then prices[p.Count] = info.PriceInRobux end
				paint()
			end)
		end
		buy.Activated:Connect(function()
			if selected and quote and buy.Visible then check(selected,true) end
		end)
		panel:GetPropertyChangedSignal("Visible"):Connect(close)
		storePage:GetPropertyChangedSignal("Visible"):Connect(close)
	end

	-- TABS ----------------------------------------------------------------
	local tabRow = Instance.new("ScrollingFrame")
	tabRow.ScrollingDirection=Enum.ScrollingDirection.X
	tabRow.AutomaticCanvasSize=Enum.AutomaticSize.X
	tabRow.CanvasSize=UDim2.new()
	tabRow.ScrollBarThickness=2
	tabRow.BorderSizePixel=0
	tabRow.Name = "StoreNavigation"
	tabRow.Position = UDim2.fromOffset(15, 60)
	tabRow.BackgroundTransparency = 1
	tabRow.Size = UDim2.new(1, -30, 0, 40)
	tabRow.Parent = storePage
	local tl = Instance.new("UIListLayout")
	tl.FillDirection = Enum.FillDirection.Horizontal
	tl.SortOrder = Enum.SortOrder.LayoutOrder
	tl.Padding = UDim.new(0, 8)
	tl.Parent = tabRow

	local grid -- destination while building each section

	local function card(order, title, desc, drawIcon)
		local c = Instance.new("Frame")
		c.LayoutOrder = order
		c.BackgroundColor3 = CARD
		c.Parent = grid
		corner(c, 12)
		stroke(c, GOLD, 2)
		local room = drawIcon and 92 or 24
		if drawIcon then
			local holder = Instance.new("Frame")
			holder.BackgroundTransparency = 1
			holder.Position = UDim2.new(1, -74, 0, 8)
			holder.Size = UDim2.fromOffset(64, 64)
			holder.Parent = c
			drawIcon(holder)
		end
		local t = label(c, title, 20, GOLD, Enum.Font.GothamBlack)
		t.Position = UDim2.fromOffset(12, 8)
		t.Size = UDim2.new(1, -room, 0, 28)
		t.TextScaled = true -- long names shrink to fit next to the icon
		local fit = Instance.new("UITextSizeConstraint")
		fit.MaxTextSize = 20
		fit.Parent = t
		local d = label(c, desc, 14, Color3.new(1, 1, 1))
		d.Position = UDim2.fromOffset(12, 40)
		d.Size = UDim2.new(1, -room, 0, 80)
		d.TextScaled=true
		local descLimit=Instance.new("UITextSizeConstraint")
		descLimit.MaxTextSize=14
		descLimit.Parent=d
		d.TextYAlignment = Enum.TextYAlignment.Top
		local b = buyButton(c, "Buy")
		b.Position = UDim2.new(0, 12, 1, -52)
		b.Size = UDim2.new(1, -24, 0, 40)
		return c, b
	end

	-- Pick who gets a gift (players in this server)
	local function showGiftPicker(pass)
		local existing = gui:FindFirstChild("GiftPicker")
		if existing then existing:Destroy() end

		local picker = Instance.new("Frame")
		picker.Name = "GiftPicker"
		picker.AnchorPoint = Vector2.new(0.5, 0.5)
		picker.Position = UDim2.fromScale(0.5, 0.5)
		picker.Size = UDim2.fromOffset(380, 400)
		picker.BackgroundColor3 = DARK
		picker.ZIndex = 20
		picker.Parent = gui
		corner(picker, 16)
		stroke(picker, GOLD, 3)

		local heading = Instance.new("TextLabel")
		heading.Position = UDim2.fromOffset(0, 10)
		heading.Size = UDim2.new(1, 0, 0, 36)
		heading.BackgroundTransparency = 1
		heading.Text = "Gift " .. pass.Name .. " to..."
		heading.TextColor3 = GOLD
		heading.Font = Enum.Font.GothamBlack
		heading.TextSize = 24
		heading.ZIndex = 21
		heading.Parent = picker

		local names = Instance.new("ScrollingFrame")
		names.Position = UDim2.fromOffset(16, 52)
		names.Size = UDim2.new(1, -32, 1, -150)
		names.BackgroundTransparency = 1
		names.BorderSizePixel = 0
		names.AutomaticCanvasSize = Enum.AutomaticSize.Y
		names.CanvasSize = UDim2.new()
		names.ScrollBarThickness = 4
		names.ZIndex = 21
		names.Parent = picker
		local namesLayout = Instance.new("UIListLayout")
		namesLayout.Padding = UDim.new(0, 6)
		namesLayout.Parent = names

		local status = Instance.new("TextLabel")
		status.Position = UDim2.new(0, 16, 1, -94)
		status.Size = UDim2.new(1, -32, 0, 30)
		status.BackgroundTransparency = 1
		status.Text = ""
		status.TextColor3 = Color3.fromRGB(200, 200, 200)
		status.Font = Enum.Font.GothamBold
		status.TextScaled = true
		status.ZIndex = 21
		status.Parent = picker

		local others = 0
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then
				others += 1
				local pick = Instance.new("TextButton")
				pick.Size = UDim2.new(1, 0, 0, 40)
				pick.BackgroundColor3 = Color3.fromRGB(45, 42, 55)
				pick.Text = other.DisplayName .. " (@" .. other.Name .. ")"
				pick.TextColor3 = Color3.new(1, 1, 1)
				pick.Font = Enum.Font.GothamBold
				pick.TextSize = 17
				pick.ZIndex = 22
				pick.Parent = names
				corner(pick, 8)
				pick.MouseButton1Click:Connect(function()
					local ok, result = pcall(function()
						return shopFunction:InvokeServer("Gift", pass.Key, other.UserId)
					end)
					status.Text = (ok and result and result.msg) or "Something went wrong"
					status.TextColor3 = (ok and result and result.ok) and Color3.fromRGB(150, 230, 150) or Color3.fromRGB(255, 120, 120)
				end)
			end
		end
		if others == 0 then
			status.Text = "Nobody else is in this server right now"
		end

		local close = Instance.new("TextButton")
		close.AnchorPoint = Vector2.new(0.5, 1)
		close.Position = UDim2.new(0.5, 0, 1, -14)
		close.Size = UDim2.fromOffset(160, 40)
		close.BackgroundColor3 = Color3.fromRGB(70, 68, 80)
		close.Text = "Close"
		close.TextColor3 = Color3.new(1, 1, 1)
		close.Font = Enum.Font.GothamBlack
		close.TextSize = 18
		close.ZIndex = 22
		close.Parent = picker
		corner(close, 8)
		close.MouseButton1Click:Connect(function()
			picker:Destroy()
		end)
	end

	local function fillPasses()
		local n = 0
		for order, pass in ipairs(storeCatalog.Passes) do
			if pass.Id ~= 0 then
				n += 1
				local c, buy = card(order, pass.Name, pass.Desc, function(h) productIcon(h, pass.Id, Enum.InfoType.GamePass) end)
				if pass.Giftable then
					buy.Size = UDim2.new(0.6, -18, 0, 40)
					local gift = buyButton(c, "Gift", Color3.fromRGB(200, 70, 160))
					gift.Position = UDim2.new(0.6, 6, 1, -52)
					gift.Size = UDim2.new(0.4, -18, 0, 40)
					gift.MouseButton1Click:Connect(function() showGiftPicker(pass) end)
				end
				local function markOwned()
					buy.Text = "Owned"
					buy.BackgroundColor3 = Color3.fromRGB(80, 80, 90)
					buy.AutoButtonColor = false
				end
				task.spawn(function()
					local ok, info = pcall(function() return MarketplaceService:GetProductInfo(pass.Id, Enum.InfoType.GamePass) end)
					if ok and info and info.PriceInRobux and buy.Text == "Buy" then buy.Text = "Buy (" .. info.PriceInRobux .. " R$)" end
					local owned, has = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.Id) end)
					if owned and has then markOwned() end
				end)
				buy.MouseButton1Click:Connect(function()
					if buy.Text ~= "Owned" then MarketplaceService:PromptGamePassPurchase(player, pass.Id) end
				end)
				MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(who, passId, purchased)
					if who == player and passId == pass.Id and purchased then markOwned() end
				end)
			end
		end
		return n
	end
	local function fillCash()
		local n = 0
		for order, c in ipairs(Store.Cash) do
			if c.ProductId ~= 0 then
				n += 1
				local hours = c.IncomeMinutes >= 60 and (c.IncomeMinutes / 60 .. " hour" .. (c.IncomeMinutes > 60 and "s" or "")) or (c.IncomeMinutes .. " minutes")
				local _, buy = card(order, c.Name, "Cash worth " .. hours .. " of your income\n(at least $" .. formatMoney(c.Min) .. ")", function(h) cashIcon(h, order) end)
				showPrice(buy, "Buy ", c.ProductId, c.Price)
				buy.MouseButton1Click:Connect(function() promptProduct(c.ProductId) end)
			end
		end
		return n
	end
	local function fillGems()
		local count=0
		for order,pack in ipairs(Store.Gems) do
			if pack.ProductId<=0 then continue end
			count+=1
			local accent=Color3.fromHex("62EBFF")
			local c,buy=card(order,formatMoney(pack.Amount).." Gems",pack.Name,function(holder)
				local icon=Instance.new("ImageLabel")
				icon.Name="Crystals"
				icon.BackgroundTransparency=1
				icon.Size=UDim2.fromScale(1,1)
				icon.Parent=holder
				-- Keep the pack sizes distinct while a thumbnail is unavailable or loading.
				local fallback=Instance.new("Frame")
				fallback.Name="CrystalPile"
				fallback.BackgroundTransparency=1
				fallback.Size=UDim2.fromScale(1,1)
				fallback.Parent=holder
				local piles={
					{{32,32,31}},
					{{20,36,22},{43,25,23}},
					{{15,32,16},{49,32,16},{32,31,26}},
					{{14,30,16},{50,30,16},{32,18,18},{32,42,21}},
					{{12,35,14},{52,35,14},{23,22,18},{41,22,18},{32,40,22}},
				}
				for k,pos in ipairs(piles[order] or piles[1]) do
					local gem=Instance.new("Frame")
					gem.AnchorPoint=Vector2.new(.5,.5)
					gem.Position=UDim2.fromScale(pos[1]/64,pos[2]/64)
					gem.Size=UDim2.fromScale(pos[3]/64,pos[3]/64)
					gem.Rotation=45
					gem.ZIndex=k
					gem.BackgroundColor3=Color3.new(1,1,1)
					gem.Parent=fallback
					corner(gem,3)
					stroke(gem,Color3.fromHex("102456"),1.5)
					local facets=Instance.new("UIGradient")
					facets.Color=ColorSequence.new({
						ColorSequenceKeypoint.new(0,Color3.fromHex("EDFFFF")),
						ColorSequenceKeypoint.new(.48,accent),
						ColorSequenceKeypoint.new(.5,Color3.fromHex("159BFF")),
						ColorSequenceKeypoint.new(1,Color3.fromHex("3544D4")),
					})
					facets.Parent=gem
				end
				if pack.IconId and pack.IconId>0 then
					icon:GetPropertyChangedSignal("IsLoaded"):Connect(function() fallback.Visible=not icon.IsLoaded end)
					icon.Image="rbxassetid://"..tostring(pack.IconId)
					fallback.Visible=not icon.IsLoaded
				end
			end)
			c.Name=pack.Key
			c.BackgroundColor3=Color3.fromHex("142C49")
			c:FindFirstChildOfClass("UIStroke").Color=accent
			local title=c:FindFirstChildOfClass("TextLabel")
			title.TextColor3=accent
			buy.Active=false
			buy.AutoButtonColor=false
			buy.Text="Checking price..."
			buy.BackgroundColor3=TAB_OFF
			task.spawn(function()
				local ok,info=pcall(function()
					return MarketplaceService:GetProductInfo(pack.ProductId,Enum.InfoType.Product)
				end)
				if not buy.Parent then return end
				if not ok or not info or not info.IsForSale or not info.PriceInRobux then
					buy.Text="Unavailable"
					return
				end
				if order==#Store.Gems then
					local badge=label(c,"BEST VALUE",12,DARK,Enum.Font.GothamBlack)
					badge.BackgroundTransparency=0
					badge.BackgroundColor3=GOLD
					badge.TextXAlignment=Enum.TextXAlignment.Center
					badge.Size=UDim2.fromOffset(104,23)
					badge.Position=UDim2.fromOffset(12,86)
					corner(badge,7)
				end
				buy.Text="Buy "..formatMoney(info.PriceInRobux).." R$"
				buy.BackgroundColor3=GREEN
				buy.Active=true
				buy.AutoButtonColor=true
				buy.Activated:Connect(function() promptProduct(pack.ProductId) end)
			end)
		end
		return count
	end
	local function fillPotions()
		local n = 0
		for order, p in ipairs(Store.Potions) do
			if p.ProductId ~= 0 then
				n += 1
				local _, buy = card(order, p.Name, p.Desc .. " for " .. p.Minutes .. " min.\nStacks with Cash Shop potions", function(h) productIcon(h, p.ProductId, Enum.InfoType.Product) end)
				showPrice(buy, "Buy ", p.ProductId, p.Price)
				buy.MouseButton1Click:Connect(function() promptProduct(p.ProductId) end)
			end
		end
		return n
	end

	local function fillDonations()
		local tiers = storeCatalog.Donations or {}
		for order, tier in ipairs(tiers) do
			local _, buy = card(order, "R$ " .. formatMoney(tier.Price), "Support Steal a Gem!\nCounts toward Top Donators.\nNo gameplay perks.")
			buy.Text = "Checking price..."
			buy.Active = false
			buy.AutoButtonColor = false
			task.spawn(function()
				local ok, info = pcall(function()
					return MarketplaceService:GetProductInfoAsync(tier.ProductId, Enum.InfoType.Product)
				end)
				if not buy.Parent then return end
				if not ok or not info or not info.IsForSale or info.PriceInRobux ~= tier.Price then
					buy.Text = "Unavailable"
					buy.BackgroundColor3 = TAB_OFF
					return
				end
				buy.Text = "Donate " .. formatMoney(info.PriceInRobux) .. " R$"
				buy.Active = true
				buy.AutoButtonColor = true
				buy.Activated:Connect(function() promptProduct(tier.ProductId) end)
			end)
		end
		return #tiers
	end
	local sections = {{"Starter"}, {"Gamepasses", fillPasses}, {"Money", fillCash}, {"Potions", fillPotions}, {"Donate", fillDonations}}
	if Store.Gems[1] and Store.Gems[1].ProductId>0 then
		table.insert(sections,4,{"Gems",fillGems})
	end
	local first = list.StarterPack
	local nav = {}
	local function offset(section)
		return section.anchor.AbsolutePosition.Y - first.AbsolutePosition.Y
	end
	local function highlight()
		local y = list.CanvasPosition.Y
		local last = list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y
		local active = 1
		for i, section in ipairs(sections) do
			if y + 3 >= offset(section) then active = i end
		end
		if last > 0 and y >= last - 2 then active = #sections end
		for i, b in ipairs(nav) do
			M.select(b,i==active,true)
		end
	end
	for i, section in ipairs(sections) do
		local name, fill = section[1], section[2]
		section.anchor = first
		if fill then
			local heading = label(list, string.upper(name), 22, GOLD, Enum.Font.GothamBlack, 34)
			heading.Name = name .. "Heading"
			heading.LayoutOrder = i * 2
			section.anchor = heading
			grid = Instance.new("Frame")
			grid.Name = name .. "Grid"
			grid.LayoutOrder = i * 2 + 1
			grid.BackgroundTransparency = 1
			grid.Size = UDim2.new(1, -10, 0, 0)
			grid.AutomaticSize = Enum.AutomaticSize.Y
			grid.Parent = list
			local gl = Instance.new("UIGridLayout")
			gl.CellSize = UDim2.fromOffset(250, 180)
			gl.CellPadding = UDim2.fromOffset(12, 12)
			gl.SortOrder = Enum.SortOrder.LayoutOrder
			gl.Parent = grid
			fill()
		end
		local b = Instance.new("TextButton")
		b.Name = "Tab" .. name
		b.LayoutOrder = i
		b.Size = UDim2.new(1/#sections, -7, 0, 38)
		Instance.new("UISizeConstraint",b).MinSize=Vector2.new(96,38)
		b.Text = name
		b.Font = Enum.Font.GothamBlack
		b.TextScaled = true
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 17
		limit.Parent = b
		b.Parent = tabRow
		M.menuButton(b,name,true)
		nav[i] = b
		b.Activated:Connect(function()
			local last = math.max(0, list.AbsoluteCanvasSize.Y - list.AbsoluteWindowSize.Y)
			local y=offset(section)
			if fill and list.AbsoluteWindowSize.Y<230 then y+=section.anchor.AbsoluteSize.Y+8 end
			list.CanvasPosition = Vector2.new(0, math.clamp(y, 0, last))
			highlight()
		end)
	end
	list:GetPropertyChangedSignal("CanvasPosition"):Connect(highlight)
	list:GetPropertyChangedSignal("AbsoluteCanvasSize"):Connect(highlight)
	local function reset()
		if panel.Visible and storePage.Visible then
			list.CanvasPosition = Vector2.zero
			highlight()
		end
	end
	storePage:GetPropertyChangedSignal("Visible"):Connect(reset)
	panel:GetPropertyChangedSignal("Visible"):Connect(reset)
	highlight()
end

------------------------------------------------------------------
-- PRESTIGE tab: shows your level and what the next prestige costs and gives
------------------------------------------------------------------
do
	local show,button,note,isReady=require(script:WaitForChild("PrestigeView"))(rebirthPage,shopFunction,formatMoney,M)
	local confirmUntil=0
	local submitting=false

	local function refreshInfo()
		local ok, result = pcall(function()
			return shopFunction:InvokeServer("PrestigeInfo")
		end)
		if ok and result and result.ok and confirmUntil==0 and not submitting then
			show(result.info)
		end
	end

	button.MouseButton1Click:Connect(function()
		if submitting then return end
		if not isReady() then
			note.Text="Collect the required cash and gems to prestige."
			note.TextColor3=Color3.fromHex("FF8895")
			refreshInfo()
			return
		end
		-- Ask twice so nobody prestiges by accident
		if os.clock() > confirmUntil then
			confirmUntil = os.clock() + 4
			button.Text="CONFIRM PRESTIGE"
			note.Text = "Click again within 4 seconds to confirm the resets above."
			local deadline=confirmUntil
			task.delay(4,function() if confirmUntil==deadline then confirmUntil=0 note.Text="" refreshInfo() end end)
			note.TextColor3 = Color3.fromRGB(255, 200, 120)
			return
		end
		confirmUntil = 0
		local ok, result = pcall(function()
			submitting=true
			return shopFunction:InvokeServer("Prestige")
		end)
		submitting=false
		if ok and result then
			note.Text = result.msg or ""
			note.TextColor3 = result.ok and Color3.fromRGB(150, 230, 150) or Color3.fromRGB(255, 120, 120)
			if result.info then show(result.info) else refreshInfo() end
		else
			refreshInfo()
			note.Text = "Something went wrong, try again"
		end
	end)

	tabButtons["Prestige"].MouseButton1Click:Connect(function()
		note.Text = ""
		refreshInfo()
	end)
	-- The purple Prestige button opens this page directly (the tab is hidden), so refresh whenever
	-- the page opens, and every 2s while it's open (placing/picking up gems updates the ticks)
	local prestigePage = pages.Prestige
	local function isOpen() return prestigePage.Visible and panel.Visible end
	local function onOpen()
		confirmUntil=0
		if isOpen() then
			note.Text = ""
			task.spawn(refreshInfo)
		end
	end
	prestigePage:GetPropertyChangedSignal("Visible"):Connect(onOpen)
	panel:GetPropertyChangedSignal("Visible"):Connect(onOpen)
	task.spawn(function()
		while true do
			task.wait(2)
			if isOpen() and not submitting and os.clock() > confirmUntil then refreshInfo() end
		end
	end)
	task.spawn(refreshInfo)
end

------------------------------------------------------------------
-- QUESTS tab: daily and weekly quests share a card layout
------------------------------------------------------------------
do
	local questPage = makePage("Quests", 5)

	local weekly = false
	local buttons = {}
	for i, title in ipairs({"Daily", "Weekly"}) do
		local button = Instance.new("TextButton")
		button.Name = title
		button.Text = title
		button.Font = Enum.Font.GothamBlack
		button.TextSize = 19
		button.Size = UDim2.fromOffset(138, 36)
		button.Position = UDim2.new(0.5, i == 1 and -142 or 4, 0, 62)
		button.Parent = questPage
		corner(button, 10)
		buttons[i] = button
	end

	local streakLabel = Instance.new("TextLabel")
	streakLabel.Position = UDim2.fromOffset(0, 102)
	streakLabel.Size = UDim2.new(1, 0, 0, 26)
	streakLabel.BackgroundTransparency = 1
	streakLabel.Text = ""
	streakLabel.TextColor3 = Color3.fromRGB(200, 200, 200)
	streakLabel.Font = Enum.Font.GothamBold
	streakLabel.TextSize = 17
	streakLabel.Parent = questPage
	local heading=Instance.new("TextLabel")
	heading.Text="QUESTS" heading.Font=Enum.Font.GothamBlack heading.BackgroundTransparency=1
	local top=M.banner(questPage,heading,streakLabel,Color3.fromHex("9072EA"))
	heading.Size=UDim2.new(.23,-65,1,0)
	streakLabel.Position=UDim2.fromScale(.54,0) streakLabel.Size=UDim2.new(.46,-16,1,0)
	for i,b in ipairs(buttons) do
		b.Parent=top b.Position=UDim2.new(.23+(i-1)*.15,0,.5,-18) b.Size=UDim2.new(.15,-7,0,36) M.fit(b,17)
	end

	local list = Instance.new("ScrollingFrame")
	list.CanvasSize = UDim2.new() list.AutomaticCanvasSize=Enum.AutomaticSize.Y
	list.BorderSizePixel = 0
	list.ScrollBarThickness = 4
	list.ScrollBarImageColor3 = GOLD
	list.AnchorPoint = Vector2.new(0.5, 0)
	list.Position = UDim2.new(0.5, 0, 0, 140)
	list.Size = UDim2.new(0.8, 0, 1, -152)
	list.BackgroundTransparency = 1
	list.Parent = questPage
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 12)
	layout.Parent = list

	local result
	local function updateTime()
		if not result then return end
		local reset = weekly and result.weeklyReset or result.dailyReset
		if not reset then return end
		local secs = math.max(0, math.ceil(reset - workspace:GetServerTimeNow()))
		local days = math.floor(secs / 86400)
		local timeText = string.format("%02d:%02d:%02d", math.floor(secs / 3600) % 24, math.floor(secs / 60) % 60, secs % 60)
		streakLabel.Text = "Login streak: day " .. result.streak .. "   |   Resets in " .. (days > 0 and days .. "d " or "") .. timeText
	end

	local function render()
		for i, button in ipairs(buttons) do
			local selected = (i == 2) == weekly
			button.BackgroundColor3 = selected and GOLD or TAB_OFF
			button.TextColor3 = selected and DARK or Color3.new(1, 1, 1)
		end
		if not result then return end
		updateTime()
		for _, child in ipairs(list:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end
		for index, q in ipairs(weekly and result.weekly or result.quests) do
			local card = Instance.new("Frame")
			card.Size = UDim2.new(1, -8, 0, 94)
			card.BackgroundColor3 = q.Done and Color3.fromRGB(30, 60, 35) or Color3.fromRGB(35, 32, 42)
			card.Parent = list
			corner(card, 10)

			local text = Instance.new("TextLabel")
			M.card(card,q.Done and Color3.fromHex("39C995") or Color3.fromHex("9A6AE1"))
			local number=M.box(card,"Order",0,0,0,0,q.Done and Color3.fromHex("22644F") or Color3.fromHex("573A89"))
			number.Position=UDim2.fromOffset(16,12) number.Size=UDim2.fromOffset(40,38)
			M.text(number,q.Done and "✓" or string.format("%02d",index),0,0,1,1,17,M.white,Enum.TextXAlignment.Center)
			text.Position = UDim2.fromOffset(70, 16)
			text.Size = UDim2.new(1, -225, 0, 30)
			text.BackgroundTransparency = 1
			text.Text = q.Text
			text.TextColor3 = Color3.new(1, 1, 1)
			text.Font = Enum.Font.GothamBold
			text.TextScaled = true
			text.TextXAlignment = Enum.TextXAlignment.Left
			text.Parent = card
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 20
			limit.Parent = text

			local reward = Instance.new("TextLabel")
			reward.AnchorPoint = Vector2.new(1, 0)
			reward.Position = UDim2.new(1, -16, 0, 8)
			reward.Size = UDim2.fromOffset(130, 30)
			reward.BackgroundTransparency = 1
			reward.Position=UDim2.new(1,-16,0,16) M.fit(reward,18)
			reward.Text = q.Done and "DONE!" or ("+" .. q.Reward .. " Gems")
			reward.TextColor3 = q.Done and Color3.fromRGB(150, 235, 150) or Color3.fromRGB(90, 180, 255)
			reward.Font = Enum.Font.GothamBlack
			reward.TextSize = 20
			reward.TextXAlignment = Enum.TextXAlignment.Right
			reward.Parent = card

			local barBack = Instance.new("Frame")
			barBack.Position = UDim2.new(0, 16, 1, -30)
			barBack.Size = UDim2.new(1, -32, 0, 16)
			barBack.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
			barBack.Parent = card
			corner(barBack, 8)
			local bar = Instance.new("Frame")
			bar.Size = UDim2.fromScale(math.clamp(q.Progress / q.Goal, 0, 1), 1)
			bar.BackgroundColor3 = q.Done and Color3.fromRGB(80, 200, 100) or GOLD
			bar.Parent = barBack
			corner(bar, 8)
			local count = Instance.new("TextLabel")
			count.Size = UDim2.fromScale(1, 1)
			count.BackgroundTransparency = 1
			M.bar(bar,q.Done) count.TextStrokeTransparency=.45
			count.Text = formatMoney(q.Progress) .. " / " .. formatMoney(q.Goal)
			count.TextColor3 = Color3.new(1, 1, 1)
			count.Font = Enum.Font.GothamBold
			count.TextSize = 13
			count.ZIndex = 3
			count.Parent = barBack
		end
	end

	local loading = false
	local nextFetch = 0
	local function refreshQuests()
		if loading or not (questPage.Visible and panel.Visible) then return end
		loading = true
		local ok, data = pcall(function() return shopFunction:InvokeServer("Quests") end)
		loading = false
		nextFetch = os.clock() + 5
		if ok and data and data.ok and data.weekly then
			result = data
			render()
			local reset = data.dailyReset
			if reset then
				nextFetch = os.clock() + math.clamp(reset - workspace:GetServerTimeNow() + 0.1, 1, 5)
			end
		elseif not result then
			streakLabel.Text = "Loading quests…"
		end
	end
	for i, button in ipairs(buttons) do
		button.Activated:Connect(function()
			weekly = i == 2
			list.CanvasPosition = Vector2.zero
			render()
		end)
	end
	render()
	questPage:GetPropertyChangedSignal("Visible"):Connect(refreshQuests)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshQuests)
	task.spawn(function()
		while questPage.Parent do
			task.wait(1)
			if questPage.Visible and panel.Visible then
				if os.clock() >= nextFetch then refreshQuests() end
				updateTime()
			end
		end
	end)
end

------------------------------------------------------------------
-- TITLES tab: unlock titles and pick one to show above your head
------------------------------------------------------------------
do
	local titlePage = makePage("Titles", 6)

	local header = Instance.new("TextLabel")
	header.Position = UDim2.fromOffset(0, 62)
	header.Size = UDim2.new(1, 0, 0, 40)
	header.BackgroundTransparency = 1
	header.Text = "TITLES"
	header.TextColor3 = GOLD
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 30
	header.Parent = titlePage

	local info = Instance.new("TextLabel")
	info.Position = UDim2.fromOffset(0, 102)
	info.Size = UDim2.new(1, 0, 0, 26)
	info.BackgroundTransparency = 1
	info.Text = ""
	info.TextColor3 = Color3.fromRGB(200, 200, 200)
	info.Font = Enum.Font.GothamBold
	info.TextSize = 17
	info.Parent = titlePage
	M.banner(titlePage,header,info,Color3.fromHex("AA64FA"))
	local filters=Instance.new("Frame")
	filters.Name="TitleFilters"
	filters.BackgroundTransparency=1
	filters.Position=UDim2.fromOffset(16,134)
	filters.Size=UDim2.new(1,-26,0,34)
	filters.Parent=titlePage

	local grid = Instance.new("ScrollingFrame")
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0, 178)
	grid.Size = UDim2.new(1,-32,1,-190)
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 5
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = titlePage
	local layout = Instance.new("UIGridLayout")
	layout.CellPadding = UDim2.fromOffset(10,10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid
	local function resizeTitles()
		local columns=math.clamp(math.floor(grid.AbsoluteSize.X/224),1,3)
		layout.CellSize=UDim2.new(1/columns,-10,0,128)
	end
	grid:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeTitles)
	resizeTitles()

	local function seq(...)
		local colors = { ... }
		local points = {}
		for i, c in ipairs(colors) do
			table.insert(points, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), c))
		end
		return ColorSequence.new(points)
	end
	local LOOKS = {
		Gold = seq(Color3.fromRGB(200, 140, 20), Color3.fromRGB(255, 240, 150), Color3.fromRGB(200, 140, 20)),
		Money = seq(Color3.fromRGB(60, 200, 90), Color3.fromRGB(255, 220, 80), Color3.fromRGB(60, 200, 90)),
		Blood = seq(Color3.fromRGB(60, 0, 0), Color3.fromRGB(230, 20, 20), Color3.fromRGB(60, 0, 0)),
		Storm = seq(Color3.fromRGB(25, 25, 30), Color3.fromRGB(110, 115, 140), Color3.fromRGB(25, 25, 30)),
		Rainbow = seq(Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 220, 60), Color3.fromRGB(70, 230, 110), Color3.fromRGB(70, 160, 255), Color3.fromRGB(200, 90, 255)),
		Snow = seq(Color3.fromRGB(140, 200, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(140, 200, 255)),
		Diamond = seq(Color3.fromRGB(150, 230, 255), Color3.fromRGB(255, 255, 255), Color3.fromRGB(190, 160, 255)),
		Royal = seq(Color3.fromRGB(150, 60, 230), Color3.fromRGB(255, 210, 80), Color3.fromRGB(150, 60, 230)),
		Ninja = seq(Color3.fromRGB(60, 60, 70), Color3.fromRGB(210, 30, 40), Color3.fromRGB(60, 60, 70)),
		Mint = seq(Color3.fromRGB(90, 210, 140), Color3.fromRGB(190, 255, 215), Color3.fromRGB(90, 210, 140)),
		Goat = seq(Color3.fromRGB(255, 60, 200), Color3.fromRGB(130, 80, 255), Color3.fromRGB(60, 225, 255), Color3.fromRGB(130, 80, 255), Color3.fromRGB(255, 60, 200)),
		HighNoon = seq(Color3.fromRGB(190, 70, 10), Color3.fromRGB(255, 170, 40), Color3.fromRGB(255, 250, 220), Color3.fromRGB(255, 170, 40), Color3.fromRGB(190, 70, 10)),
		Zombie = seq(Color3.fromRGB(60, 110, 40), Color3.fromRGB(150, 235, 100), Color3.fromRGB(40, 60, 30), Color3.fromRGB(150, 235, 100), Color3.fromRGB(60, 110, 40)),
		Friendly = seq(Color3.fromRGB(255, 175, 110), Color3.fromRGB(255, 120, 180), Color3.fromRGB(255, 175, 110)),
		Boss = seq(Color3.fromRGB(30, 25, 20), Color3.fromRGB(255, 200, 50), Color3.fromRGB(200, 20, 30), Color3.fromRGB(255, 200, 50), Color3.fromRGB(30, 25, 20)),
		Grind = seq(Color3.fromRGB(70, 190, 0), Color3.fromRGB(170, 255, 30), Color3.fromRGB(245, 255, 200), Color3.fromRGB(170, 255, 30), Color3.fromRGB(70, 190, 0)),
	}
	local function short(n)
		for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if n >= s[1] then
				return "$" .. (string.format("%.1f", n / s[1]):gsub("%.0$", "")) .. s[2]
			end
		end
		return "$" .. n
	end

	local refreshTitles
	local function equip(id)
		pcall(function()
			shopFunction:InvokeServer("EquipTitle", id)
		end)
		refreshTitles()
	end

	local selected,buttons,cache="All",{},nil
	local function drawTitles(result)
		for key,b in pairs(buttons) do
			b.BackgroundColor3=selected==key and GOLD or Color3.fromHex("372E48")
			b.TextColor3=selected==key and DARK or Color3.fromHex("F3ECFF")
		end
		if not result then return end
		for _, child in ipairs(grid:GetChildren()) do
			if child:IsA("GuiObject") then child:Destroy() end
		end
		local hours = math.floor((result.playtime or 0) / 3600)
		local minutes = math.floor((result.playtime or 0) % 3600 / 60)
		local shown,owned={},0
		for _,t in ipairs(result.titles) do
			if t.Owned then owned+=1 end
			if selected=="All" or (selected=="Owned" and t.Owned) or (selected=="Locked" and not t.Owned)
				or (selected=="Events" and t.Event) or (selected=="Shop" and t.Price) then
				table.insert(shown,t)
			end
		end
		table.sort(shown,function(a,b)
			local function rank(t) return t.Id==result.equipped and 0 or t.Owned and 1 or 2 end
			if rank(a)~=rank(b) then return rank(a)<rank(b) end
			if a.Price and b.Price and selected=="Shop" then return a.Price<b.Price end
			return a.Text<b.Text
		end)
		info.Text=owned.."/"..#result.titles.." owned   •   "..hours.."h "..minutes.."m played"
		if #shown==0 then
			local empty=Instance.new("TextButton")
			empty.BackgroundColor3=Color3.fromHex("30263D")
			empty.TextColor3=GOLD
			empty.Text="No matches. Show all"
			empty.Font=Enum.Font.GothamBold
			M.fit(empty,16)
			corner(empty,10)
			empty.Parent=grid
			empty.Activated:Connect(function() selected="All" drawTitles(cache) end)
		end
		for i, t in ipairs(shown) do
			local equipped = result.equipped == t.Id
			local card = Instance.new("Frame")
			card.Name=t.Id
			card.LayoutOrder = i
			card.BackgroundColor3 = equipped and Color3.fromRGB(50, 45, 25) or Color3.fromRGB(35, 32, 42)
			card.Parent = grid
			corner(card, 10)
			if equipped then
				local outline = Instance.new("UIStroke")
				outline.Color = GOLD
				outline.Thickness = 2
				outline.Parent = card
			end

			local name = Instance.new("TextLabel")
			name.Position = UDim2.fromOffset(10, 6)
			name.Size = UDim2.new(1, -20, 0, 32)
			name.BackgroundTransparency = 1
			name.Text = t.Text
			name.Font = Enum.Font.GothamBlack
			name.TextScaled = true
			name.TextStrokeTransparency = 0.3
			name.Parent = card
			M.card(card,equipped and GOLD or t.Color and Color3.fromHex(t.Color) or Color3.fromHex("9E6CDE"))
			if t.Id=="Secret" or t.Id=="RareHunter" or t.Id=="ChristmasMiracle" then M.shine(card) end
			if t.Id=="Secret" then
				name.TextStrokeColor3=Color3.fromHex("D7C2FF") name.TextStrokeTransparency=.1
			end
			local look = LOOKS[t.Style]
			if look then
				name.TextColor3 = Color3.new(1, 1, 1)
				local gradient = Instance.new("UIGradient")
				gradient.Color = look
				gradient.Parent = name
			else
				name.TextColor3 = t.Color and Color3.fromHex(t.Color) or Color3.new(1, 1, 1)
			end
			if not t.Owned then
				name.TextTransparency = 0.22
			end

			local how = Instance.new("TextLabel")
			how.Position = UDim2.fromOffset(10, 40)
			how.Size = UDim2.new(1, -20, 0, 40)
			how.BackgroundTransparency = 1
			how.Text = t.How
			how.TextColor3 = Color3.fromRGB(175, 175, 185)
			how.Font = Enum.Font.Gotham
			how.TextScaled = true
			how.TextWrapped = true
			how.Parent = card
			local howLimit = Instance.new("UITextSizeConstraint")
			howLimit.MaxTextSize = 14
			howLimit.Parent = how

			local button = Instance.new("TextButton")
			button.AnchorPoint = Vector2.new(0.5, 1)
			button.Position = UDim2.new(0.5, 0, 1, -8)
			button.Size = UDim2.new(0.74, 0, 0, 34)
			M.fit(button,15)
			button.Font = Enum.Font.GothamBlack
			button.TextSize = 15
			button.Parent = card
			corner(button, 8)
			if equipped then
				button.Text = "UNEQUIP"
				button.BackgroundColor3 = Color3.fromRGB(90, 85, 100)
				button.TextColor3 = Color3.new(1, 1, 1)
				button.MouseButton1Click:Connect(function()
					equip("")
				end)
			elseif t.Owned then
				button.Text = "EQUIP"
				button.BackgroundColor3 = GOLD
				button.TextColor3 = DARK
				button.MouseButton1Click:Connect(function()
					equip(t.Id)
				end)
			elseif t.Price then
				button.Text = "BUY " .. short(t.Price)
				button.BackgroundColor3 = Color3.fromRGB(40, 170, 80)
				button.TextColor3 = Color3.new(1, 1, 1)
				button.MouseButton1Click:Connect(function()
					local ok, r = pcall(function()
						return shopFunction:InvokeServer("BuyTitle", t.Id)
					end)
					if ok and r and not r.ok and r.message then
						info.Text = r.message
					else
						refreshTitles()
					end
				end)
			else
				button.Text = "LOCKED"
				button.AutoButtonColor = false
				button.BackgroundColor3 = Color3.fromRGB(55, 52, 62)
				button.TextColor3 = Color3.fromRGB(140, 140, 150)
			end
		end
	end

	local choices={"All","Owned","Locked","Events","Shop"}
	for i,key in ipairs(choices) do
		local b=Instance.new("TextButton")
		b.Name=key
		b.Text=key
		b.Font=Enum.Font.GothamBold
		b.Position=UDim2.fromScale((i-1)/#choices,0)
		b.Size=UDim2.new(1/#choices,-6,1,0)
		b.Parent=filters
		corner(b,8)
		M.fit(b,15)
		buttons[key]=b
		b.Activated:Connect(function()
			selected=key
			grid.CanvasPosition=Vector2.zero
			drawTitles(cache)
		end)
	end
	drawTitles(nil)
	local version=0
	refreshTitles=function()
		version+=1
		local request=version
		local ok,result=pcall(function() return shopFunction:InvokeServer("Titles") end)
		if request~=version or not ok or not result or not result.ok then return end
		cache=result
		drawTitles(result)
	end

	-- reload when the tab is shown, when the Menu is reopened on it, and when a title unlocks
	local function refreshIfShown()
		if titlePage.Visible and panel.Visible then
			task.spawn(refreshTitles)
		end
	end
	titlePage:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
	shopEvent.OnClientEvent:Connect(function(kind, text)
		if kind == "Notify" and type(text) == "string" and text:find("title") then
			refreshIfShown()
		end
	end)
	game.Players.LocalPlayer:GetAttributeChangedSignal("Title"):Connect(refreshIfShown)
end

------------------------------------------------------------------
-- BACKPACK tab: gems you own that aren't on a stand. Place them or sell them.
------------------------------------------------------------------
do
	local bagPage = makePage("Backpack", 8)
	local chooser=Instance.new("Frame")
	chooser.Name="ChooseSlot"
	chooser.Position=UDim2.fromOffset(16,60)
	chooser.Size=UDim2.new(1,-32,1,-76)
	chooser.BackgroundColor3=Color3.fromHex("211E2B")
	chooser.ZIndex=10 chooser.Active=true chooser.Visible=false
	corner(chooser,12)
	chooser.Parent=bagPage
	local function arrange()
		local bar=player.PlayerGui:FindFirstChild("Hotbar")
		return bar and bar:FindFirstChild("ArrangeGem")
	end
	local function chooseSlot(g)
		local api=arrange()
		if not api or not g.Uid then toast("Gem tools are loading. Reopen the Backpack in a moment.") return end
		if player:GetAttribute("CrateCarryMode") then toast("Put down your crate first.") return end
		local items=api:Invoke()
		chooser:ClearAllChildren()
		corner(chooser,12)
		chooser.Visible=true
		local title=M.text(chooser,"CHOOSE A HOTBAR SLOT",.04,.03,.72,.10,24,GOLD)
		local label=(g.Mutation and g.Mutation.." " or "")..g.Name
		M.text(chooser,label.."    •    $"..formatMoney(g.Income).."/s",.04,.13,.92,.075,17,Color3.fromHex(g.Color):Lerp(M.white,.35))
		local function button(parent,key,caption,x,y,w,h,tint)
			local b=Instance.new("TextButton")
			b.Name=key b.Text=caption b.Position=UDim2.fromScale(x,y) b.Size=UDim2.fromScale(w,h)
			b.BackgroundColor3=tint b.Font=Enum.Font.GothamBlack b.TextColor3=M.white
			M.fit(b,16) corner(b,9) b.Parent=parent
			return b
		end
		local function selectItem(slot,expected)
			local ok,reason=api:Invoke(g.Uid,slot,expected)
			chooser.Visible=false
			if ok then panel.Visible=false else toast(reason) end
		end
		button(chooser,"Back","Back",.80,.045,.16,.085,Color3.fromHex("514962")).Activated:Connect(function() chooser.Visible=false end)
		for i,entry in ipairs(items) do
			local current=entry.uid==g.Uid
			local tint=current and "226352" or entry.uid and "39314F" or "2A2733"
			local b=button(chooser,"Slot"..i,"",.04+((i-1)%5)*.186,.235+math.floor((i-1)/5)*.293,.174,.27,Color3.fromHex(tint))
			b.AutoButtonColor=entry.uid~=nil
			local center=Enum.TextXAlignment.Center
			M.text(b,tostring(i%10),.045,.04,.16,.20,16,entry.uid and GOLD or M.muted,center)
			local vp=entry.frame and entry.frame:FindFirstChildOfClass("ViewportFrame")
			if vp then
				local copy=vp:Clone()
				copy.Position=UDim2.fromScale(.22,.035) copy.Size=UDim2.fromScale(.56,.51)
				copy.CurrentCamera=copy:FindFirstChildOfClass("Camera") copy.Parent=b
			end
			local name=M.text(b,entry.name,.04,.55,.92,.22,14,M.white,center)
			name.TextWrapped=true
			M.text(b,current and "HOLD" or entry.uid and "SWAP" or "GEAR",.05,.79,.9,.16,13,current and Color3.fromHex("90FFCB") or entry.uid and GOLD or M.muted,center)
			if entry.uid then b.Activated:Connect(function() selectItem(i,entry.uid) end) end
		end
		M.text(chooser,"Swapped gems stay in your Backpack.",.04,.85,.58,.095,15,M.muted)
		button(chooser,"Hold","Hold now",.67,.85,.29,.095,Color3.fromHex("397BCF")).Activated:Connect(function() selectItem() end)
		for _,object in chooser:GetDescendants() do
			if object:IsA("GuiObject") then
				object.ZIndex = object.Parent == chooser and 11 or 12
			end
		end
	end
	local function dismissPicker()
		chooser.Visible=false
		chooser:ClearAllChildren()
	end
	bagPage:GetPropertyChangedSignal("Visible"):Connect(dismissPicker)
	panel:GetPropertyChangedSignal("Visible"):Connect(dismissPicker)
	local header = Instance.new("TextLabel")
	header.Position = UDim2.fromOffset(0, 62)
	header.Size = UDim2.new(1, 0, 0, 40)
	header.BackgroundTransparency = 1
	header.Text = "BACKPACK"
	header.TextColor3 = GOLD
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 30
	header.Parent = bagPage
	local info = Instance.new("TextLabel")
	info.Position = UDim2.fromOffset(0, 102)
	info.Size = UDim2.new(1, 0, 0, 24)
	info.BackgroundTransparency = 1
	info.TextColor3 = Color3.fromRGB(200, 200, 200)
	info.Font = Enum.Font.GothamBold
	info.TextSize = 16
	info.Text = ""
	info.Parent = bagPage
	local bagHead=M.banner(bagPage,header,info,Color3.fromHex("509BFD"))
	info.Position=UDim2.fromScale(.36,0) info.Size=UDim2.new(.64,-162,1,0)
	local sellAll = Instance.new("TextButton")
	sellAll.AnchorPoint = Vector2.new(1, 0)
	sellAll.Position = UDim2.new(1, -30, 0, 66)
	sellAll.Size = UDim2.fromOffset(130, 32)
	sellAll.BackgroundColor3 = Color3.fromRGB(200, 70, 60)
	sellAll.Text = "Sell all"
	sellAll.TextColor3 = Color3.new(1, 1, 1)
	sellAll.Font = Enum.Font.GothamBlack
	sellAll.TextSize = 16
	sellAll.Parent = bagHead
	sellAll.Position=UDim2.new(1,-16,.5,-16)
	corner(sellAll, 8)

	local grid = Instance.new("ScrollingFrame")
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0, 170)
	grid.Size = UDim2.new(0.94, 0, 1, -182)
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 5
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = bagPage
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.235, 0, 0, 132)
	layout.CellPadding = UDim2.new(0.02, 0, 0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	local empty = Instance.new("TextLabel")
	empty.AnchorPoint = Vector2.new(0.5, 0.5)
	empty.Position = UDim2.fromScale(0.5, 0.5)
	empty.Size = UDim2.fromScale(0.8, 0.2)
	empty.BackgroundTransparency = 1
	empty.Text = "Your backpack is empty.\nGems go here when your stands are full, or use 'Pick up' (R) on a stand.\nGems here are also in your hotbar: hold one and press E on an empty stand."
	empty.TextColor3 = Color3.fromRGB(150, 150, 160)
	empty.Font = Enum.Font.GothamBold
	empty.TextSize = 18
	empty.TextWrapped = true
	empty.Visible = false
	empty.Parent = bagPage
	empty.Position=UDim2.new(.5,0,.5,74)
	empty.Size=UDim2.new(.78,0,.32,0)
	empty.BackgroundTransparency=0 empty.TextColor3=M.muted
	M.card(empty,Color3.fromHex("6B8CFF")) M.fit(empty,18)
	empty.Text="Your backpack is empty.\nPick up a gem from a stand with R. Extra gems arrive here when your stands fill up.\nHold a gem and press E at an empty stand to place it."

	local MUT_COLORS = { Festive="#4BFFA4", Golden = "#FFC83C", Shiny = "#F4FBFF", Bloody = "#E0202C", Frozen = "#9FDCFF", Lucky = "#72E872", Rainbow = "#FF78C8", Scorched = "#FF8C2A", Zombified = "#7CDC5A", Wet = "#5A96E6" }

	local render
	local sortBy, descending, lastBag = "Index", false, nil
	local ranks = { Common=1, Uncommon=2, Rare=3, Epic=4, Legendary=5, Exotic=6, Mini=7, Secret=8, Ultra=9, Mega=10 }
	local function sortedGems(items)
		local sorted = table.clone(items)
		local function score(g)
			if sortBy == "Rarity" then return ranks[g.Secret or g.Tier] or 0 end
			return g[sortBy]
		end
		table.sort(sorted, function(a,b)
			local x,y = score(a),score(b)
			if x == y and sortBy == "Rarity" then x,y = a.Income,b.Income end
			if x == y then return a.Index < b.Index end
			if descending then return x > y end
			return x < y
		end)
		return sorted
	end
	local toolbar=Instance.new("Frame")
	toolbar.Name="InventoryTools"
	toolbar.BackgroundTransparency=1
	toolbar.Position=UDim2.new(.03,0,0,132)
	toolbar.Size=UDim2.new(.94,0,0,30)
	toolbar.Parent=bagPage
	local function counter(name,caption,x,width,tint)
		local card=M.box(toolbar,name,x,0,width,1,tint)
		card.Size=UDim2.new(width,-6,1,0)
		M.card(card,tint)
		local title=M.text(card,caption,.055,0,.68,1,15,tint)
		local amount=M.text(card,"0",.75,0,.2,1,17,Color3.new(1,1,1),Enum.TextXAlignment.Right)
		amount.Name="Count"
		local function redraw()
			local n=player:GetAttribute(name)
			title.Text=caption..(n and n>1 and "s" or "")
			amount.Text=n==nil and "…" or tostring(n)
		end
		player:GetAttributeChangedSignal(name):Connect(redraw)
		redraw()
	end
	counter("Catalysts","Mutation Catalyst",0,.34,Color3.fromHex("D7ADFF"))
	counter("InstantUnboxCredits","Unbox Token",.34,.26,Color3.fromHex("77E7C3"))
	local sortButtons = {}
	local function updateSort()
		for _, item in ipairs(sortButtons) do
			local active = sortBy == item.key
			item.button.Text = item.label .. (active and (descending and "  ↓" or "  ↑") or "")
			item.button.BackgroundColor3 = active and GOLD or TAB_OFF
			item.button.TextColor3 = active and DARK or Color3.new(1,1,1)
		end
	end
	for i, spec in ipairs({{"Income","Cash/sec"},{"Rarity","Rarity"}}) do
		local button = Instance.new("TextButton")
		button.Position = UDim2.fromScale(i==1 and .60 or .80,0)
		button.Size = UDim2.new(.20,i==1 and -6 or 0,1,0)
		M.fit(button,16)
		button.Font = Enum.Font.GothamBold
		button.TextSize = 16
		button.Parent = toolbar
		corner(button, 8)
		table.insert(sortButtons, {button=button, key=spec[1], label=spec[2]})
		button.Activated:Connect(function()
			descending = sortBy ~= spec[1] or not descending
			sortBy = spec[1]
			updateSort()
			grid.CanvasPosition = Vector2.zero
			if lastBag then render(lastBag) end
		end)
	end
	updateSort()
	local function call(action, id, uid)
		local ok, result = pcall(function()
			return shopFunction:InvokeServer(action, id, uid)
		end)
		if ok and result and result.ok then
			if result.message then toast(result.message) end
			render(result)
		end
	end

	render = function(result)
		for _, c in ipairs(grid:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		info.Text = #result.list .. " / " .. result.max .. " gems   |   cleared when you prestige"
		empty.Visible = #result.list == 0
		sellAll.Visible = #result.list > 0
		lastBag = result
		local api=arrange()
		local inHotbar={}
		if api then
			for _,entry in ipairs(api:Invoke()) do
				if entry.uid then inHotbar[entry.uid]=true end
			end
		end
		for order, g in ipairs(sortedGems(result.list)) do
			local card = Instance.new("Frame")
			card.LayoutOrder = order
			card.BackgroundColor3 = Color3.fromRGB(35, 32, 42)
			card.Parent = grid
			M.card(card,Color3.fromHex(g.Color))
			if (ranks[g.Secret or g.Tier] or 0)>=3 then M.shine(card) end
			local swatch = Instance.new("Frame")
			swatch.Position = UDim2.fromOffset(10, 10)
			swatch.Size = UDim2.fromOffset(18, 18)
			swatch.Rotation = 45
			swatch.BackgroundColor3 = Color3.fromHex(g.Color)
			swatch.Parent = card
			M.round(swatch,3) M.tint(swatch,M.white,Color3.fromHex(g.Color),40)
			local name = Instance.new("TextLabel")
			name.Position = UDim2.fromOffset(36, 6)
			name.Size = UDim2.new(1, -74, 0, 26)
			-- favorite star (favorited gems can't be sold or gifted, and Sell all skips them)
			local star = Instance.new("TextButton")
			star.AnchorPoint = Vector2.new(1, 0)
			star.Position = UDim2.new(1, -6, 0, 4)
			star.Size = UDim2.fromOffset(28, 28)
			star.BackgroundTransparency = 1
			star.Text = g.Fav and "★" or "☆"
			star.TextColor3 = Color3.fromRGB(255, 210, 70)
			star.Font = Enum.Font.GothamBlack
			star.TextSize = 24
			star.Parent = card
			star.MouseButton1Click:Connect(function()
				call("BackpackFav", g.Index)
			end)
			name.BackgroundTransparency = 1
			name.Text = g.Name
			name.TextColor3 = Color3.fromHex(g.Color):Lerp(Color3.new(1, 1, 1), 0.25)
			name.Font = Enum.Font.GothamBlack
			name.TextScaled = true
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Parent = card
			local limit = Instance.new("UITextSizeConstraint")
			limit.MaxTextSize = 18
			limit.Parent = name
			local muts = Instance.new("TextLabel")
			muts.Position = UDim2.fromOffset(10, 32)
			muts.Size = UDim2.new(1, -20, 0, 16)
			muts.BackgroundTransparency = 1
			muts.RichText = true
			local parts = {}
			for _, m in ipairs(g.Mutation and string.split(g.Mutation, " ") or {}) do
				table.insert(parts, '<font color="' .. (MUT_COLORS[m] or "#FFFFFF") .. '">' .. m .. "</font>")
			end
			muts.Text = #parts > 0 and ("<b>" .. table.concat(parts, " ") .. "</b>") or ""
			muts.Font = Enum.Font.GothamBold
			muts.TextScaled = true
			muts.TextXAlignment = Enum.TextXAlignment.Left
			muts.Parent = card
			local income = Instance.new("TextLabel")
			income.Position = UDim2.fromOffset(10, 50)
			income.Size = UDim2.new(1, -20, 0, 20)
			income.BackgroundTransparency = 1
			income.Text = "$" .. formatMoney(g.Income) .. "/s"
			income.TextColor3 = Color3.fromRGB(150, 235, 150)
			income.Font = Enum.Font.GothamBold
			income.TextSize = 15
			income.TextXAlignment = Enum.TextXAlignment.Left
			income.Parent = card
			for k, info2 in ipairs({ { "Place", Color3.fromRGB(60, 120, 220), "BackpackPlace" },
				g.Fav and { "Favorited", Color3.fromRGB(70, 68, 80), "BackpackSell" } or { "Sell $" .. formatMoney(g.Sell), Color3.fromRGB(40, 160, 80), "BackpackSell" } }) do
				local b = Instance.new("TextButton")
				b.Position = UDim2.new(0, 10, 0, 74 + (k - 1) * 28)
				local showSwap = k==1 and api and g.Uid and not inHotbar[g.Uid]
				b.Size = showSwap and UDim2.new(.5,-13,0,24) or UDim2.new(1,-20,0,24)
				if showSwap then
					local swap=Instance.new("TextButton")
					swap.Name="Hotbar"
					swap.Position=UDim2.new(.5,3,0,74)
					swap.Size=UDim2.new(.5,-13,0,24)
					swap.BackgroundColor3=Color3.fromHex("7851B7")
					swap.Text="Swap"
					swap.TextColor3=M.white
					swap.Font=Enum.Font.GothamBlack
					M.fit(swap,13) corner(swap,6)
					swap.Parent=card
					swap.Activated:Connect(function() chooseSlot(g) end)
				end
				b.BackgroundColor3 = info2[2]
				b.Text = info2[1]
				b.TextColor3 = Color3.new(1, 1, 1)
				b.Font = Enum.Font.GothamBlack
				b.TextSize = 13
				b.Parent = card
				corner(b, 6)
				b.MouseButton1Click:Connect(function()
					call(info2[3], g.Index, g.Uid)
				end)
			end
		end
	end

	local confirmUntil = 0
	sellAll.MouseButton1Click:Connect(function()
		if os.clock() > confirmUntil then
			confirmUntil = os.clock() + 3
			sellAll.Text = "Sure? Click again"
			task.delay(3, function() sellAll.Text = "Sell all" end)
			return
		end
		confirmUntil = 0
		sellAll.Text = "Sell all"
		call("BackpackSellAll")
	end)

	local function refreshIfShown()
		if bagPage.Visible and panel.Visible then
			task.spawn(call, "Backpack")
		end
	end
	do
		local modal=Instance.new("ScreenGui")
		modal.Name="GemSale" modal.ResetOnSpawn=false modal.Enabled=false
		modal.DisplayOrder=500 modal.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
		modal.Parent=player.PlayerGui
		local veil=Instance.new("TextButton")
		veil.Name="Shade" veil.Text="" veil.Modal=true veil.AutoButtonColor=false
		veil.Size=UDim2.fromScale(1,1) veil.BackgroundColor3=Color3.new() veil.BackgroundTransparency=.32 veil.Parent=modal
		local card=M.box(veil,"Confirm",.5,.5,.88,.78)
		card.AnchorPoint=Vector2.new(.5,.5) M.card(card,GOLD)
		Instance.new("UISizeConstraint",card).MaxSize=Vector2.new(470,250)
		local center=Enum.TextXAlignment.Center
		M.text(card,"SELL THIS GEM?",.06,.07,.88,.14,24,GOLD,center)
		local name=M.text(card,"",.06,.25,.88,.2,18,M.white,center)
		name.TextWrapped=true
		local price=M.text(card,"",.04,.47,.92,.16,23,Color3.fromHex("80EEAC"),center)
		local active
		local function answer(yes)
			if not active then return end
			local token=active active=nil modal.Enabled=false
			local ok,data=pcall(shopFunction.InvokeServer,shopFunction,"AnswerSale",token,yes)
			if yes then
				toast(ok and data and data.ok and "Gem sold!" or "Sale expired or gem changed. Nothing sold.")
				refreshIfShown()
			end
		end
		for i,caption in ipairs({"Cancel","Sell"}) do
			local btn=Instance.new("TextButton")
			btn.Name=caption btn.Text=caption btn.Font=Enum.Font.GothamBlack
			btn.Position=UDim2.fromScale(i==1 and .055 or .515,.72)
			btn.Size=UDim2.fromScale(.43,.2)
			btn.BackgroundColor3=i==1 and Color3.fromHex("514962") or Color3.fromHex("C43859")
			btn.TextColor3=M.white M.fit(btn,18) corner(btn,9) btn.Parent=card
			btn.Activated:Connect(function() answer(i==2) end)
		end
		shopEvent.OnClientEvent:Connect(function(kind,data)
			if kind~="ConfirmGemSale" then return end
			active=data.token name.Text=data.label
			price.Text="$"..data.price:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
			modal.Enabled=true
			task.delay(30,function() if active==data.token then answer(false) end end)
		end)
		player.CharacterRemoving:Connect(function() answer(false) end)
	end
	bagPage:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
end

------------------------------------------------------------------
-- STATS tab: your numbers + playtime rewards
------------------------------------------------------------------
do
	local statsPage = makePage("Stats", 9)
	do
		local settings=makePage("Settings",10)
		local holder=Instance.new("ScrollingFrame",settings)
		holder.BackgroundTransparency=1
		holder.BorderSizePixel=0
		holder.Position=UDim2.new(.05,0,0,68)
		holder.Size=UDim2.new(.90,0,1,-84)
		holder.CanvasSize=UDim2.fromOffset(0,468)
		holder.ScrollBarThickness=4
		local function element(parent,kind,x,y,w,h,txt,bg)
			local f=Instance.new(kind)
			f.Size=UDim2.new(w,-8,0,h)
			f.Position=UDim2.new(x,4,0,y)
			f.BackgroundColor3=bg or TAB_OFF
			f.BorderSizePixel=0
			corner(f,10)
			if txt then
				f.Text=txt f.Font=Enum.Font.GothamBold f.TextScaled=true
				f.TextColor3=bg==GOLD and DARK or Color3.new(1,1,1)
				if kind=="TextLabel" then f.BackgroundTransparency=1 end
				Instance.new("UITextSizeConstraint",f).MaxTextSize=18
			end
			f.Parent=parent
			return f
		end
		local a=element(holder,"Frame",0,0,1,132)
		local b=element(holder,"Frame",0,148,1,150)
		local volume=element(a,"TextLabel",0,10,1,35,"Music volume")
		local luck=element(b,"TextLabel",0,10,1,35,"Luck")
		local field=element(b,"TextBox",.24,56,.25,42,"",DARK)
		field.PlaceholderText="Custom"
		field.ClearTextOnFocus=true
		local hint=element(b,"TextLabel",.03,105,.94,30,"Max follows active Luck boosts.")
		local sale=element(holder,"Frame",0,314,1,146)
		M.card(sale,GOLD)
		local limitTitle=element(sale,"TextLabel",.02,8,.96,32,"CONFIRM GEM SALES")
		local threshold=element(sale,"TextBox",.14,50,.46,40,"",DARK)
		threshold.Name="SellThreshold" threshold.PlaceholderText="100K"
		local apply=element(sale,"TextButton",.61,50,.25,40,"Save",GOLD)
		apply.Name="SaveThreshold"
		local help=element(sale,"TextLabel",.025,97,.95,38,"Ask at or above this price. 0 turns prompts off. Try 100K, 1.5M or 1Q.")
		help.TextWrapped=true
		local function displayLimit(value)
			local digits=string.format("%.0f",value)
			threshold.Text=digits
			local amount=digits:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
			limitTitle.Text="CONFIRM GEM SALES    •    "..(value==0 and "Off" or "$"..amount.." and up")
		end
		local saving=false
		local function saveLimit()
			if saving then return end
			saving=true
			local ok,data=pcall(shopFunction.InvokeServer,shopFunction,"SellLimit",threshold.Text)
			saving=false
			if ok and data and data.ok then
				displayLimit(data.limit)
				toast("Sale confirmation saved")
			else toast("Enter a whole cash amount like 250K, 1.5M or 0.") end
		end
		apply.Activated:Connect(saveLimit)
		threshold.FocusLost:Connect(function(enter) if enter then saveLimit() end end)
		local current,v=1,25
		local editing=false
		field.Focused:Connect(function() editing=true end)
		local input=game:GetService("UserInputService")
		local track=element(a,"TextButton",.065,48,.87,50,"",DARK)
		track.Name="VolumeSlider" track.BackgroundTransparency=1 track.AutoButtonColor=false
		local rail=M.box(track,"Track",0,.39,1,.22,DARK)
		local fill=M.box(rail,"Fill",0,0,.25,1)
		M.tint(fill,Color3.fromHex("8854EE"),Color3.fromHex("D797FF"))
		local thumb=M.box(track,"Thumb",.25,.5,0,0,M.white)
		thumb.AnchorPoint=Vector2.new(.5,.5) thumb.Size=UDim2.fromOffset(24,24) M.round(thumb,12)
		stroke(thumb,Color3.fromHex("B879FE"),3)
		M.text(a,"0%",.06,.75,.2,.17,14,M.muted)
		M.text(a,"100%",.74,.75,.2,.17,14,M.muted,Enum.TextXAlignment.Right)
		M.card(a,Color3.fromHex("9855F4")) M.card(b,Color3.fromHex("46D2AD"))
		local busy,drag,pending=false,nil,nil
		local function draw(n)
			v=n
			volume.Text="MUSIC VOLUME    •    "..v.."%"
			fill.Visible=v>0 fill.Size=UDim2.fromScale(v/100,1)
			thumb.Position=UDim2.fromScale(v/100,.5)
		end
		local function update(cap,vol)
			if busy then
				if vol~=nil or cap~=nil then
					pending=pending or {}
					pending.cap=cap or pending.cap pending.vol=vol or pending.vol
				end
				return
			end
			busy=true
			local ok,data=pcall(shopFunction.InvokeServer,shopFunction,"PlayerSettings",cap,vol)
			busy=false
			if ok and data and data.ok then
				current=data.current
				if threshold.Text=="" and not threshold:IsFocused() and not saving then displayLimit(data.sellLimit) end
				if not drag and not pending then draw(data.volume) end
				luck.Text="CRATE LUCK    •    "..current.."×    /    "..data.maximum.."× max"..(data.auto and "    •    Auto" or "    •    Cap "..data.cap.."×")
				hint.Text=data.grave and "Graveyard boosts wheel odds and mutations. Max follows Luck buffs." or "Lower Luck to hunt common gems. Max follows active Luck boosts."
				if cap~=nil then editing=false end
				if not editing and not field:IsFocused() then field.Text=tostring(current) end
			elseif vol~=nil then volume.Text="Volume couldn’t save. Drag to retry." end
			if pending then local nextUpdate=pending pending=nil update(nextUpdate.cap,nextUpdate.vol) end
		end
		local function preview(x)
			draw(math.clamp(math.round((x-track.AbsolutePosition.X)*100/math.max(1,track.AbsoluteSize.X)),0,100))
			local sound=game:GetService("SoundService"):FindFirstChild("BackgroundMusic")
			if sound then sound.Volume=v/100 end
		end
		track.InputBegan:Connect(function(obj)
			if drag then return end
			if obj.UserInputType==Enum.UserInputType.Touch or obj.UserInputType==Enum.UserInputType.MouseButton1 then
				drag=obj holder.ScrollingEnabled=false preview(obj.Position.X)
			end
		end)
		input.InputChanged:Connect(function(obj)
			if drag and (obj==drag or (drag.UserInputType==Enum.UserInputType.MouseButton1 and obj.UserInputType==Enum.UserInputType.MouseMovement)) then preview(obj.Position.X) end
		end)
		local function release()
			if drag then drag=nil holder.ScrollingEnabled=true update(nil,v) end
		end
		input.InputEnded:Connect(function(obj) if obj==drag then release() end end)
		input.WindowFocusReleased:Connect(release)
		panel:GetPropertyChangedSignal("Visible"):Connect(function() if not panel.Visible then release() end end)
		settings:GetPropertyChangedSignal("Visible"):Connect(function() if not settings.Visible then release() end end)
		local function button(parent,x,w,title,fn)
			element(parent,"TextButton",x,56,w,42,title,GOLD).Activated:Connect(fn)
		end
		button(b,.03,.20,"1×",function() update(1) end)
		local function applyLuck()
			local n=tonumber(field.Text)
			if not n or n<1 or n~=n then
				editing=false
				field.Text=tostring(current)
				return
			end
			update(n)
		end
		field.FocusLost:Connect(function(enter) if enter then applyLuck() end end)
		button(b,.5,.21,"Apply",applyLuck)
		button(b,.72,.25,"Max",function() update(0) end)
		settings:GetPropertyChangedSignal("Visible"):Connect(function() if settings.Visible then editing=false update() end end)
		task.spawn(function() while task.wait(1) do if settings.Visible and panel.Visible and not busy and not drag then update() end end end)
	end
	local function column(x, title)
		local head = Instance.new("TextButton")
		head.AutoButtonColor=false
		head.Position = UDim2.new(x, 20, 0, 62)
		head.Size = UDim2.new(0.5, -40, 0, 36)
		head.BackgroundTransparency = 1
		head.Text = title
		head.TextColor3 = GOLD
		head.Font = Enum.Font.GothamBlack
		head.TextSize = 26
		head.Parent = statsPage
		head.BackgroundTransparency=0 M.round(head)
		M.tint(head,Color3.fromHex(x==0 and "44315B" or "214552"),Color3.fromHex("2B203B"))
		head.TextColor3=GOLD M.fit(head,20)
		local list = Instance.new("ScrollingFrame")
		list.Position = UDim2.new(x, 20, 0, 104)
		list.Size = UDim2.new(0.5, -40, 1, -116)
		list.BackgroundTransparency = 1
		list.BorderSizePixel = 0
		list.ScrollBarThickness = 5
		list.AutomaticCanvasSize = Enum.AutomaticSize.Y
		list.CanvasSize = UDim2.new()
		list.Parent = statsPage
		local layout = Instance.new("UIListLayout")
		layout.Padding = UDim.new(0, 6)
		layout.SortOrder = Enum.SortOrder.LayoutOrder
		layout.Parent = list
		return list,head
	end
	local statsList,statsHead = column(0, "PERSONAL RECORDS")
	local rewardList,rewardHead = column(0.5, "PLAYTIME REWARDS")
	local rewardsSelected=false
	local function fitColumns()
		local narrow=statsPage.AbsoluteSize.X<600
		for i,list in ipairs({statsList,rewardList}) do
			local selected=(i==2)==rewardsSelected
			list.Visible=not narrow or selected
			list.Position=UDim2.new(narrow and 0 or (i-1)*.5,narrow and 12 or 20,0,104)
			list.Size=UDim2.new(narrow and 1 or .5,narrow and -24 or -40,1,-116)
			local head=i==1 and statsHead or rewardHead
			head.TextColor3=(not narrow or selected) and GOLD or Color3.fromHex("B2ADC6")
			head.Position=UDim2.new((i-1)*.5,narrow and 10 or 20,0,62)
			head.Size=UDim2.new(.5,narrow and -20 or -40,0,36)
		end
	end
	statsHead.Activated:Connect(function() rewardsSelected=false fitColumns() end)
	rewardHead.Activated:Connect(function() rewardsSelected=true fitColumns() end)
	statsPage:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitColumns)
	fitColumns()

	local function row(parent, order, leftText, rightText, rightColor, faded)
		local r = Instance.new("Frame")
		r.LayoutOrder = order
		r.Size = UDim2.new(1, -8, 0, parent==rewardList and 58 or 40)
		r.BackgroundColor3 = Color3.fromRGB(35, 32, 42)
		r.BackgroundTransparency = faded and 0.5 or 0
		r.Parent = parent
		corner(r, 8)
		M.card(r,parent==statsList and Color3.fromHex("8867D7") or faded and Color3.fromHex("36CB8C") or Color3.fromHex("53BBFF"))
		local left = Instance.new("TextLabel")
		left.Position = UDim2.fromOffset(12, 0)
		left.Size = UDim2.new(0.4, -12, 1, 0)
		left.BackgroundTransparency = 1
		left.Text = leftText
		left.TextColor3 = Color3.fromRGB(210, 210, 220)
		left.Font = Enum.Font.GothamBold
		left.TextSize = 16
		left.TextXAlignment = Enum.TextXAlignment.Left
		left.Parent = r
		local right = Instance.new("TextLabel")
		right.AnchorPoint = Vector2.new(1, 0)
		right.Position = UDim2.new(1, -12, 0, 0)
		right.Size = UDim2.new(0.6, -12, 1, 0)
		right.BackgroundTransparency = 1
		right.Text = rightText
		right.TextColor3 = rightColor or Color3.new(1, 1, 1)
		right.Font = Enum.Font.GothamBlack
		right.TextScaled = true
		right.TextXAlignment = Enum.TextXAlignment.Right
		right.Parent = r
		M.fit(left,16)
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 16
		limit.Parent = right
		return r,left,right
	end

	local function renderRecords(records)
		local colors={"F8BF58","60E4BF","FF9097","C3A4FF"}
		for i,entry in ipairs(records) do
			local accent=Color3.fromHex(colors[i] or "FFFFFF")
			local card=M.box(statsList,"Record"..i,0,0,1,1)
			card.LayoutOrder=i
			card.Size=UDim2.new(1,-8,0,68)
			M.card(card,accent)
			local bar=M.box(card,"Accent",0,0,0,0,accent)
			bar.Position=UDim2.fromOffset(7,10)
			bar.Size=UDim2.new(0,3,1,-20)
			M.text(card,string.upper(entry[1]),.065,.08,.51,.34,13,accent)
			M.text(card,entry[3],.575,.08,.395,.34,16,accent,Enum.TextXAlignment.Right)
			M.text(card,entry[2],.065,.45,.90,.44,18,Color3.fromHex("F8F5FF"))
		end
	end

	local function timeLeft(s)
		s = math.floor(s)
		local d, h, m = math.floor(s / 86400), math.floor(s % 86400 / 3600), math.ceil(s % 3600 / 60)
		if m == 60 then h += 1 m = 0 end
		if d > 0 then return d .. "d " .. h .. "h left" end
		if h > 0 then return h .. "h " .. m .. "m left" end
		return m .. "m left"
	end

	local function refresh()
		local remote = ReplicatedStorage:FindFirstChild("ShopFunction")
		if not remote then return end
		local ok, result = pcall(function() return remote:InvokeServer("Stats") end)
		if not ok or not result or not result.ok then return end
		for _, list in ipairs({ statsList, rewardList }) do
			for _, c in ipairs(list:GetChildren()) do
				if c:IsA("Frame") then c:Destroy() end
			end
		end
		local records=result.records or {}
		renderRecords(records)
		local header=M.box(statsList,"Career",0,0,1,1)
		header.LayoutOrder=#records+1
		header.Size=UDim2.new(1,-8,0,32)
		header.BackgroundTransparency=1
		M.text(header,"CAREER STATS",.025,0,.95,1,14,GOLD)
		for i, s in ipairs(result.stats) do
			row(statsList, i+#records+1, s[1], s[2], GOLD)
		end
		for i, r in ipairs(result.rewards) do
			local ready=not r.Done and r.Left<=0
			local status = r.Done and ("Claimed: " .. r.Reward) or ready and r.Reward or (r.Reward .. "  (" .. timeLeft(r.Left) .. ")")
			local card,left,right=row(rewardList,i,"Play "..r.Text,status,r.Done and Color3.fromRGB(130,230,130) or Color3.fromRGB(200,200,210),r.Done)
			left.TextScaled=true
			local limit=Instance.new("UITextSizeConstraint",left)
			limit.MaxTextSize=16
			if ready then
				left.Visible=false
				local claim=Instance.new("TextButton",card)
				claim.Size=UDim2.new(.4,-12,1,-8)
				claim.Position=UDim2.fromOffset(4,4)
				claim.Font=Enum.Font.GothamBlack
				claim.TextScaled=true
				claim.Text="Claim • "..r.Text
				claim.BackgroundColor3=GOLD
				claim.TextColor3=DARK
				Instance.new("UITextSizeConstraint",claim).MaxTextSize=14
				corner(claim,7)
				claim.Activated:Once(function()
					claim.Text="…"
					pcall(remote.InvokeServer,remote,"ClaimPlaytime",r.Id)
					refresh()
				end)
			end
		end
	end
	local function refreshIfShown()
		if statsPage.Visible and panel.Visible then
			task.spawn(refresh)
		end
	end
	task.spawn(function() while task.wait(10) do refreshIfShown() end end)
	statsPage:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
end

------------------------------------------------------------------
-- ACHIEVEMENTS tab: long-term goals that pay Gems
------------------------------------------------------------------
do
	local achPage = makePage("Achievements", 7)
	local header = Instance.new("TextLabel")
	header.Position = UDim2.fromOffset(0, 62)
	header.Size = UDim2.new(1, 0, 0, 40)
	header.BackgroundTransparency = 1
	header.Text = "ACHIEVEMENTS"
	header.TextColor3 = GOLD
	header.Font = Enum.Font.GothamBlack
	header.TextSize = 30
	header.Parent = achPage
	local info = Instance.new("TextLabel")
	info.Position = UDim2.fromOffset(0, 102)
	info.Size = UDim2.new(1, 0, 0, 26)
	info.BackgroundTransparency = 1
	info.TextColor3 = Color3.fromRGB(200, 200, 200)
	info.Font = Enum.Font.GothamBold
	info.TextSize = 17
	info.Text = ""
	info.Parent = achPage
	M.banner(achPage,header,info,Color3.fromHex("E39B32"))

	local grid = Instance.new("ScrollingFrame")
	grid.AnchorPoint = Vector2.new(0.5, 0)
	grid.Position = UDim2.new(0.5, 0, 0, 138)
	grid.Size = UDim2.new(0.94, 0, 1, -150)
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 5
	grid.AutomaticCanvasSize = Enum.AutomaticSize.Y
	grid.CanvasSize = UDim2.new()
	grid.Parent = achPage
	local layout = Instance.new("UIGridLayout")
	layout.CellSize = UDim2.new(0.32, 0, 0, 92)
	layout.CellPadding = UDim2.new(0.02, 0, 0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = grid

	local function short(n)
		for _, s in ipairs({ { 1e21, "Sx" }, { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
			if n >= s[1] then
				return (string.format("%.1f", n / s[1]):gsub("%.0$", "")) .. s[2]
			end
		end
		return tostring(math.floor(n))
	end

	local function refresh()
		local ok, result = pcall(function()
			return shopFunction:InvokeServer("Achievements")
		end)
		if not ok or not result or not result.ok then return end
		info.Text = result.done .. " / " .. result.total .. " done"
		for _, c in ipairs(grid:GetChildren()) do
			if c:IsA("GuiObject") then c:Destroy() end
		end
		for i, a in ipairs(result.list) do
			local card = Instance.new("Frame")
			card.LayoutOrder = (a.Done and 1000 or 0) + i -- unfinished first
			card.BackgroundColor3 = a.Done and Color3.fromRGB(30, 55, 35) or Color3.fromRGB(35, 32, 42)
			card.Parent = grid
			corner(card, 10)
			local name = Instance.new("TextLabel")
			name.Position = UDim2.fromOffset(12, 6)
			name.Size = UDim2.new(1, -100, 0, 24)
			name.BackgroundTransparency = 1
			M.card(card,a.Done and Color3.fromHex("39C995") or Color3.fromHex("A58BEA"))
			M.fit(name,18) name.Size=UDim2.new(1,-126,0,24)
			name.Text = a.Name
			name.TextColor3 = a.Done and Color3.fromRGB(150, 235, 150) or Color3.new(1, 1, 1)
			name.Font = Enum.Font.GothamBlack
			name.TextSize = 18
			name.TextXAlignment = Enum.TextXAlignment.Left
			name.Parent = card
			local reward = Instance.new("TextLabel")
			reward.AnchorPoint = Vector2.new(1, 0)
			reward.Position = UDim2.new(1, -12, 0, 6)
			reward.Size = UDim2.fromOffset(90, 24)
			reward.BackgroundTransparency = 1
			M.fit(reward,15)
			reward.Text = a.Done and "DONE" or ("+" .. a.Reward .. " Gems")
			reward.TextColor3 = a.Done and Color3.fromRGB(150, 235, 150) or Color3.fromRGB(90, 180, 255)
			reward.Font = Enum.Font.GothamBlack
			reward.TextSize = 15
			reward.TextXAlignment = Enum.TextXAlignment.Right
			reward.Parent = card
			local desc = Instance.new("TextLabel")
			desc.Position = UDim2.fromOffset(12, 32)
			desc.Size = UDim2.new(1, -24, 0, 20)
			desc.BackgroundTransparency = 1
			M.fit(desc,14)
			desc.Text = a.Desc
			desc.TextColor3 = Color3.fromRGB(180, 180, 190)
			desc.Font = Enum.Font.Gotham
			desc.TextSize = 14
			desc.TextXAlignment = Enum.TextXAlignment.Left
			desc.Parent = card
			local barBack = Instance.new("Frame")
			barBack.Position = UDim2.new(0, 12, 1, -28)
			barBack.Size = UDim2.new(1, -24, 0, 16)
			barBack.BackgroundColor3 = Color3.fromRGB(20, 18, 24)
			barBack.Parent = card
			corner(barBack, 8)
			local bar = Instance.new("Frame")
			bar.Size = UDim2.fromScale(math.clamp(a.Progress / a.Goal, 0, 1), 1)
			bar.BackgroundColor3 = a.Done and Color3.fromRGB(80, 200, 100) or GOLD
			bar.Parent = barBack
			corner(bar, 8)
			local count = Instance.new("TextLabel")
			count.Size = UDim2.fromScale(1, 1)
			count.BackgroundTransparency = 1
			M.bar(bar,a.Done) count.TextStrokeTransparency=.45
			count.Text = short(a.Progress) .. " / " .. short(a.Goal)
			count.TextColor3 = Color3.new(1, 1, 1)
			count.Font = Enum.Font.GothamBold
			count.TextSize = 12
			count.ZIndex = 3
			count.Parent = barBack
		end
	end
	local function refreshIfShown()
		if achPage.Visible and panel.Visible then
			task.spawn(refresh)
		end
	end
	achPage:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
	panel:GetPropertyChangedSignal("Visible"):Connect(refreshIfShown)
end

------------------------------------------------------------------
-- Small screens (phones): shrink the menu and popups to fit
------------------------------------------------------------------
do
	M.animateMenu(panel)
	local camera = workspace.CurrentCamera
	local scales = {}
	local function currentScale()
		local size = camera.ViewportSize
		return math.clamp(math.min(size.X / 1250, size.Y / 760), 0.55, 1)
	end
	local function addScale(frame)
		if not frame:IsA("Frame") or frame:FindFirstChildOfClass("UIScale") then return end
		local scale = Instance.new("UIScale")
		scale.Scale = currentScale()
		scale.Parent = frame
		table.insert(scales, scale)
	end
	for _, child in ipairs(gui:GetChildren()) do
		addScale(child)
	end
	gui.ChildAdded:Connect(addScale)
	-- A scale-only panel would shrink twice on phones. Size it in logical pixels.
	-- Fixed-size page contents can scale separately from the shared touch targets.
	local innerScales={}
	for name,page in pairs(pages) do
		if name~="Store" and name~="Stats" and name~="Shop" then
			innerScales[name]=Instance.new("UIScale",page)
		end
	end
	local function fitMenu()
		local view=gui.AbsoluteSize
		if view.X<1 or view.Y<1 then return end
		local compact=view.X<1000 or view.Y<620
		local scale=panel:FindFirstChildOfClass("UIScale")
		if not scale then return end
		for name,inner in pairs(innerScales) do
			local ratio=math.min(1,currentScale())
			if name=="Settings" then ratio=math.min(1,(view.X-22)/480)
			elseif name=="Titles" or name=="Backpack" or name=="Quests" or name=="Achievements" then
				ratio=math.min(1,(view.X-22)/760,math.max(.78,view.Y/540))
			end
			if compact and name=="Gem Index" then
				ratio=math.min(1,(view.X-22)/590)
			end
			inner.Scale=ratio
			local inset=math.ceil(58*(1-ratio))
			local page=pages[name]
			page.Position=UDim2.fromOffset(0,inset)
			page.Size=UDim2.new(1/ratio,0,1/ratio,-inset/ratio)
		end
		if compact then
			scale.Scale=1
			local w=math.min(1250,view.X-22)
			local h=view.Y-16
			panel.Size=UDim2.fromOffset(w,h)
		else
			scale.Scale=1
			panel.Size=UDim2.fromOffset(math.min(1250,view.X*.94),math.min(680,view.Y*.90))
		end
		menu.resizeTabs()
		menu.layoutDecor()
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitMenu)
	fitMenu()
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		local value = currentScale()
		for _, scale in ipairs(scales) do
			if scale.Parent then scale.Scale = value end
		end
		fitMenu()
	end)
end
