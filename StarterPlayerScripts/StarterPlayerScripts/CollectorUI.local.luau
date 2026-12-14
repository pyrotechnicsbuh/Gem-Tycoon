local player=game.Players.LocalPlayer
local remote=game.ReplicatedStorage:WaitForChild("CollectorShop")
local M=require(script.Parent:WaitForChild("MenuStyle"))
local gui=Instance.new("ScreenGui")
gui.Name="CollectorUI" gui.ResetOnSpawn=false gui.DisplayOrder=65 gui.Parent=player.PlayerGui
local hex=Color3.fromHex
local gold,violet,white,muted,teal=hex("FBD57A"),hex("C4A0FF"),hex("FFFFFF"),hex("C4BCD2"),hex("6FE6C0")
local center=Enum.TextXAlignment.Center
local function text(p,str,x,y,w,h,size,color)
	local t=M.text(p,str,x,y,w,h,size,color,center)
	t.TextWrapped=true
	return t
end
local function button(p,str,x,y,w,h,color,callback)
	local b=Instance.new("TextButton")
	b.Text=str b.Size=UDim2.fromScale(w,h) b.Position=UDim2.fromScale(x,y)
	b.BackgroundColor3=color b.TextColor3=hex("191522") b.Font=Enum.Font.GothamBlack
	M.round(b,8) M.fit(b,17) b.Parent=p b.Activated:Connect(callback)
	return b
