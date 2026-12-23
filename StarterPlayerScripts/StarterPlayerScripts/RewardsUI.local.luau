-- Rewards for favoriting the experience and joining the community when enabled.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GroupService = game:GetService("GroupService")
local AvatarEditorService = game:GetService("AvatarEditorService")

local player = Players.LocalPlayer
local shopFunction = ReplicatedStorage:WaitForChild("ShopFunction")

local GOLD = Color3.fromRGB(255, 205, 70)
local DARK = Color3.fromRGB(22, 20, 28)
local PANEL = Color3.fromRGB(32, 30, 40)

local gui = Instance.new("ScreenGui")
gui.Name = "RewardsUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function corner(obj, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 8)
	c.Parent = obj
end

local function button(parent, text, bg, fg)
	local b = Instance.new("TextButton")
	b.BackgroundColor3 = bg
	b.TextColor3 = fg
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	b.Text = text
	b.AutoButtonColor = true
	b.Parent = parent
	corner(b)
	return b
end

-- the button on the left, under the others
local open = button(gui, "Rewards", GOLD, DARK)
open.AnchorPoint = Vector2.new(0, 0.5)
open.Position = UDim2.new(0, 10, 0.5, 154)
open.Name="OpenRewards"
open.Size = UDim2.fromOffset(132, 30)

-- the panel
local panel = Instance.new("Frame")
panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.fromScale(0.5, 0.5)
panel.Size = UDim2.fromOffset(360, 300)
require(script.Parent:WaitForChild("MenuStyle")).tint(panel,Color3.fromHex("352449"),DARK,80)
panel.Visible = false
panel.Parent = gui
corner(panel, 14)
local stroke = Instance.new("UIStroke")
stroke.Color = GOLD
stroke.Thickness = 2
stroke.Parent = panel

local function label(text, y, h, size, color, bold)
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Position = UDim2.fromOffset(16, y)
	l.Size = UDim2.new(1, -32, 0, h)
	l.Font = bold and Enum.Font.GothamBlack or Enum.Font.Gotham
	l.TextSize = size
	l.TextColor3 = color
	l.TextWrapped = true
	l.TextXAlignment = Enum.TextXAlignment.Left
	l.Text = text
	l.Parent = panel
	return l
end

label("Rewards", 12, 30, 24, GOLD, true)
local close = button(panel, "X", Color3.fromRGB(60, 56, 72), Color3.new(1, 1, 1))
close.Position = UDim2.new(1, -44, 0, 12)
close.Size = UDim2.fromOffset(32, 32)

-- Group row
local groupHeading=label("Join our group", 54, 22, 18, Color3.new(1, 1, 1), true)
local groupText = label("+50 Gems, a Rare Crate and 3% faster unboxing while you're in the group", 78, 40, 14, Color3.fromRGB(200, 200, 210))
local join = button(panel, "Join group", Color3.fromRGB(70, 140, 255), Color3.new(1, 1, 1))
join.Position = UDim2.fromOffset(16, 124)
join.Size = UDim2.fromOffset(156, 38)
local claim = button(panel, "Claim", Color3.fromRGB(60, 180, 90), Color3.new(1, 1, 1))
claim.Position = UDim2.fromOffset(188, 124)
claim.Size = UDim2.fromOffset(156, 38)

local groupId, info = 0, nil
-- Favorite reward and optional community membership are independent.

local heading=label("Favorite Steal a Gem!",58,24,18,Color3.new(1,1,1),true)
local offer=label("Loading reward…",86,38,15,Color3.fromRGB(212,208,226))
local fav=button(panel,"Favorite game",GOLD,DARK)
local check=button(panel,"Already favorited?",Color3.fromRGB(71,65,98),Color3.new(1,1,1))
local status=label("",184,44,13,Color3.fromRGB(150,230,150))
status.TextXAlignment=Enum.TextXAlignment.Center
local claimed,busy,confirmed=false,false,false
local function message(txt,good)
	status.Text=txt
	status.TextColor3=good and Color3.fromRGB(149,242,178) or Color3.fromRGB(235,219,182)
