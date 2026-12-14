--[[
	Gem Tycoon: hotbar with a little 3D view of each item (bat, gems...).
	Replaces Roblox's default hotbar. Keys 1-9 / 0 or click to equip. Hover for info.
	While you hold a gem: Sell and Gift buttons appear above the hotbar.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")

-- Hide Roblox's own hotbar (retry: it can fail right at startup)
task.spawn(function()
	for _ = 1, 20 do
		if pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false) end) then break end
		task.wait(0.5)
	end
end)

local GOLD = Color3.fromRGB(255, 205, 70)
local DARK = Color3.fromRGB(22, 20, 28)
local MAX_SLOTS = 10
local SLOT = 62

local gui = Instance.new("ScreenGui")
gui.Name = "Hotbar"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local bar = Instance.new("Frame")
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -8)
bar.Size = UDim2.fromOffset(0, SLOT)
bar.AutomaticSize = Enum.AutomaticSize.X
bar.BackgroundTransparency = 1
bar.Parent = gui
local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
layout.Padding = UDim.new(0, 6)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = bar

local tip = Instance.new("TextLabel")
tip.AnchorPoint = Vector2.new(0.5, 1)
tip.Position = UDim2.new(0.5, 0, 1, -SLOT - 16)
tip.Size = UDim2.fromOffset(320, 26)
tip.BackgroundColor3 = DARK
tip.BackgroundTransparency = 0.15
tip.TextColor3 = Color3.new(1, 1, 1)
tip.Font = Enum.Font.GothamBold
tip.TextSize = 14
tip.Visible = false
tip.Parent = gui
Instance.new("UICorner", tip).CornerRadius = UDim.new(0, 6)

-- Sell / Gift buttons for the gem in your hand
local actions = Instance.new("Frame")
actions.Name="GemActions"
actions.AnchorPoint = Vector2.new(0.5, 1)
actions.Position = UDim2.new(0.5, 0, 1, -SLOT - 48)
actions.Size = UDim2.fromOffset(330, 36)
actions.BackgroundTransparency = 1
actions.Visible = false
actions.Parent = gui
local function actionButton(text, color, x)
	local b = Instance.new("TextButton")
	b.Position = UDim2.new(x, 0, 0, 0)
	b.Size = UDim2.new(0.5, -4, 1, 0)
	b.BackgroundColor3 = color
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamBlack
	b.TextSize = 16
	b.Parent = actions
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 8)
	return b
end
local sellButton = actionButton("Sell", Color3.fromRGB(40, 160, 80), 0)
local giftButton = actionButton("Gift", Color3.fromRGB(200, 90, 170), 0.5)
giftButton.Position = UDim2.new(0.5, 4, 0, 0)
-- Favorite: a favorited gem can't be sold or gifted by accident
local favButton = Instance.new("TextButton")
favButton.AnchorPoint = Vector2.new(0, 0)
favButton.Position = UDim2.new(1, 6, 0, 0)
favButton.Size = UDim2.fromOffset(40, 36)
favButton.BackgroundColor3 = Color3.fromRGB(60, 56, 70)
favButton.Text = "☆"
favButton.TextColor3 = Color3.fromRGB(255, 210, 70)
favButton.Font = Enum.Font.GothamBlack
favButton.TextSize = 24
favButton.Parent = actions
Instance.new("UICorner", favButton).CornerRadius = UDim.new(0, 8)

local drag = nil          -- { Tool, Frame, Start, Ghost } while holding a slot
local pointer             -- set below (used by the slots, which are made earlier in the file)
local justDragged = false -- stops the release of a drag counting as a click
local slots = {}   -- [tool] = frame
local order = {}   -- tools in hotbar order
local function character() return player.Character end
local function humanoid() local c = character() return c and c:FindFirstChildOfClass("Humanoid") end
local function equipped() local c = character() return c and c:FindFirstChildOfClass("Tool") end

local function preview(tool, viewport)
	local model = Instance.new("Model")
	for _, d in ipairs(tool:GetChildren()) do
		if d:IsA("BasePart") or d:IsA("Model") then
			local ok, copy = pcall(function() return d:Clone() end)
			if ok and copy then copy.Parent = model end
		end
	end
	model.Parent = viewport
	local ok, cf, size = pcall(function() return model:GetBoundingBox() end)
	if not ok then return end
	local cam = Instance.new("Camera")
	local dist = math.max(size.X, size.Y, size.Z) * 1.3 + 0.5
	cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist * 0.6, dist * 0.45, dist * 0.6), cf.Position)
	cam.FieldOfView = 40
	cam.Parent = viewport
	viewport.CurrentCamera = cam
end

