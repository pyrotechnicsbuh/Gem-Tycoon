--[[
	Gem Tycoon: admin panel. Only shows for admins (the server sets the IsAdmin attribute
	and checks every command again, so it's safe even if someone fakes the button).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
while player:GetAttribute("IsAdmin") == nil do
	task.wait(0.5)
end
if not player:GetAttribute("IsAdmin") then
	return
end
local remote = ReplicatedStorage:WaitForChild("AdminCommand")
local service=ReplicatedStorage:WaitForChild("AdminRecipient")
local http=game:GetService("HttpService")
local RED=Color3.fromRGB(211,63,80)
local GREEN=Color3.fromRGB(22,155,115)
local GOLD=Color3.fromRGB(255,210,80)
local PANEL=Color3.fromRGB(22,20,30)
local CARD=Color3.fromRGB(38,35,49)
local INK=Color3.fromRGB(15,14,23)
local MUTED=Color3.fromRGB(184,180,204)
local WHITE=Color3.fromRGB(249,247,255)
local Violet=Color3.fromRGB(111,82,191)
local function corner(obj,r)
	local c=Instance.new("UICorner",obj)
	c.CornerRadius=UDim.new(0,r or 9)
end
local gui=Instance.new("ScreenGui")
gui.Name="AdminPanel"
gui.ResetOnSpawn=false
gui.ZIndexBehavior=Enum.ZIndexBehavior.Sibling
gui.Parent=player:WaitForChild("PlayerGui")
local function make(class,parent,name,x,y,w,h,color,caption,size)
	local o=Instance.new(class)
	o.Name=name
	o.Position=UDim2.fromOffset(x,y)
	o.Size=UDim2.fromOffset(w,h)
	o.BorderSizePixel=0
	if color then o.BackgroundColor3=color corner(o) else o.BackgroundTransparency=1 end
	if caption then
		o.Text=caption
		o.TextColor3=WHITE
		o.Font=Enum.Font.GothamBold
		o.TextSize=size or 14
	end
	o.Parent=parent
	return o
end
local function label(parent,x,y,w,h,value,color,size)
	local l=make("TextLabel",parent,"Label",x,y,w,h,nil,value,size)
	l.TextColor3=color
	l.TextXAlignment=Enum.TextXAlignment.Left
	return l
end
local function btn(parent,name,x,y,w,h,bg,value,action)
	local b=make("TextButton",parent,name,x,y,w,h,bg,value)
	b.Activated:Connect(action)
	return b
end
local function input(parent,name,x,y,w,h,hint)
	local t=make("TextBox",parent,name,x,y,w,h,INK,"",14)
	t.ClearTextOnFocus=false
	t.PlaceholderText=hint
	t.PlaceholderColor3=MUTED
	t.ClipsDescendants=true
	return t
end
local frame=make("Frame",gui,"Panel",0,0,912,656,PANEL)
frame.AnchorPoint=Vector2.new(.5,.5)
frame.Position=UDim2.fromScale(.5,.5)
frame.Visible=false
frame.Active=true
local outline=Instance.new("UIStroke",frame)
outline.Color=Color3.fromRGB(105,89,145)
outline.Thickness=2
local scale=Instance.new("UIScale",frame)
local function rescale()
	local v=workspace.CurrentCamera.ViewportSize
	scale.Scale=math.min(1,(v.X-32)/912,(v.Y-74)/656)
end
rescale()
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
local open=btn(gui,"Open",10,0,132,30,RED,"ADMIN",function() frame.Visible=true end)
open.AnchorPoint=Vector2.new(0,.5)
open.Position=UDim2.new(0,10,.5,118)
open.Font=Enum.Font.GothamBlack
require(script.Parent:WaitForChild("MenuStyle")).hudButton(open,"Admin")
local heading=label(frame,22,10,205,42,"ADMIN PANEL",WHITE,22)
heading.Font=Enum.Font.GothamBlack
btn(frame,"Close",858,14,36,34,RED,"X",function() frame.Visible=false end)
local targetRow=make("Frame",frame,"Recipient",18,64,876,80,CARD)
local face=make("ImageLabel",targetRow,"Avatar",49,12,56,56,INK)
local handle=label(targetRow,118,12,232,28,"",WHITE,17)
local detail=label(targetRow,118,41,245,24,"",MUTED,12)
local query=input(targetRow,"Username",399,27,154,39,"Username")
label(targetRow,400,5,300,20,"SEARCH   /   ONLINE OR OFFLINE",GOLD,11)
local status=label(frame,22,612,868,34,"",MUTED,14)
status.TextTruncate=Enum.TextTruncate.AtEnd
local function report(msg,good)
	status.Text=msg
	status.TextColor3=good==nil and MUTED or (good and Color3.fromRGB(126,242,179) or Color3.fromRGB(255,136,146))
end
local target=player
local recipient
local generation=0
local busy=false
local active="Gifts"
local pages,tabs={},{}
local function tab(name)
	if busy then return end
	if name=="Player tools" and ((recipient and recipient.group) or (not recipient and (not target or not target.Parent))) then
		report("Use the arrows to select someone in this server first.",false) return
	end
	active=name
	for key,pg in pairs(pages) do
		pg.Visible=key==name
		tabs[key].BackgroundColor3=key==name and GOLD or CARD
		tabs[key].TextColor3=key==name and INK or MUTED
	end
	targetRow.Visible=name~="Events"
	targetRow.Audience.Visible=name=="Gifts"
	query.Visible=name~="Events"
	for _,n in ipairs({"Find","Me","SearchCaption"}) do targetRow[n].Visible=name~="Events" end
	report(name=="Events" and "Global actions reach all running servers. Local actions stay in this server." or
		(name=="Player tools" and "Search by username for global moderation. Teleports and resets need a local player." or
		"Use the arrows for this server or search an exact username to send a gift anywhere."))
end
handle.Name="Handle"
detail.Name="Account"
targetRow:FindFirstChild("Label").Name="SearchCaption"
for i,name in ipairs({"Gifts","Events","Player tools"}) do
	local y=name=="Events" and 66 or 158
	pages[name]=make("Frame",frame,name,18,y,876,609-y,nil)
	tabs[name]=btn(frame,"Tab"..i,227+(i-1)*151,12,143,38,CARD,name,function() tab(name) end)
end
local function show(id,name,line)
	handle.Text=name
	detail.Text=line
	face.Image=id and ("rbxthumb://type=AvatarHeadShot&id="..id.."&w=150&h=150") or ""
end
local function choose(p)
	if busy then return end
	generation+=1
	recipient=nil
	target=p
	query.Text=""
	show(p.UserId,"@"..p.Name,(p==player and "You" or "This server").."   •   "..p.UserId)
	report("Selected @"..p.Name,true)
end
local function cycle(delta)
	local list=Players:GetPlayers()
	local i=table.find(list,target) or (delta==1 and 0 or 1)
	if #list>0 then choose(list[(i-1+delta)%#list+1]) end
end
btn(targetRow,"Prev",8,22,32,36,Violet,"‹",function()cycle(-1)end)
btn(targetRow,"Next",350,22,32,36,Violet,"›",function()cycle(1)end)
local function invoke(...)
	local ok,res=pcall(service.InvokeServer,service,...)
	if ok and res then return res end
	return {ok=false,msg="Server did not confirm the request."}
end
local function lookup()
	if busy or not query.Text:find("%S") then return end
	generation+=1
	local stamp=generation
	target=nil recipient=nil
	show(nil,"Searching…","Roblox username")
	local res=invoke("Lookup",query.Text)
	if stamp~=generation then return end
	if not res.ok then show(nil,"No recipient","Search again or select Me") report(res.msg,false) return end
	recipient=res
	show(res.id,"@"..res.name,(res.here and "This server" or "Global delivery").."   •   "..res.id)
	report("Gifts for @"..res.name.." are delivered in their server or on next join.",true)
end
btn(targetRow,"Find",560,27,74,39,Violet,"Search",lookup)
btn(targetRow,"Me",640,27,54,39,INK,"Me",function() choose(player) end)
query:GetPropertyChangedSignal("Text"):Connect(function()
	if query.Text=="" and (target or (recipient and recipient.group)) then return end
	generation+=1
	target=nil recipient=nil
	show(nil,"Select recipient","Search or choose Me")
end)
local shade
local audience
audience=btn(targetRow,"Audience",702,27,160,39,Violet,"Everyone",function()
	if busy or shade.Visible then return end
	local global=recipient and recipient.token=="server"
	query.Text=""
	generation+=1 target=nil
	recipient={group=true,token=global and "global" or "server",name=global and "Everyone • Global" or "Everyone • Server",id=global and "All running servers" or "Only this server"}
	show(nil,recipient.name,recipient.id)
	report("Click Everyone to switch server / global. Click Me to return to a single player.")
end)
query.FocusLost:Connect(function(enter) if enter then lookup() end end)
Players.PlayerRemoving:Connect(function(p)
	if p==target then target=nil show(nil,"Player left","Choose another recipient") end
end)
shade=make("TextButton",frame,"Confirm",0,0,912,656,INK,"")
shade.ZIndex=10 shade.BackgroundTransparency=.22 shade.AutoButtonColor=false shade.Visible=false
local dialog=make("Frame",shade,"Gift",206,214,500,220,CARD)
local prompt=label(dialog,22,18,456,30,"",GOLD,20)
local summary=label(dialog,22,52,456,88,"",WHITE,17)
summary.TextWrapped=true
local confirm
local function cancel()
	shade.Visible=false confirm=nil
end
btn(dialog,"Cancel",22,155,160,43,INK,"Cancel",cancel)
local sendButton=btn(dialog,"Send",192,155,286,43,GREEN,"Send gift",function()
	if confirm and not busy then confirm() end
end)
local mainMenu=player.PlayerGui:WaitForChild("GemIndexUI"):WaitForChild("Panel")
local function syncAdminButton()
	open.Visible=not frame.Visible and not mainMenu.Visible and not open:GetAttribute("QuickHidden")
end
open:GetAttributeChangedSignal("QuickHidden"):Connect(syncAdminButton)
mainMenu:GetPropertyChangedSignal("Visible"):Connect(syncAdminButton)
syncAdminButton()
frame:GetPropertyChangedSignal("Visible"):Connect(function()
	gui.DisplayOrder=frame.Visible and 40 or 0
	syncAdminButton()
	if not frame.Visible then cancel() end
end)
choose(player)
tab("Gifts")
local function run(command,serverWide)
	if busy or shade.Visible then return end
	if serverWide then remote:FireServer(command) return end
	if not recipient then
		if not target or not target.Parent then report("Select a recipient first.",false) return end
		if command:sub(1,5)=="/gem " then
			local selected=target
			busy=true
			local res=invoke("GemPreview",command)
			busy=false
			if not res.ok then report(res.msg,false) return end
			if selected~=target or not frame.Visible then return end
			prompt.Text="Confirm gem"
			summary.Text=res.label.."\n@"..selected.Name.."   •   "..selected.UserId
			sendButton.Text="Send gift"
			shade.Visible=true
			confirm=function()
				cancel()
				if selected==target and selected.Parent then remote:FireServer("/to "..selected.UserId.." "..command) end
			end
			return
		end
		remote:FireServer("/to "..target.UserId.." "..command)
		return
	end
	local mod=active=="Player tools"
	if mod and command~="/kick" and command~="/ban" and command~="/unban" and command~="/wipe" then report("Choose a local player with the arrows.",false) return end
	local who=recipient
	busy=true
	local res=invoke("Preview",command,who.token)
	busy=false
	if who~=recipient or not frame.Visible then return end
	if not res.ok then report(res.msg,false) return end
	local request=http:GenerateGUID(false)
	prompt.Text=mod and "Confirm moderation" or who.group and "Confirm group gift" or "Confirm gift"
	summary.Text=res.label.."\n"..(who.group and "" or "@")..who.name.."   •   "..who.id
	shade.Visible=true
	sendButton.Text=mod and "Confirm action" or "Send gift"
	confirm=function()
		if who~=recipient then cancel() return end
		busy=true sendButton.Text="Sending..."
		local sent=invoke("Send",command,who.token,request)
		busy=false
		report(sent.msg,sent.ok)
		if sent.ok then cancel() else sendButton.Text="Retry" summary.Text="@"..who.name.."\n"..sent.msg end
	end
end

local columns={}
for name,pg in pairs(pages) do
	columns[name]={}
	for i=1,2 do
		local col=make("ScrollingFrame",pg,"Column"..i,(i-1)*444,0,432,pg.Size.Y.Offset,nil)
		col.ScrollBarThickness=4 col.ScrollBarImageColor3=GOLD
		col.AutomaticCanvasSize=Enum.AutomaticSize.Y col.CanvasSize=UDim2.new()
		col.ScrollingDirection=Enum.ScrollingDirection.Y
		local l=Instance.new("UIListLayout",col)
		l.Padding=UDim.new(0,10) l.SortOrder=Enum.SortOrder.LayoutOrder
		columns[name][i]=col
	end
end
local order=0
local function section(colIndex,name,rows,page)
	order+=1
	local h=44+rows*39
	local card=make("Frame",columns[page or "Gifts"][colIndex],name,0,0,424,h,CARD)
	card.LayoutOrder=order
	label(card,14,7,398,23,name,GOLD,14)
	local row=make("Frame",card,"Controls",12,35,400,h-40,nil)
	local grid=Instance.new("UIGridLayout",row)
	grid.CellSize=UDim2.fromOffset((name=="Cash" or name=="Gems") and 73 or 94,32)
	grid.CellPadding=UDim2.fromOffset(8,7)
	grid.SortOrder=Enum.SortOrder.LayoutOrder
	return row
end
local n=0
local function button(parent,value,color,action)
	n+=1
	local b=btn(parent,value,0,0,94,32,color or Color3.fromRGB(66,78,119),value,action)
	b.TextSize=#value>12 and 11 or 13
	b.LayoutOrder=n
	return b
end
local function box(parent,hint)
	n+=1
	local t=input(parent,"Input",0,0,94,32,hint)
	t.TextSize=12
	t.LayoutOrder=n
	return t
end

-- Cash
local cash = section(1,"Cash",1)
local cashBox = box(cash, "1q / 5b")
button(cash, "Give", GREEN, function() run("/cash " .. cashBox.Text:gsub("%s","")) end)
button(cash, "+$1M", nil, function() run("/cash 1000000") end)
button(cash, "+$1B", nil, function() run("/cash 1000000000") end)
button(cash, "+$1T", nil, function() run("/cash 1000000000000") end)

-- Gems
local gems = section(1,"Gems",1)
local gemsBox = box(gems, "amount")
button(gems, "Give", GREEN, function() run("/gems " .. (tonumber(gemsBox.Text) or 0)) end)
button(gems, "+100", nil, function() run("/gems 100") end)
button(gems, "+1,000", nil, function() run("/gems 1000") end)
button(gems, "+10,000", nil, function() run("/gems 10000") end)

-- Crates
local CRATE_TIERS = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Celestial", "Ancient", "Divine", "Blood Moon", "Snow", "High Noon", "Christmas Present" }
local crates = section(1,"Crates   /   Workbench → Stash → Queue",4)
for _, tier in ipairs(CRATE_TIERS) do
	button(crates, tier, Color3.fromRGB(110, 80, 50), function() run("/crate " .. tier) end)
end
button(crates,"Collector’s Cache",Color3.fromRGB(105,67,140),function() run("/crate 13") end)


local drops = section(1,"Drop in the plaza   •   This server",4,"Events")
for _, tier in ipairs(CRATE_TIERS) do
	button(drops, tier, Color3.fromRGB(150, 100, 40), function() run("/dropcrate " .. tier, true) end)
end

-- Gamepass perks for the target (free, saved)
-- Leaderboards: refresh the boards now instead of waiting for the 2-minute timer
local boards=section(2,"Leaderboards   •   This server",1,"Events")
button(boards,"Refresh now",GREEN,function() run("/lbrefresh",true) end)

local starterPack=section(2,"Starter Pack   •   Once per player",1)
local giveStarter=button(starterPack,"Give Starter Pack",GREEN,function() run("/starterpack") end)
starterPack:FindFirstChildOfClass("UIGridLayout").CellSize=UDim2.fromOffset(192,32)
giveStarter.TextSize=14
local passes = section(2,"Gamepass perks",2)
local revoke = section(1,"Remove admin grants",2,"Player tools")
for _, info in ipairs({ { "VIP", "VIP" }, { "Lucky", "Lucky" }, { "ULTRA Lucky", "UltraLucky" }, { "Mutation King", "MutationKing" },
	{ "2x Cash", "DoubleCash" }, { "2x Gems", "DoubleGems" }, { "Extra Bench", "ExtraBench" }, { "ALL", "all" } }) do
	button(revoke, info[1], RED, function() run("/unpass " .. info[2]) end)
	button(passes, info[1], info[2] == "all" and Color3.fromRGB(200, 140, 30) or Color3.fromRGB(110, 70, 170), function() run("/pass " .. info[2]) end)
end

-- Gear Shop items for the target (free, saved; the Totem adds 1, max 5)
local gearSec = section(1,"Gear",2)
for _, info in ipairs({ { "Speed Coil", "SpeedCoil" }, { "Gravity Coil", "GravityCoil" }, { "Fusion Coil", "FusionCoil" },
	{ "Cloak", "Cloak" }, { "Bluesteel Hand", "MidasHand" }, { "Totem +1", "Totem" }, { "Trap +1", "Trap" }, { "ALL", "all" } }) do
	button(gearSec, info[1], info[2] == "all" and Color3.fromRGB(200, 140, 30) or Color3.fromRGB(60, 110, 160), function() run("/gear " .. info[2]) end)
end

local tokens=section(1,"Tokens   /   Enter an amount, then choose a token",1)
local tokenBox=box(tokens,"amount")
button(tokens,"Instant Unbox",GREEN,function() run("/unbox "..(tokenBox.Text=="" and "1" or tokenBox.Text)) end)
button(tokens,"Mutation",Color3.fromRGB(117,74,164),function() run("/catalyst "..(tokenBox.Text=="" and "1" or tokenBox.Text)) end)
local spins = section(1,"Wheel spins",1)
local spinsBox = box(spins, "amount")
button(spins, "Give", GREEN, function() run("/spins " .. (tonumber(spinsBox.Text) or 1)) end)
button(spins, "+1", nil, function() run("/spins 1") end)
button(spins, "+5", nil, function() run("/spins 5") end)

-- Prestige + resets
local misc = section(1,"Prestige & resets",1,"Player tools")
local prestigeBox = box(misc, "prestige #")
button(misc, "Set", GREEN, function() run("/setprestige " .. (tonumber(prestigeBox.Text) or 0)) end)
button(misc, "Reset spin", nil, function() run("/resetspin") end)
button(misc, "Reset obby", nil, function() run("/resetobby") end)

-- The server independently checks the admin allowlist and selection.
do
	local tools=section(2,"Purchase history   •   Admins",1,"Player tools")
	tools:FindFirstChildOfClass("UIGridLayout").CellSize=UDim2.fromOffset(192,32)
	local history=make("Frame",frame,"History",0,0,912,656,PANEL)
	history.Visible=false
	history.Active=true
	history.ZIndex=20
	local title=label(history,22,10,810,40,"",GOLD,20)
	title.ZIndex=21
	local close=btn(history,"Back",815,13,74,34,Violet,"Back",function() history.Visible=false end)
	close.ZIndex=21
	local note=label(history,22,52,862,25,"Last 100 • UTC processing time • Granted means acknowledged by the game. Check sales for charges.",MUTED,14)
	note.ZIndex=21
	local list=make("ScrollingFrame",history,"Receipts",22,90,868,545)
	list.ZIndex=21
	list.ScrollBarThickness=6
	list.AutomaticCanvasSize=Enum.AutomaticSize.Y
	list.CanvasSize=UDim2.new()
	local layout=Instance.new("UIListLayout",list)
	layout.SortOrder=Enum.SortOrder.LayoutOrder
	layout.Padding=UDim.new(0,6)
	local store=require(ReplicatedStorage:WaitForChild("RobuxStore"))
	local function showHistory(global)
		if busy or (not global and recipient and recipient.group) then return end
		local uid=recipient and recipient.id or target and target.UserId
		if not global and not uid then report("Select a player first.",false) return end
		local name=recipient and recipient.name or target and target.Name
		busy=true
		local result=global and invoke("GlobalHistory") or invoke("History",uid,recipient and recipient.token)
		busy=false
		if not result.ok then report(result.msg,false) return end
		for _,c in ipairs(list:GetChildren()) do if c:IsA("Frame") then c:Destroy() end end
		title.Text=global and "GLOBAL PURCHASES   /   NEWEST FIRST" or "PURCHASES   /   @"..name.."   •   "..uid
		if #result.rows==0 then title.Text..="   •   No recorded purchases" end
		for i,entry in ipairs(result.rows) do
			local card=make("Frame",list,"Record",0,0,850,70,CARD)
			card.LayoutOrder=i
			card.ZIndex=22
			local product=store.ByProduct[entry.product]
			local item=entry.item or product and (product.Item.Name or product.Item.Key) or (entry.status=="Pass bought" and "Pass" or "Product")
			local cost=entry.robux and ("R$ "..entry.robux) or "Price unavailable"
			label(card,14,4,186,30,os.date("!%Y-%m-%d %H:%M:%S",entry.time),WHITE,15).ZIndex=23
			label(card,206,4,349,30,item.."  #"..entry.product,WHITE,14).ZIndex=23
			label(card,560,4,140,30,cost,GOLD,14).ZIndex=23
			local color=entry.status=="Granted" or entry.status=="Pass bought"
			label(card,706,4,136,30,entry.status,color and Color3.fromRGB(126,242,179) or GOLD,15).ZIndex=23
			if global then
				local buyer=(entry.username and "@"..entry.username or "User").."  •  "..entry.uid
				label(card,14,34,339,28,buyer,Color3.fromRGB(205,186,255),14).ZIndex=23
			end
			label(card,global and 360 or 14,34,global and 475 or 815,28,entry.key,MUTED,14).ZIndex=23
		end
		list.CanvasPosition=Vector2.zero
		history.Visible=true
	end
	button(tools,"View purchases",Violet,function() showHistory(false) end)
	button(tools,"Global purchases",Violet,function() showHistory(true) end)
end

-- Moderation (acts on the player picked at the top)
local mod = section(2,"Moderation   •   Search for global actions",3,"Player tools")
button(mod, "TP to", Color3.fromRGB(60, 120, 220), function() run("/tp") end)
button(mod, "Bring", Color3.fromRGB(60, 120, 220), function() run("/bring") end)
button(mod, "Kick", Color3.fromRGB(200, 110, 40), function() run("/kick") end)
local banArmed = 0
local banTarget
local banButton
banButton = button(mod, "Ban", Color3.fromRGB(180, 30, 40), function()
	-- click twice to ban (no accidents)
	if os.clock() > banArmed or banTarget~=target then
		banTarget=target
		banArmed = os.clock() + 3
		banButton.Text = "Sure?"
		task.delay(3, function() banButton.Text = "Ban" end)
		return
	end
	banArmed = 0
	banButton.Text = "Ban"
	run("/ban")
end)
local unbanBox = box(mod, "userId")
button(mod, "Unban", GREEN, function() if recipient then run("/unban") else run("/unban " .. unbanBox.Text:gsub("%D", ""), true) end end)
-- Wipe save: deletes the target's save and kicks them (works on yourself). Click twice.
local wipeArmed = 0
local wipeTarget
local wipeButton
wipeButton = button(mod, "Wipe save", Color3.fromRGB(120, 20, 30), function()
	if os.clock() > wipeArmed or wipeTarget~=target then
		wipeTarget=target
		wipeArmed = os.clock() + 3
		wipeButton.Text = "Really wipe?"
		task.delay(3, function() wipeButton.Text = "Wipe save" end)
		return
	end
	wipeArmed = 0
	wipeButton.Text = "Wipe save"
	run("/wipe")
end)
button(mod, "Wipe userId", Color3.fromRGB(120, 20, 30), function()
	local id = unbanBox.Text:gsub("%D", "")
	if id ~= "" then
		prompt.Text="Wipe save?"
		summary.Text="Reset user "..id.." across all servers? This cannot be undone."
		sendButton.Text="Wipe save"
		shade.Visible=true
		confirm=function() cancel() run("/wipeid "..id,true) end
	end
end)

-- Gem with mutations
local gem = section(2,"Gem & mutations",4)
local gemBox = box(gem, "gem name")
local picked = {}
local MUTATIONS = { "Rainbow", "Golden", "Shiny", "Bloody", "Frozen", "Lucky", "Scorched", "Wet", "Zombified", "Festive" }
local mutButtons = {}
local function paint(m)
	mutButtons[m].BackgroundColor3 = picked[m] and Color3.fromRGB(180, 130, 40) or Color3.fromRGB(70, 70, 80)
end
for _, m in ipairs(MUTATIONS) do
	mutButtons[m] = button(gem, m, Color3.fromRGB(70, 70, 80), function()
		picked[m] = not picked[m]
		paint(m)
	end)
end
-- All: picks every mutation (click again to clear them all)
button(gem, "All", Color3.fromRGB(120, 70, 160), function()
	local allOn = true
	for _, m in ipairs(MUTATIONS) do
		if not picked[m] then allOn = false end
	end
	for _, m in ipairs(MUTATIONS) do
		picked[m] = not allOn
		paint(m)
	end
end)
button(gem, "Give gem", GREEN, function()
	local list = {}
	for _, m in ipairs(MUTATIONS) do
		if picked[m] then table.insert(list, m) end
	end
	if not gemBox.Text:find("%S") then report("Enter a gem name first.",false) return end
	run("/gem " .. gemBox.Text:gsub("%s", "") .. (#list > 0 and (" " .. table.concat(list, " ")) or ""))
end)

-- Titles for the target
local titles = section(2,"Titles",1)
button(titles, "GOAT", Color3.fromRGB(230, 140, 20), function() run("/title GOAT") end)
button(titles, "Boss", Color3.fromRGB(150, 110, 20), function() run("/title Boss") end)
local titleBox = box(titles, "title name")
button(titles, "Give", GREEN, function() run("/title " .. titleBox.Text:gsub("%s", "")) end)

local index=section(2,"Complete Gem Index",1)
button(index,"Complete",Violet,function() run("/index complete") end)
-- Boosts (potions) for the target
local boosts = section(2,"Timed boosts",2)
for _,mins in ipairs({10,30,60}) do button(boosts,"Mutate "..mins.."m",Violet,function() run("/boost mutation "..mins) end) end
button(boosts, "Luck 10m", Color3.fromRGB(60, 150, 70), function() run("/boost luck 10") end)
button(boosts, "Speed 10m", Color3.fromRGB(60, 120, 200), function() run("/boost speed 10") end)
button(boosts, "Lucky 30m", Color3.fromRGB(130, 170, 50), function() run("/boost lucky 30") end)
button(boosts, "Luck 60m", Color3.fromRGB(60, 150, 70), function() run("/boost luck 60") end)
button(boosts, "Speed 60m", Color3.fromRGB(60, 120, 200), function() run("/boost speed 60") end)

do
	local controls=section(2,"Christmas 2026   •   Map, elf, drops & Festive",2,"Events")
	local global=false
	local mode
	mode=button(controls,"This server",Violet,function()
		global=not global
		mode.Text=global and "Global" or "This server"
		mode.BackgroundColor3=global and RED or Violet
	end)
	local function change(value)
		if busy or shade.Visible then return end
		local scope=global and "global" or "server"
		local function submit()
			busy=true
			local res=invoke("Christmas",value,scope)
			busy=false
			cancel()
			report(res.msg,res.ok)
		end
		if value=="status" or (not global and value~="on") then submit() return end
		prompt.Text="Christmas 2026 • "..value
		summary.Text=(global and "All running servers" or "This server").." until Auto or restart.\nRewards are real. Auto follows Dec 24 – Jan 3."
		sendButton.Text="Confirm"
		confirm=submit
		shade.Visible=true
	end
	button(controls,"Force start",GREEN,function() change("on") end)
	button(controls,"Turn off",RED,function() change("off") end)
	button(controls,"Auto",Violet,function() change("auto") end)
	button(controls,"Local status",Violet,function() change("status") end)
	button(controls,"Snowstorm",Violet,function() run(global and "/globalevent Snowstorm" or "/snowstorm",true) end)
	local gifts=section(2,"Christmas 2026   •   Selected local player",3,"Gifts")
	local function give(command)
		if recipient or not target or not target.Parent then report("Select a local player with the arrows.",false) return end
		run(command)
	end
	button(gifts,"XMAS2026",GREEN,function() give("/xmasgift") end)
	button(gifts,"Reset code",RED,function() give("/resetxmas") end)
	button(gifts,"Reset elf",RED,function() give("/resetelf") end)
	button(gifts,"Candy lights",GREEN,function() give("/xmaslights") end)
	button(gifts,"Xmas title",Violet,function() give("/title Xmas2026") end)
	button(gifts,"Miracle title",Violet,function() give("/title ChristmasMiracle") end)
	button(gifts,"2x Luck 15m",GREEN,function() give("/boost xmas 15") end)
	button(gifts,"North Star",Violet,function() give("/gem NorthStar") end)
	button(gifts,"Nice List?",Violet,function() give("/nicelist") end)
end

do
	local controls=section(1,"Milestone test   •   Global requires 3+ players",2,"Events")
	controls:FindFirstChildOfClass("UIGridLayout").CellSize=UDim2.fromOffset(128,32)
	local global=false
	local mode
	mode=button(controls,"This server",Violet,function()
		global=not global
		mode.Text=global and "Global" or "This server"
		mode.BackgroundColor3=global and RED or Violet
	end)
	local function send(value,description)
		if busy or shade.Visible then return end
		local destination=global and "global" or "server"
		local function submit()
			busy=true
			local res=invoke("Milestone",value,destination)
			busy=false
			cancel()
			report(res.msg,res.ok)
		end
		if not global then submit() return end
		prompt.Text="Global milestone test?"
		summary.Text=description.."\nServers with 3+ players only. "..(value=="off" and "Restore saved progress." or "One round with real rewards. Local tests are skipped.")
		sendButton.Text="Send globally"
		confirm=submit
		shade.Visible=true
	end
	button(controls,"Test on",GREEN,function() send("on","Start a test from current progress.") end)
	button(controls,"Test off",RED,function() send("off","Stop global tests.") end)
	local count=box(controls,"Crate count")
	button(controls,"Set count",Violet,function()
		if not count.Text:match("^%d%d?$") then report("Enter a whole number from 0 to 99.",false) return end
		send(count.Text,"Set "..count.Text.." openings, capped at one below each goal.")
	end)
	button(controls,"One left",GREEN,function() send("last","Set each server one opening away from its reward.") end)
end
local timed=section(2,"Timed server boosts   •   Includes new joins",2,"Events")
local scope="server"
local toggle
toggle=button(timed,"This server",Violet,function()
	scope=scope=="server" and "global" or "server"
	toggle.Text=scope=="server" and "This server" or "Global"
	toggle.BackgroundColor3=scope=="server" and Violet or RED
end)
local minutes=box(timed,"Minutes")
minutes.Text="30"
for _,pair in ipairs({{"Luck ×2","ServerLuck"},{"Speed ×2","ServerSpeed"},{"Mutation ×2","ServerMutation"}}) do
	button(timed,pair[1],GREEN,function()
		local m=tonumber(minutes.Text)
		if not m or m%1~=0 or m<1 or m>60 then report("Enter 1 to 60 minutes.",false) return end
		local group=scope
		local command="/timed "..pair[2].." "..m
		prompt.Text="Start boost?"
		summary.Text=pair[1].." for "..m.." minutes • "..(group=="server" and "This server" or "ALL running servers")
		sendButton.Text="Start boost"
		shade.Visible=true
		confirm=function()
			busy=true
			local res=invoke("Send",command,group,http:GenerateGUID(false))
			busy=false cancel() report(res.msg,res.ok)
		end
	end)
end
local globalEvents = section(2,"Global events   •   All servers",2,"Events")
for _,name in ipairs({"Blood Moon","Snowstorm","Server Luck","Crate Rain","High Noon","Rain","Graveyard"}) do
	button(globalEvents, name, Color3.fromRGB(125,75,165), function() run("/globalevent " .. name, true) end)
end
button(globalEvents,"Spawn Collector",Color3.fromRGB(141,88,166),function() run("/globalevent collector",true) end)
local messageRow = section(2,"Global message   •   All servers",1,"Events")
messageRow:FindFirstChildOfClass("UIGridLayout"):Destroy()
local messageBox = box(messageRow, "Message to everyone")
messageBox.Size = UDim2.new(1,-90,0,30)
messageBox.ClipsDescendants = true
local send = button(messageRow, "Send", GREEN, function()
	if messageBox.Text:find("%S") and #messageBox.Text <= 180 then
		run("/globalmessage " .. messageBox.Text, true)
		messageBox.Text = ""
	end
end)
send.Position = UDim2.new(1,-84,0,0)
send.Size = UDim2.fromOffset(84,30)

local events = section(1,"Events   •   This server",2,"Events")
button(events, "Blood Moon", Color3.fromRGB(150, 20, 30), function() run("/bloodmoon", true) end)
button(events, "Snowstorm", Color3.fromRGB(70, 130, 190), function() run("/snowstorm", true) end)
button(events, "Server Luck", GREEN, function() run("/serverluck", true) end)
button(events, "Crate Rain", Color3.fromRGB(180, 140, 40), function() run("/craterain", true) end)
button(events, "High Noon", Color3.fromRGB(200, 120, 30), function() run("/highnoon", true) end)
button(events, "Rain", Color3.fromRGB(70, 110, 170), function() run("/rain", true) end)
button(events,"Spawn Collector",Color3.fromRGB(141,88,166),function() run("/collector",true) end)
button(events, "GRAVEYARD", Color3.fromRGB(60, 130, 50), function() run("/graveyard", true) end)