end
local function layout(group)
	local dy=group and 120 or 0
	panel.Size=UDim2.fromOffset(360,236+dy)
	groupHeading.Visible=group
	groupText.Visible=group
	join.Visible=group
	claim.Visible=group
	heading.Position=UDim2.fromOffset(16,54+dy)
	offer.Position=UDim2.fromOffset(16,82+dy)
	fav.Position=UDim2.fromOffset(16,132+dy)
	check.Position=UDim2.fromOffset(176,132+dy)
	status.Position=UDim2.fromOffset(16,180+dy)
	fav.Size=UDim2.fromOffset((claimed or busy or confirmed) and 328 or 152,40)
	check.Size=UDim2.fromOffset(168,40)
	check.Visible=not (claimed or busy or confirmed)
	fav.Text=claimed and "Claimed  •  3% faster unboxing" or busy and "Checking…" or confirmed and "Claim reward" or "Favorite game"
	fav.BackgroundColor3=claimed and Color3.fromRGB(130,232,170) or GOLD
	fav.AutoButtonColor=not (busy or claimed)
end
layout(false)
local scale=Instance.new("UIScale",panel)
local function resize()
	scale.Scale=math.min(1,(gui.AbsoluteSize.X-24)/360,(gui.AbsoluteSize.Y-24)/panel.Size.Y.Offset)
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(resize)
panel:GetPropertyChangedSignal("Size"):Connect(resize)
resize()
gui.DisplayOrder=0
local function finish(amount)
	busy=false
	claimed=true
	layout(groupId>0)
	heading.Text=amount and "Reward claimed!" or "Favorite reward"
	offer.Text=amount and ("+"..amount.." Gems added to your wallet") or "Your permanent speed bonus is active."
	message("Applies to new crates on your workbenches.",true)
	if amount then
		local daily=gui:FindFirstChild("DailyRewards")
		if daily then daily.Visible=false end
		panel.Visible=true
		fav.Text="✓  +3% unboxing speed forever"
	end
end
local function pay()
	confirmed=true
	local ok,res=pcall(shopFunction.InvokeServer,shopFunction,"ClaimFavorite")
	if ok and res and res.ok then finish(res.amount) return end
	busy=false
	layout(groupId>0)
	message(ok and res and res.msg or "Couldn’t confirm the reward. Tap Claim to retry.",false)
end
local request=0
local function failed(txt)
	busy=false
	layout(groupId>0)
	message(txt,false)
end
local function prompt(event,send,callback)
	request+=1
	local stamp=request
	local connection
	local function settle(result)
		if stamp~=request then return end
		request+=1
		connection:Disconnect()
		callback(result)
	end
	connection=event:Connect(settle)
	task.delay(60,function() settle(nil) end)
	local ok=pcall(send)
	if not ok then settle(nil) end
end
local function start()
	if busy or claimed then return false end
	busy=true
	layout(groupId>0)
	message("",true)
	return true
end
fav.Activated:Connect(function()
	if not start() then return end
	if confirmed then pay() return end
	prompt(AvatarEditorService.PromptSetFavoriteCompleted,function()
		AvatarEditorService:PromptSetFavorite(game.PlaceId,Enum.AvatarItemType.Asset,true)
	end,function(result)
		if result==Enum.AvatarPromptResult.Success then pay()
		elseif result==Enum.AvatarPromptResult.PermissionDenied then failed("Favorite cancelled. No reward claimed.")
		else failed("If the game is already in your favorites, tap Already favorited?") end
	end)
end)
local function readFavorite()
	return pcall(AvatarEditorService.GetFavoriteAsync,AvatarEditorService,game.PlaceId,Enum.AvatarItemType.Asset)
end
check.Activated:Connect(function()
	if not start() then return end
	if confirmed then pay() return end
	local function verify(ok,value)
		if ok and value==true then pay()
		elseif ok then failed("Favorite the game first, then try again.")
		else failed("Couldn’t check your favorites. Try again in Roblox.") end
	end
	local ok,value=readFavorite()
	if ok then verify(ok,value) return end
	message("Roblox may ask for inventory access to check your favorites.",false)
	prompt(AvatarEditorService.PromptAllowInventoryReadAccessCompleted,function()
		AvatarEditorService:PromptAllowInventoryReadAccess()
	end,function(result)
		if result==Enum.AvatarPromptResult.Success then verify(readFavorite())
		else failed("Permission wasn’t granted. No reward claimed.") end
	end)
end)
local function refresh()
	local ok, result = pcall(function() return shopFunction:InvokeServer("GroupInfo") end)
	if ok and result and result.ok then
		info = result
		groupId = result.groupId or 0
	end
	layout(groupId>0)
	if info and info.favoriteClaimed then finish()
	elseif not claimed then
		offer.Text="+"..(info and info.favoriteGems or 50).." Gems once and 3% faster unboxing forever"
	end
	if groupId == 0 then
		groupText.Text = "Group rewards are coming soon!"
		join.Visible, claim.Visible = false, false
	else
		groupText.Text = "+" .. (info and info.gems or 50) .. " Gems, a Rare Crate and " .. (info and info.bonus or 3) .. "% faster unboxing while you're in the group"
		join.Visible, claim.Visible = true, true
		claim.Text = (info and info.claimed) and "Claimed" or "Claim"
	end