-- Slot order is remembered per ITEM (not per tool object), so it survives respawning and
-- gear/gems being re-given. Drag a slot onto another to swap them.
local keyOrder = { "Bat" } -- the bat starts in slot 1 (you can move it)
local function keyOf(tool)
	return tool:GetAttribute("GemUid") or tool:GetAttribute("GearId") or tool.Name
end
local function keyIndex(key)
	local i = table.find(keyOrder, key)
	if not i then
		table.insert(keyOrder, key)
		i = #keyOrder
	end
	return i
end

local function refresh()
	local present = {}
	local function collect(container)
		if not container then return end
		for _, t in ipairs(container:GetChildren()) do
			if t:IsA("Tool") then table.insert(present, t) end
		end
	end
	collect(player:FindFirstChildOfClass("Backpack"))
	collect(character())
	-- sort by each item's remembered place (new items go to the end); positions noted before sorting
	local pos = {}
	for _, t in ipairs(present) do pos[t] = keyIndex(keyOf(t)) end
	table.sort(present, function(a, b) return pos[a] < pos[b] end)
	order = present

	for tool, frame in pairs(slots) do
		if not table.find(order, tool) then
			frame:Destroy()
			slots[tool] = nil
		end
	end
	local held = equipped()
	for i, tool in ipairs(order) do
		local frame = slots[tool]
		if i > MAX_SLOTS then
			if frame then frame.Visible = false end
		else
			if not frame then
				frame = Instance.new("TextButton")
				frame.Size = UDim2.fromOffset(SLOT, SLOT)
				frame.BackgroundColor3 = DARK
				frame.BackgroundTransparency = 0.15
				frame.Text = ""
				frame.AutoButtonColor = false
				frame.Parent = bar
				Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
				local s = Instance.new("UIStroke")
				s.Name = "Stroke"
				s.Thickness = 2
				s.Parent = frame
				local vp = Instance.new("ViewportFrame")
				vp.Size = UDim2.new(1, -6, 1, -18)
				vp.Position = UDim2.fromOffset(3, 3)
				vp.BackgroundTransparency = 1
				vp.Ambient = Color3.fromRGB(200, 200, 200)
				vp.LightColor = Color3.new(1, 1, 1)
				vp.Parent = frame
				preview(tool, vp)
				local name = Instance.new("TextLabel")
				name.AnchorPoint = Vector2.new(0, 1)
				name.Position = UDim2.new(0, 2, 1, -1)
				name.Size = UDim2.new(1, -4, 0, 15)
				name.BackgroundTransparency = 1
				name.Name = "ItemName"
				name.Text = tool.Name
				name.TextColor3 = Color3.new(1, 1, 1)
				name.Font = Enum.Font.GothamBold
				name.TextScaled = true
				name.Parent = frame
				local num = Instance.new("TextLabel")
				num.Name = "Num"
				num.Position = UDim2.fromOffset(4, 1)
				num.Size = UDim2.fromOffset(14, 14)
				num.BackgroundTransparency = 1
				num.TextColor3 = Color3.fromRGB(200, 200, 200)
				num.Font = Enum.Font.GothamBold
				num.TextSize = 12
				num.Parent = frame
				frame.MouseButton1Click:Connect(function()
					if justDragged then return end -- a drag isn't a click
					local hum = humanoid()
					if not hum then return end
					if player:GetAttribute("CrateCarryMode") then return end
		if equipped() == tool then hum:UnequipTools() else hum:EquipTool(tool) end
				end)
				-- hold and drag onto another slot to swap them
				frame.InputBegan:Connect(function(input)
					if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
						drag = { Tool = tool, Frame = frame, Start = pointer(input) }
					end
				end)
				frame.MouseEnter:Connect(function()
					tip.Text = tool.Name .. (tool.ToolTip ~= "" and ("  |  " .. tool.ToolTip) or "")
					tip.Visible = true
				end)
				frame.MouseLeave:Connect(function() tip.Visible = false end)
				slots[tool] = frame
			end
			frame.Visible = true
			frame.LayoutOrder = i
			frame.Num.Text = tostring(i % 10)
			-- the item in your hand stands out: thick gold outline, warm background, a bit bigger
			local isHeld = tool == held
			frame.Stroke.Color = isHeld and GOLD or Color3.fromRGB(70, 66, 82)
			frame.Stroke.Thickness = isHeld and 3 or 2
			frame.BackgroundColor3 = isHeld and Color3.fromRGB(90, 70, 25) or DARK
			local scale = frame:FindFirstChildOfClass("UIScale") or Instance.new("UIScale", frame)
			scale.Scale = isHeld and 1.1 or 1
		end
	end

	-- Sell / Gift while holding a gem
	local gemInHand = held and held:GetAttribute("GemUid") ~= nil
	actions.Visible = gemInHand
	if gemInHand then
		local permanent=held:GetAttribute("GemId")=="Prestigium"
		sellButton.Visible=true
		giftButton.Visible=not permanent
		local fav = held:GetAttribute("Fav") == true
		local price = held.ToolTip:match("Sells for (%$[%d,%.]+%a*)")
		sellButton.Text = fav and "Favorited" or (price and ("Sell " .. price) or "Sell")
		sellButton.BackgroundColor3 = fav and Color3.fromRGB(70, 68, 80) or Color3.fromRGB(40, 160, 80)
		giftButton.BackgroundColor3 = fav and Color3.fromRGB(70, 68, 80) or Color3.fromRGB(200, 90, 170)
		favButton.Text = fav and "★" or "☆"
		favButton.BackgroundColor3 = fav and Color3.fromRGB(120, 90, 20) or Color3.fromRGB(60, 56, 70)
	end
	-- names can change (favorite star), so keep slot labels up to date
	for tool, frame in pairs(slots) do
		local label = frame:FindFirstChild("ItemName")
		if label then label.Text = tool.Name end
	end