end
local function format(n)
	return (tostring(n):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
local curtain=Instance.new("TextButton")
curtain.Name="Backdrop" curtain.Text="" curtain.AutoButtonColor=false curtain.Visible=false
curtain.BackgroundColor3=hex("15111F") curtain.BackgroundTransparency=.22
curtain.BorderSizePixel=0 curtain.Size=UDim2.fromScale(1,1) curtain.Parent=gui
local panel=M.box(gui,"Collector",.5,.49,.89,.76,hex("191522"))
panel:GetPropertyChangedSignal("Visible"):Connect(function()
	curtain.Visible=panel.Visible
end)
panel.AnchorPoint=Vector2.new(.5,.5) panel.Visible=false panel.Active=true
local constraint=Instance.new("UISizeConstraint",panel)
constraint.MaxSize=Vector2.new(1120,550)
local outline=Instance.new("UIStroke",panel) outline.Color=gold outline.Thickness=2
local page=M.box(panel,"Page",0,0,1,1) page.BackgroundTransparency=1
local status=text(panel,"",.03,.89,.94,.085,16,teal)
local clock=text(panel,"",.64,.045,.27,.08,17,gold)
local point,expires,visit,held,busy
local function close()
	panel.Visible=false point=nil clock.Text=""
end
button(panel,"×",.93,.035,.05,.09,hex("FF808A"),function() if not busy then close() end end)
local function request(action,key)
	if busy then return end
	busy=true
	local success,ok,data=pcall(remote.InvokeServer,remote,action,key,visit)
	busy=false
	if not success or not ok then
		status.Text=success and data or "Couldn’t reach The Collector."
		return
	end
	return data
end
local function header(str)
	page:ClearAllChildren()
	M.text(page,str,.03,.035,.59,.09,30,gold)
end
local tierColors={Common="D2D1DD",Uncommon="7DE397",Rare="72BCFF",Epic="C592FF",Legendary="FFCD55",
	Exotic="FF90D6",Mini="FF9D59",Secret="FF89CC",Mega="FF626F",Ultra="7AF4FF"}
local function details(str)
	local sc=Instance.new("ScrollingFrame")
	sc.Name="Details" sc.Size=UDim2.fromScale(.92,.47) sc.Position=UDim2.fromScale(.04,.235)
	sc.CanvasSize=UDim2.new() sc.ScrollBarThickness=5 sc.ScrollBarImageColor3=gold
	sc.BackgroundTransparency=1 sc.BorderSizePixel=0 sc.Parent=page
	local layout=Instance.new("UIListLayout",sc)
	layout.Padding=UDim.new(0,4) layout.SortOrder=Enum.SortOrder.LayoutOrder
	local function fit() sc.CanvasSize=UDim2.fromOffset(0,layout.AbsoluteContentSize.Y+8) end
	layout:GetPropertyChangedSignal("AbsoluteContentSize"):Connect(fit)
	for i,line in ipairs(str:split("\n")) do
		if line~="" then
			local name,amount=line:match("^(.-)%s+([%d%.]+%%)$")
			local rate=name and not line:find("•") and not line:find("Mutations")
			local row=M.box(sc,"Row"..i,0,0,1,1,i%2==0 and hex("30273F") or hex("292237"))
			row.Size=UDim2.new(1,-12,0,rate and 31 or 0) row.LayoutOrder=i
			if rate then
				local tier,gem=name:match("^([^\t]+)\t(.+)$")
				local color=hex(tierColors[tier] or "FFFFFF")
				local tag=tier or ""
				if tag=="Mini" or tag=="Mega" or tag=="Ultra" then tag=tag.." Secret" end
				M.text(row,tag:upper(),.025,0,.225,1,13,color)
				M.text(row,gem or name,.265,0,.435,1,15,color)
				M.text(row,amount,.71,0,.26,1,15,teal,Enum.TextXAlignment.Right)
			else
				row.AutomaticSize=Enum.AutomaticSize.Y
				local label=Instance.new("TextLabel")
				label.Size=UDim2.new(.95,0,0,0) label.Position=UDim2.new(.025,0,0,0)
				label.AutomaticSize=Enum.AutomaticSize.Y label.TextWrapped=true
				label.BackgroundTransparency=1 label.Font=Enum.Font.GothamBold
				label.TextColor3=line:find("luck") and gold or muted
				label.TextSize=math.clamp(math.floor(panel.AbsoluteSize.Y/27),13,16)
				label.Text=line label.Parent=row
				local pad=Instance.new("UIPadding",label)
				pad.PaddingTop=UDim.new(0,7) pad.PaddingBottom=UDim.new(0,7)
			end
		end
	end
	fit()
end
local function spin(result)
	header("MUTATION CATALYST")
	status.Text=""
	local reel=M.box(page,"Reel",.045,.29,.91,.35,hex("211B2C"))
	reel.ClipsDescendants=true
	local strip=M.box(reel,"Strip",0,0,1,1)
	strip.BackgroundTransparency=1
	local stop=24
	local final=result:match("^Added (.-)!") or "No extra mutation"
	local names={"Shiny","Golden","Rainbow","Frozen","Bloody","Scorched","Wet"}
	local colors={Shiny=white,Golden=gold,Rainbow=violet,Frozen=hex("80DFFF"),Bloody=hex("FF7187"),Scorched=hex("FF9854"),Wet=hex("759DFF")}
	for i=1,stop+3 do
		local name=i==stop and final or (i%2==0 and "No extra mutation" or names[math.random(#names)])
		local accent=colors[name] or muted
		local card=M.box(strip,"Roll"..i,.35+(i-1)*.32,.08,.30,.84)
		M.card(card,accent)
		text(card,name,.04,.15,.92,.7,19,accent)
	end
	M.box(reel,"Marker",.49,0,.02,.1,gold)
	M.box(reel,"Marker",.49,.9,.02,.1,gold)
	local tween=game:GetService("TweenService"):Create(strip,TweenInfo.new(2.6,Enum.EasingStyle.Quart,Enum.EasingDirection.Out),{Position=UDim2.fromScale(-(stop-1)*.32,0)})
	tween:Play()
	task.spawn(function()
		local last=0
		while reel.Parent and panel.Visible and tween.PlaybackState==Enum.PlaybackState.Playing do
			local index=math.round(-strip.Position.X.Scale/.32)
			if index~=last then
				last=index
				local tick=Instance.new("Sound")
				tick.SoundId="rbxasset://sounds/button.wav"
				tick.Volume=.25
				tick.Parent=reel
				tick:Play()
				game:GetService("Debris"):AddItem(tick,1)
			end
			task.wait()
		end
	end)
	task.delay(2.65,function()
		if not panel.Visible or not reel.Parent then return end
		status.Text=result
		button(page,"Done",.32,.73,.36,.12,teal,close)
	end)
end
local render
local function review(data,i)
	local item=data.items[i]
	header(item.name)
	status.Text=item.crates and "Scroll for all odds • Final rolls use boosts active at opening" or ""
	text(page,"YOUR BALANCE   "..format(data.balance).." Gems",.04,.14,.92,.07,17,teal)
	details(item.details)
	button(page,"Back",.15,.74,.23,.12,muted,function() if busy then return end data.msg="" render(data) end)
	button(page,"Buy  •  "..format(item.price).." Gems",.4,.74,.45,.12,gold,function()
		local result=request("Buy",i)
		if result and point and panel.Visible then render(result) end
	end)
end
render=function(data)
	header("THE COLLECTOR")
	M.text(page,format(data.balance).." Gems   •   "..math.min(100,data.count).." / 100 purchases for the Collector title",.03,.14,.94,.065,16,muted)
	status.Text=data.msg~="" and data.msg or "Select an offer to review it before buying."
	for i,item in ipairs(data.items) do
		local tint=({violet,hex("FF9A83"),teal,hex("82C4FF"),gold})[i]
		local card=M.box(page,"Offer"..i,.021+.194*(i-1),.245,.182,.62)
		M.card(card,tint)
		text(card,({"CACHE","EVENT","POTION","POTION","SPECIAL"})[i],.04,.04,.92,.07,15,tint)
		M.icon(card,item.crates and "crate" or i==5 and "badge" or "Totem",.16,.13,.68,.26,tint)
		text(card,item.name,.04,.39,.92,.15,18,white)
		text(card,item.info,.06,.55,.88,.17,14,muted)
		text(card,item.left.." in stock",.05,.74,.9,.07,13,tint)
		local active=item.left>0 and not item.blocked
		button(card,item.blocked and "Unavailable" or item.left==0 and "Sold out" or format(item.price).." Gems",.055,.835,.89,.13,active and tint or muted,function()
			if active then review(data,i) end
		end)
	end
end
remote.Browse.OnClientEvent:Connect(function(pos,untilTime,window)
	if not pos then if point then close() end return end
	if busy then return end
	point,expires,visit=pos,untilTime,window
	header("THE COLLECTOR") panel.Visible=true status.Text="Checking stock..."
	local data=request("Stock")
	if data and point then render(data) end
end)
local catalyst=button(gui,"Catalyst",.42,.695,.16,.055,violet,function()
	local uid=held
	if not uid then return end
	header("MUTATION CATALYST") panel.Visible=true status.Text=""
	local preview=request("Preview",uid)
	if not preview or not panel.Visible then return end
	details(preview)
	text(page,"One attempt consumes one Catalyst, even if nothing changes.",.03,.14,.94,.08,16,violet)
	button(page,"Cancel",.16,.73,.27,.13,muted,close)
	button(page,"Use 1 Catalyst",.46,.73,.38,.13,gold,function()
		local result=request("Use",uid)
		if result and panel.Visible and not point then spin(result) end
	end)
end)
catalyst.Visible=false
local actions=player.PlayerGui:WaitForChild("Hotbar"):WaitForChild("GemActions")
catalyst.Parent=actions
local function resizeActions()
	local compact=gui.AbsoluteSize.X<590
	catalyst.Size=UDim2.fromOffset(108,32)
	catalyst.Position=compact and UDim2.new(.5,-54,0,-37) or UDim2.fromOffset(-114,2)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resizeActions)
resizeActions()
while task.wait(.2) do
	local c=player.Character
	local root=c and c:FindFirstChild("HumanoidRootPart")
	local tool=c and c:FindFirstChildOfClass("Tool")
	held=tool and tool:GetAttribute("GemUid")
	local count=player:GetAttribute("Catalysts") or 0
	catalyst.Visible=actions.Visible and not panel.Visible and count>0 and held~=nil and tool:GetAttribute("CanCatalyze")==true
	catalyst.Text="Catalyst  ×"..count
	if point then
		local left=math.ceil(expires-workspace:GetServerTimeNow())
		if left<=0 or not root or (root.Position-point).Magnitude>16 then close()
		else clock.Text=string.format("DEPARTS IN %02d:%02d",math.floor(left/60),left%60) end
	end
end