end

local M=require(script.Parent:WaitForChild("MenuStyle"))
M.hudButton(open,"Rewards")
local hex=Color3.fromHex
local calendar=Instance.new("Frame")
calendar.Name="DailyRewards"
calendar.AnchorPoint=Vector2.new(.5,.5)
calendar.Position=UDim2.fromScale(.5,.5)
calendar.Visible=false
calendar.Parent=gui
M.tint(calendar,hex("382444"),DARK,80)
corner(calendar,16)
local outline=Instance.new("UIStroke",calendar)
outline.Color=GOLD outline.Thickness=2
local fit=Instance.new("UIScale",calendar)
local function place(o,x,y,w,h)
	o.Position=UDim2.fromOffset(x,y)
	o.Size=UDim2.fromOffset(w,h)
	return o
end
local center=Enum.TextXAlignment.Center
local function caption(parent,text,x,y,w,h,size,col,align)
	return place(M.text(parent,text,0,0,1,1,size,col,align),x,y,w,h)
end
local dailyBody=Instance.new("Frame",calendar)
dailyBody.Name="Daily"
dailyBody.Size=UDim2.fromScale(1,1)
dailyBody.BackgroundTransparency=1
local title=caption(dailyBody,"DAILY REWARDS",20,14,290,32,24,GOLD)
local note=caption(dailyBody,"Missed a day? Your progress stays.  •  Resets at midnight UTC",20,49,600,22,14,M.muted)
local social=button(dailyBody,"Favorite & group",hex("534461"),M.white)
local inviteTab=button(dailyBody,"Invite Friends",hex("7051B9"),M.white)
inviteTab.Name="InviteFriends"
M.fit(inviteTab,15)
local exit=button(calendar,"X",hex("BE3447"),M.white)
local back=button(panel,"Daily rewards",hex("534461"),M.white)
place(back,152,12,152,32)
local take=button(dailyBody,"Loading…",GOLD,DARK)
take.Name="ClaimDaily" take.Font=Enum.Font.GothamBlack
local feedback=caption(dailyBody,"",20,0,500,40,15,M.white)
feedback.TextWrapped=true
local cells={}
local state,loading
local inviteBody=Instance.new("Frame",calendar)
inviteBody.Name="Invites"
inviteBody.Visible=false
inviteBody.BackgroundTransparency=1
inviteBody.Size=UDim2.fromScale(1,1)
local function inviteSize()
	calendar.Size=UDim2.fromOffset(484,454)
	fit.Scale=math.max(.01,math.min(1,(gui.AbsoluteSize.X-24)/484,(gui.AbsoluteSize.Y-24)/454))
	place(exit,434,12,32,32)
end
local inviteRows={}
local claiming=false
local inviteProgress=caption(inviteBody,"",300,58,164,22,15,GOLD,Enum.TextXAlignment.Right)
local meter=M.box(inviteBody,"Progress",0,0,1,1,hex("231D30"))
place(meter,20,87,444,8)
local fill=M.box(meter,"Fill",0,0,0,1,hex("66EDC1"))
local inviteStatus=caption(inviteBody,"",20,348,444,34,14,M.muted,center)
inviteStatus.TextWrapped=true
local function renderInvites()
	local count=player:GetAttribute("InviteCount")
	local claimedTier=player:GetAttribute("InviteTier") or 0
	local ready=false
	local nextGoal=({[0]=3,[3]=5,[5]=10})[claimedTier]
	inviteProgress.Text=count and (count.." / 10 joined") or "Loading progress…"
	fill.Size=UDim2.fromScale((count or 0)/10,1)
	fill.Visible=(count or 0)>0
	for goal,b in pairs(inviteRows) do
		local done=claimedTier>=goal
		local eligible=nextGoal==goal and (count or 0)>=goal
		ready=ready or eligible
		b.Text=done and "Claimed" or eligible and (claiming and "Saving…" or "Claim") or "Locked"
		b.BackgroundColor3=done and hex("225745") or eligible and GOLD or hex("41384E")
		b.TextColor3=eligible and DARK or done and hex("9DFAD3") or M.muted
		b.Active=eligible and not claiming
		b.AutoButtonColor=b.Active
	end
	inviteTab.Text=ready and "Invite Friends  •  1" or "Invite Friends"
	inviteTab.BackgroundColor3=ready and hex("20674F") or hex("7051B9")
	local available=(state and state.ready and 1 or 0)+(ready and 1 or 0)
	open.Text=available>0 and ("Rewards  •  "..available) or "Rewards"