end

-- The backpack and the hotbar reference the same tools. Only change their
-- local ordering, using the unique ID so identical gems stay distinct.
local arrange=Instance.new("BindableFunction")
arrange.Name="ArrangeGem"
arrange.OnInvoke=function(uid,slot,expected)
	refresh()
	if not uid then
		local items={}
		for i=1,math.min(MAX_SLOTS,#order) do
			local tool=order[i]
			items[i]={uid=tool:GetAttribute("GemUid"),name=tool.Name,frame=slots[tool]}
		end
		return items
	end
	if player:GetAttribute("CrateCarryMode") then return false,"Put down your crate first." end
	local hum=humanoid()
	if not hum or hum.Health<=0 then return false,"Wait for your character to respawn." end
	local selected
	for _,tool in ipairs(order) do
		if tool:GetAttribute("GemUid")==uid then selected=tool break end
	end
	if not selected then return false,"That gem isn't available. Reopen the Backpack and try again." end
	if slot then
		local other=order[slot]
		if not other or slot>MAX_SLOTS or not expected or other:GetAttribute("GemUid")~=expected then
			return false,"The hotbar changed. Choose a slot again."
		end
		local i,j=keyIndex(uid),keyIndex(expected)
		keyOrder[i],keyOrder[j]=keyOrder[j],keyOrder[i]
	end
	if equipped()~=selected then hum:EquipTool(selected) end
	refresh()
	return true
end
arrange.Parent=gui

-- Drag & drop: move past a few pixels to start dragging; drop on a slot to swap
-- pointer position in the same space as GUI AbsolutePosition
pointer = function(input)
	local inset = game:GetService("GuiService"):GetGuiInset()
	if input.UserInputType == Enum.UserInputType.Touch then
		return Vector2.new(input.Position.X, input.Position.Y)
	end
	local m = UserInputService:GetMouseLocation() -- includes the top bar
	return gui.IgnoreGuiInset and m or (m - inset)
end
UserInputService.InputChanged:Connect(function(input)
	if not drag then return end
	if input.UserInputType ~= Enum.UserInputType.MouseMovement and input.UserInputType ~= Enum.UserInputType.Touch then return end
	local p = pointer(input)
	if not drag.Ghost and (p - drag.Start).Magnitude > 8 then
		local ghost = drag.Frame:Clone()
		ghost.Name = "DragGhost"
		ghost.AnchorPoint = Vector2.new(0.5, 0.5)
		ghost.ZIndex = 50
		ghost.BackgroundTransparency = 0.3
		ghost.Parent = gui
		for _, d in ipairs(ghost:GetDescendants()) do
			if d:IsA("GuiObject") then d.ZIndex = 51 end
		end
		drag.Ghost = ghost
		drag.Frame.BackgroundTransparency = 0.7
	end
	if drag.Ghost then
		drag.Ghost.Position = UDim2.fromOffset(p.X, p.Y)
	end
end)
UserInputService.InputEnded:Connect(function(input)
	if not drag then return end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.UserInputType ~= Enum.UserInputType.Touch then return end
	local d = drag
	drag = nil
	if not d.Ghost then return end -- just a click
	d.Ghost:Destroy()
	d.Frame.BackgroundTransparency = 0.15
	justDragged = true
	task.delay(0.1, function() justDragged = false end)
	-- which slot did we drop on?
	local point = pointer(input)
	for otherTool, frame in pairs(slots) do
		if otherTool ~= d.Tool and frame.Visible then
			local a, s = frame.AbsolutePosition, frame.AbsoluteSize
			if point.X >= a.X and point.X <= a.X + s.X and point.Y >= a.Y - 10 and point.Y <= a.Y + s.Y + 10 then
				-- swap the two items' places
				local i, j = keyIndex(keyOf(d.Tool)), keyIndex(keyOf(otherTool))
				keyOrder[i], keyOrder[j] = keyOrder[j], keyOrder[i]
				break
			end
		end
	end
	refresh()
end)

local function watch(container)
	if not container then return end
	container.ChildAdded:Connect(function() task.defer(refresh) end)
	container.ChildRemoved:Connect(function() task.defer(refresh) end)
end
player.CharacterAdded:Connect(function(c)
	watch(c)
	task.wait(0.5)
	watch(player:FindFirstChildOfClass("Backpack"))
	refresh()
end)
if player.Character then watch(player.Character) end
watch(player:FindFirstChildOfClass("Backpack"))
refresh()

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end
	local keys = { One = 1, Two = 2, Three = 3, Four = 4, Five = 5, Six = 6, Seven = 7, Eight = 8, Nine = 9, Zero = 10 }
	local n = keys[input.KeyCode.Name]
	if not n then return end
	local tool = order[n]
	local hum = humanoid()
	if tool and hum then
		if player:GetAttribute("CrateCarryMode") then return end
		if equipped() == tool then hum:UnequipTools() else hum:EquipTool(tool) end
	end
end)