end
local colors={[3]="558DFF",[4]="AB74FA",[5]="FFC247",[6]="FF5292",Luck="74DE95",Speed="4BD7FF",RMutation="E884FF"}
local function redraw()
	if inviteBody.Visible then inviteSize() renderInvites() return end
	local compact=gui.AbsoluteSize.X<gui.AbsoluteSize.Y*1.14
	local cols=compact and 3 or 7
	local width=cols*126+30
	local top=compact and 122 or 82
	local bottom=top+math.ceil(14/cols)*143
	local height=bottom+(compact and 112 or 74)
	calendar.Size=UDim2.fromOffset(width,height)
	fit.Scale=math.min(1,(gui.AbsoluteSize.X-24)/width,(gui.AbsoluteSize.Y-24)/height)
	place(title,18,12,width-(compact and 90 or 390),32)
	place(note,18,top-35,width-36,24)
	place(social,compact and 210 or width-202,compact and 50 or 12,compact and 180 or 140,32)
	place(inviteTab,compact and 18 or width-362,compact and 50 or 12,compact and 182 or 152,32)
	place(exit,width-50,12,32,32)
	place(feedback,18,bottom,compact and width-36 or width-314,46)
	place(take,compact and 18 or width-280,compact and bottom+49 or bottom,compact and width-36 or 260,46)
	if not state then return end
	for _,f in ipairs(cells) do f:Destroy() end
	table.clear(cells)
	for i,item in ipairs(state.items) do
		local done=i<state.day or (i==state.day and not state.ready)
		local active=i==state.day and state.ready
		local tint=hex(colors[item.crate or item.boost] or (item.spins and "FFC451" or "55CDFF"))
		local accent=done and hex("75D7AE") or active and GOLD or tint
		local x=(i-1)%cols*126+20
		local y=top+math.floor((i-1)/cols)*143
		local card=place(M.box(dailyBody,"Day"..i,0,0,1,1),x,y,116,133)
		table.insert(cells,card)
		M.card(card,accent)
		if active or i%7==0 then
			local line=Instance.new("UIStroke",card)
			line.Thickness=active and 2.5 or 1.4
			line.Color=active and GOLD or accent
		end
		caption(card,(done and "✓  " or "").."DAY "..i,4,5,108,20,14,active and GOLD or done and accent or M.muted,center)
		local kind=item.crate and "crate" or item.spins and "badge" or item.boost and "Totem" or "gem"
		M.icon(card,kind,.19,.175,.62,.41,tint)
		local n=#item.parts
		for j,str in ipairs(item.parts) do
			caption(card,str,3,75+(3-n)*7+(j-1)*17,110,17,14,j==1 and tint or str=="Loyal title" and GOLD or M.white,center)
		end
	end
	take.BackgroundColor3=state.ready and GOLD or hex("41384E")
	take.TextColor3=state.ready and DARK or M.white
	take.AutoButtonColor=state.ready
	take.Text=state.ready and ("Claim Day "..state.day) or "Claimed today"
	feedback.Text=state.msg or (state.ready and "Today   •   " or "Claimed   •   ")..table.concat(state.items[state.day].parts,"  +  ")
end
local function request(claimDay)
	if loading then return end
	loading=true
	if claimDay then take.Text="Claiming…" end
	local ok,res=pcall(shopFunction.InvokeServer,shopFunction,claimDay and "DailyClaim" or "DailyInfo",state and state.count)
	loading=false
	if ok and res and res.ok then
		state=res
		renderInvites()
		redraw()
	else
		feedback.Text="Couldn’t load rewards. Try again."
		take.Text="Refresh"
		state=nil
	end
end
-- Only the open rewards dialog needs to sit above other HUD elements.
local mainMenu=player.PlayerGui:WaitForChild("GemIndexUI"):WaitForChild("Panel")
local function syncRewardsLayer()
	local active=panel.Visible or calendar.Visible
	gui.DisplayOrder=active and 20 or 0
	open.Visible=not active and not mainMenu.Visible and not open:GetAttribute("QuickHidden")
end
open:GetAttributeChangedSignal("QuickHidden"):Connect(syncRewardsLayer)
mainMenu:GetPropertyChangedSignal("Visible"):Connect(syncRewardsLayer)
panel:GetPropertyChangedSignal("Visible"):Connect(syncRewardsLayer)
calendar:GetPropertyChangedSignal("Visible"):Connect(syncRewardsLayer)
syncRewardsLayer()
local function showDaily()
	panel.Visible=false
	inviteBody.Visible=false
	dailyBody.Visible=true
	calendar.Visible=true
	redraw()
	request(false)
end
do
	local service=game:GetService("SocialService")
	caption(inviteBody,"INVITE FRIENDS",20,12,272,32,23,GOLD)
	local returnDaily=place(button(inviteBody,"Daily rewards",hex("534461"),M.white),294,12,128,32)
	returnDaily.Activated:Connect(showDaily)
	caption(inviteBody,"Each friend counts once when they join.",20,58,290,22,14,M.white)
	for i,item in ipairs({
		{3,"2× base cash","15 minutes","Totem","67E8BB"},
		{5,"Legendary Crate","Delivered to your crate queue","crate","FFCB64"},
		{10,"Trendsetter title","Mythic Crate + 30 min of 2× base cash","badge","D2A6FF"},
	}) do
		local goal=item[1]
		local tint=hex(item[5])
		local card=place(M.box(inviteBody,"Goal"..goal,0,0,1,1),20,109+(i-1)*80,444,72)
		M.card(card,tint)
		M.icon(card,item[4],.014,.13,.115,.74,tint)
		caption(card,goal.." FRIENDS",64,5,258,16,12,tint)
		caption(card,item[2],64,22,258,24,18,M.white)
		caption(card,item[3],64,47,270,18,13,M.muted)
		local b=place(button(card,"Locked",DARK,M.muted),340,15,92,42)
		inviteRows[goal]=b
		b.Activated:Connect(function()
			if claiming or not b.Active then return end
			claiming=true
			renderInvites()
			local ok,res=pcall(shopFunction.InvokeServer,shopFunction,"InviteClaim",goal)
			claiming=false
			inviteStatus.Text=ok and res and res.msg or "Couldn't confirm your claim. Check your progress."
			renderInvites()
		end)
	end
	local send=place(button(inviteBody,"Invite Friends",GOLD,DARK),20,390,444,46)
	send.Font=Enum.Font.GothamBlack
	local prompting=false
	send.Activated:Connect(function()
		if prompting then return end
		prompting=true
		send.Text="Checking…"
		local ok,allowed=pcall(service.CanSendGameInviteAsync,service,player)
		local opened=ok and allowed and pcall(service.PromptGameInvite,service,player)
		send.Text="Invite Friends"
		inviteStatus.Text=opened and "Joins in other servers may take a minute to appear." or "Invites are unavailable right now. Try again in the Roblox app."
		prompting=false
	end)
	inviteTab.Activated:Connect(function()
		dailyBody.Visible=false
		inviteBody.Visible=true
		inviteStatus.Text="Claim in order. Boosts start when claimed and stack in time."
		redraw()
	end)
	for _,key in ipairs({"InviteCount","InviteTier"}) do
		player:GetAttributeChangedSignal(key):Connect(renderInvites)
	end
	renderInvites()
end
open.Activated:Connect(function()
	if panel.Visible or calendar.Visible then panel.Visible=false calendar.Visible=false else showDaily() end
end)
exit.Activated:Connect(function() calendar.Visible=false end)
back.Activated:Connect(showDaily)
social.Activated:Connect(function()
	calendar.Visible=false panel.Visible=true status.Text="" refresh()
end)
take.Activated:Connect(function()
	if not state then request(false) elseif state.ready then request(true) end
end)
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() if calendar.Visible then redraw() end end)
task.spawn(function()
	task.wait(5)
	request(false)
	while gui.Parent do
		task.wait(1)
		if state and not loading then
			local left=math.ceil(state.reset-workspace:GetServerTimeNow())
			if left<=0 then request(false)
			elseif calendar.Visible and not state.ready then
				take.Text=string.format("Next in %02d:%02d:%02d",math.floor(left/3600),math.floor(left/60)%60,left%60)
			end
		end
	end
end)
close.MouseButton1Click:Connect(function()
	panel.Visible = false
end)