favButton.MouseButton1Click:Connect(function()
	local held = equipped()
	local uid = held and held:GetAttribute("GemUid")
	if not uid then return end
	pcall(function() shopFunction:InvokeServer("ToggleFavorite", uid) end)
	task.wait(0.1)
	refresh()
end)

local busy = false
sellButton.MouseButton1Click:Connect(function()
	if busy then return end
	busy = true
	local held = equipped()
	local uid = held and held:GetAttribute("GemUid")
	local ok, result = pcall(function() return shopFunction:InvokeServer("SellHeldGem", uid) end)
	if ok and result and result.confirm then busy=false refresh() return end
	sellButton.Text = (ok and result and result.ok) and "Sold!" or "Can't sell"
	task.wait(0.6)
	busy = false
	refresh()
end)

-- Gift: pick a player from a small list
local picker = Instance.new("Frame")
picker.AnchorPoint = Vector2.new(0.5, 1)
picker.Position = UDim2.new(0.5, 0, 1, -SLOT - 92)
picker.Size = UDim2.fromOffset(330, 0)
picker.AutomaticSize = Enum.AutomaticSize.Y
picker.BackgroundColor3 = DARK
picker.Visible = false
picker.Parent = gui
Instance.new("UICorner", picker).CornerRadius = UDim.new(0, 8)
local pickerList = Instance.new("UIListLayout")
pickerList.Padding = UDim.new(0, 4)
pickerList.Parent = picker
local pad = Instance.new("UIPadding")
pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 6)
pad.Parent = picker

-- you switched items: the gift list closes
local pickerFor = nil
task.spawn(function()
	while true do
		task.wait(0.15)
		if picker.Visible and equipped() ~= pickerFor then
			picker.Visible = false
		end
	end
end)

giftButton.MouseButton1Click:Connect(function()
	if picker.Visible then picker.Visible = false return end
	for _, c in ipairs(picker:GetChildren()) do
		if c:IsA("TextButton") or c:IsA("TextLabel") then c:Destroy() end
	end
	local any = false
	-- lock in the gem you're holding right now; switching items closes the list
	local heldNow = equipped()
	local giftUid = heldNow and heldNow:GetAttribute("GemUid")
	if not giftUid then return end
	local giftName = heldNow.Name
	pickerFor = heldNow
	local myRoot = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for _, other in ipairs(Players:GetPlayers()) do
		local theirRoot = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
		-- only players standing next to you (the server checks this too)
		if other ~= player and myRoot and theirRoot and (myRoot.Position - theirRoot.Position).Magnitude <= 15 then
			any = true
			local b = Instance.new("TextButton")
			b.Size = UDim2.new(1, 0, 0, 30)
			b.BackgroundColor3 = Color3.fromRGB(45, 42, 55)
			b.Text = "Gift " .. giftName .. " to " .. other.DisplayName
			b.TextScaled = true
			b.TextColor3 = Color3.new(1, 1, 1)
			b.Font = Enum.Font.GothamBold
			b.TextSize = 15
			b.Parent = picker
			Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
			b.MouseButton1Click:Connect(function()
				picker.Visible = false
				if equipped() ~= heldNow then return end
				pcall(function() shopFunction:InvokeServer("GiftHeldGem", { Target = other.UserId, Uid = giftUid }) end)
			end)
		end
	end
	if not any then
		local l = Instance.new("TextLabel")
		l.Size = UDim2.new(1, 0, 0, 30)
		l.BackgroundTransparency = 1
		l.Text = "Walk up to a player to gift"
		l.TextColor3 = Color3.fromRGB(180, 180, 190)
		l.Font = Enum.Font.GothamBold
		l.TextSize = 14
		l.Parent = picker
	end
	picker.Visible = true
end)