-- The native prompt can return before membership reaches the server.
local joining=false
local function groupAction(prompt)
	if joining or groupId==0 then return end
	joining=true
	local function finishGroup(text,success)
		joining=false
		if success then claim.Text="Claimed" end
		message(text,success)
		if not panel.Visible and not success then M.notice(text,GOLD,5) end
	end
	if prompt then
		local ok,result=pcall(function() return GroupService:PromptJoinAsync(groupId) end)
		if not ok then return finishGroup("Couldn't open Roblox's join prompt. Try again in Rewards.",false) end
		if result==Enum.GroupMembershipStatus.JoinRequestPending then
			return finishGroup("Join request pending. Claim in Rewards once approved.",false)
		end
		if result~=Enum.GroupMembershipStatus.Joined and result~=Enum.GroupMembershipStatus.AlreadyMember then
			joining=false
			return
		end
		message("Checking membership…",false)
	end
	for attempt=1,(prompt and 3 or 1) do
		if attempt>1 then task.wait(6) end -- server claim cooldown is five seconds
		local ok,result=pcall(function() return shopFunction:InvokeServer("ClaimGroup") end)
		if ok and result then
			if result.ok then return finishGroup(result.msg,true) end
			if not prompt or not result.retry then return finishGroup(result.msg or "Try Claim again in Rewards.",false) end
		end
	end
	finishGroup("Couldn't confirm membership yet. Try Claim in Rewards.",false)
end
join.Activated:Connect(function() groupAction(true) end)
claim.Activated:Connect(function() groupAction(false) end)

local function showGroupOffer()
	local card=M.box(gui,"GroupOffer",.5,.5,0,0,PANEL)
	card.AnchorPoint=Vector2.new(.5,.5)
	card.Size=UDim2.new(.9,0,0,144)
	Instance.new("UISizeConstraint",card).MaxSize=Vector2.new(356,144)
	card.Active=true
	card.ZIndex=10
	M.tint(card,hex("40305A"),hex("221F30"),80)
	local border=Instance.new("UIStroke",card)
	border.Color=GOLD
	border.Thickness=2
	local title=M.text(card,"Join our group for",.04,.08,.92,.19,18,M.white,Enum.TextXAlignment.Center)
	local prize=M.text(card,"50 Gems + a FREE Rare Crate!",.035,.27,.93,.22,20,GOLD,Enum.TextXAlignment.Center)
	local accept=button(card,"Join",hex("23AE69"),M.white)
	local later=button(card,"Later",hex("524A66"),M.white)
	for _,item in ipairs({title,prize,accept,later}) do item.ZIndex=11 end
	for i,b in ipairs({accept,later}) do
		b.Size=UDim2.new(.44,0,0,44)
		b.Position=UDim2.new(i==1 and .045 or .515,0,1,-58)
	end
	later.Activated:Connect(function() card:Destroy() end)
	accept.Activated:Connect(function()
		card:Destroy()
		groupAction(true)
	end)
end

local offered=false
local function checkGroupOffer()
	if offered or not player:GetAttribute("GroupOfferReady") or not player:GetAttribute("TutorialDone") then return end
	offered=true
	-- GemTutorial keeps the final hint visible for six more seconds.
	while gui.Parent and (gui.Parent:FindFirstChild("GemTutorial") or panel.Visible or calendar.Visible or mainMenu.Visible) do
		task.wait(.25)
	end
	if not gui.Parent or joining or not player:GetAttribute("GroupOfferReady") then return end
	local ok,data=pcall(function() return shopFunction:InvokeServer("GroupInfo") end)
	if not ok or not data or not data.ok or data.claimed or not data.groupId or data.groupId==0 then return end
	local checked,member=pcall(function() return player:IsInGroupAsync(data.groupId) end)
	if not checked or member or joining or not player:GetAttribute("GroupOfferReady") then return end
	groupId=data.groupId
	showGroupOffer()
end
player:GetAttributeChangedSignal("GroupOfferReady"):Connect(checkGroupOffer)
player:GetAttributeChangedSignal("TutorialDone"):Connect(checkGroupOffer)
task.defer(checkGroupOffer)


