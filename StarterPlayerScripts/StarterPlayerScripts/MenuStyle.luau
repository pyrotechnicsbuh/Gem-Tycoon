local M={}
local hex=Color3.fromHex
local white,muted,gold=hex("F8F5FF"),hex("B8B3CC"),hex("FFD250")
M.gold=gold M.muted=muted M.white=white
function M.round(o,r)
	local c=o:FindFirstChildOfClass("UICorner") or Instance.new("UICorner",o)
	c.CornerRadius=UDim.new(0,r or 10)
end
function M.tint(o,a,b,angle)
	if o:IsA("TextLabel") or o:IsA("TextButton") then
		o.BackgroundColor3=a:Lerp(b,.35)
		return o
	end
	o.BackgroundColor3=Color3.new(1,1,1)
	local g=o:FindFirstChildOfClass("UIGradient") or Instance.new("UIGradient",o)
	g.Color=ColorSequence.new(a,b)
	g.Rotation=angle or 0
	return o
end
function M.card(o,accent)
	M.round(o,10)
	return M.tint(o,hex("282331"):Lerp(accent,.15),hex("242130"),12)
end
function M.box(p,name,x,y,w,h,color)
	local f=Instance.new("Frame")
	f.Name=name f.BorderSizePixel=0 f.BackgroundColor3=color or hex("242130")
	f.Size=UDim2.fromScale(w,h) f.Position=UDim2.fromScale(x,y)
	M.round(f) f.Parent=p return f
end
function M.text(p,str,x,y,w,h,size,color,align)
	local f=Instance.new("TextLabel")
	f.Name="Caption" f.Position=UDim2.fromScale(x,y) f.Size=UDim2.fromScale(w,h)
	f.BackgroundTransparency=1 f.TextColor3=color or white f.Text=str
	f.Font=size>=17 and Enum.Font.GothamBlack or Enum.Font.GothamBold
	f.TextScaled=true f.TextXAlignment=align or Enum.TextXAlignment.Left
	Instance.new("UITextSizeConstraint",f).MaxTextSize=size
	f.Parent=p return f
end
function M.fit(f,size)
	f.TextScaled=true
	local c=f:FindFirstChildOfClass("UITextSizeConstraint") or Instance.new("UITextSizeConstraint",f)
	c.MaxTextSize=size
end
function M.banner(p,title,info,accent)
	local b=M.box(p,"Header",0,0,1,1,white)
	b.Position=UDim2.fromOffset(16,60) b.Size=UDim2.new(1,-32,0,66)
	M.tint(b,hex("27162D"):Lerp(accent,.29),hex("2B203B"))
	local gem=M.box(b,"Mark",0,0,0,0,accent)
	gem.Size=UDim2.fromOffset(23,23) gem.Position=UDim2.fromOffset(24,21) gem.Rotation=45 M.round(gem,4)
	M.tint(gem,white,accent,30)
	title.Parent=b title.Position=UDim2.fromOffset(65,0) title.Size=UDim2.new(.38,-65,1,0)
	title.TextXAlignment=Enum.TextXAlignment.Left title.TextColor3=gold M.fit(title,24)
	info.Parent=b info.Position=UDim2.fromScale(.39,0) info.Size=UDim2.new(.61,-22,1,0)
	info.TextXAlignment=Enum.TextXAlignment.Right info.TextColor3=white M.fit(info,16)
	return b
end
function M.bar(bar,done)
	M.tint(bar,done and hex("1CB98A") or hex("9458E8"),done and hex("76EBA7") or hex("C980F4"))
end
function M.icon(p,kind,x,y,w,h,color)
	local v=Instance.new("ViewportFrame")
	v.Name="Preview" v.BackgroundTransparency=1 v.Size=UDim2.fromScale(w,h) v.Position=UDim2.fromScale(x,y)
	v.Ambient=hex("B6B6CE") v.LightColor=hex("FFF8DC") v.LightDirection=Vector3.new(-.6,-1,-.55)
	local cam=Instance.new("Camera",v) cam.FieldOfView=32
	cam.CFrame=CFrame.lookAt(Vector3.new(2.6,2.4,4.6),Vector3.zero)
	v.CurrentCamera=cam v.Parent=p
	local function block(c,a,b,d,sx,sy,sz,rx,ry,rz,shape)
		local part=Instance.new("Part") part.Color=c part.Material=Enum.Material.SmoothPlastic
		part.Size=Vector3.new(sx,sy,sz) part.Anchored=true
		part.CFrame=CFrame.new(a,b,d)*CFrame.Angles(rx or 0,ry or 0,rz or 0)
		if shape then part.Shape=shape end
		part.Parent=v
	end
	if kind=="coil" then
		for i=0,35 do
			local t=i*math.pi/5
			block(color,.75*math.cos(t),i*.054-.95,.75*math.sin(t),.27,.25,.58,0,-t,0)
		end
	elseif kind=="Totem" then
		block(hex("A57551"),0,-.3,0,.4,1.65,.4)
		block(gold,0,-.96,0,1.15,.22,1.15)
		block(color,0,.69,0,1.1,1.1,1.1,0,0,.785)
	elseif kind=="Cloak" then
		for i=-2,2 do block(i%2==0 and color or color:Lerp(hex("331677"),.4),i*.32,0,-i*i*.06,.45,2,.56,0,0,i*.085) end
		block(gold,0,.7,.35,.42,.42,.14,0,0,.78)
	elseif kind=="MidasHand" then
		block(color,0,-.32,0,1.5,1.28,.6)
		for i=1,4 do block(color,(i-2.5)*.39,.6,0,.32,1.16-math.abs(i-2)*.14,.44) end
		block(color,-.86,-.1,0,.45,.87,.52,0,0,.68)
	elseif kind=="crate" then
		block(color:Lerp(hex("211728"),.73),0,0,0,1.8,1.8,1.8)
		for a=-1,1,2 do for b=-1,1,2 do
			block(color,a*.85,b*.85,0,.2,.2,1.9)
			block(color,a*.85,0,b*.85,.2,1.9,.2)
			block(color,0,a*.85,b*.85,1.9,.2,.2)
		end end
	elseif kind=="cash" then
		for i=-1,1 do
			block(i==1 and hex("76EB76") or hex("34C26A"),i%2*.1,i*.38,0,2.25,.33,1.3)
			block(gold,i%2*.1,i*.38,0,.4,.36,1.35)
		end
	elseif kind=="coins" then
		for i=-1,1 do for j=0,(i==0 and 5 or 2) do
			block(j%2==0 and gold or hex("FFA724"),i*.89,j*.28-.6,i==0 and -.42 or .25,.25,1.12,1.12,0,0,math.pi/2,Enum.PartType.Cylinder)
		end end
	elseif kind=="floor" then
		for a=-1,1,2 do for b=-1,1,2 do block(color,a*.58,0,b*.58,1.11,.58,1.11) end end
	elseif kind=="nugget" then
		block(color,0,0,0,1.6,1.42,1.56,.36,.2,.4)
		block(gold,.69,-.38,.2,.88,.86,.98,.18,.44,.28)
	elseif kind=="badge" then
		for i=0,3 do block(gold,0,0,0,1.65,1.65,.42,0,-.08,i*.39) end
		block(color,0,.08,.28,1.28,1.28,.6,.05,0,.785)
		block(white,0,.1,.62,.56,.56,.12,0,0,.785)
	else
		block(color,0,0,0,1.53,1.53,1.53,.61,0,.79)
		block(color:Lerp(white,.34),0,.41,0,1.47,.56,1.5,0,.3,0)
	end
	return v
end
-- Shared menu artwork. All icons are built locally, with no asset requests.
local Tween=game:GetService("TweenService")
local ink=hex("170F27")
local plum=hex("B97BFF")
local function edge(obj,color,width)
	local line=obj:FindFirstChildOfClass("UIStroke") or Instance.new("UIStroke",obj)
	line.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
	line.Color=color
	line.Thickness=width
	return line
end
local function animate(obj,seconds,style,goal)
	local anim=Tween:Create(obj,TweenInfo.new(seconds,style,Enum.EasingDirection.Out),goal)
	anim:Play()
	return anim
end

function M.press(b)
	if b:FindFirstChildOfClass("UIScale") then return end
	local scale=Instance.new("UIScale",b)
	local down=false
	local function release()
		if not down then return end
		down=false
		animate(scale,.17,Enum.EasingStyle.Back,{Scale=1})
	end
	b.InputBegan:Connect(function(input)
		local kind=input.UserInputType
		if kind==Enum.UserInputType.MouseButton1 or kind==Enum.UserInputType.Touch or input.KeyCode==Enum.KeyCode.ButtonA then
			down=true
			animate(scale,.08,Enum.EasingStyle.Quad,{Scale=.94})
		end
	end)
	b.InputEnded:Connect(release)
	b.MouseLeave:Connect(release)
	b.Activated:Connect(release)
	b:GetPropertyChangedSignal("Visible"):Connect(release)
end

local function symbol(parent,key,small)
	local art=Instance.new("Frame")
	art.Name="Icon"
	art.BackgroundTransparency=1
	art.AnchorPoint=Vector2.new(.5,.5)
	art.Size=UDim2.fromOffset(28,28)
	art.Position=UDim2.new(0,small and 16 or 21,.5,0)
	art.Parent=parent
	if small then Instance.new("UIScale",art).Scale=.75 end
	local function shape(x,y,w,h,r,c,angle,border)
		local f=Instance.new("Frame")
		f.AnchorPoint=Vector2.new(.5,.5)
		f.Position=UDim2.fromOffset(x,y)
		f.Size=UDim2.fromOffset(w,h)
		f.BackgroundColor3=hex(c)
		f.BorderSizePixel=0
		f.Rotation=angle or 0
		M.round(f,r)
		if border~=false then edge(f,ink,1.7) end
		f.Parent=art
	end
	if key=="Gem Index" or key=="Gems" then
		shape(14,14,18,18,4,"17BFFF",45)
		shape(13,11,12,12,3,"6CFAFF",45,false)
		shape(10,9,7,3,2,"FFFFFF",-45,false)
	elseif key=="Shop" or key=="Walls" then
		shape(14,17,21,17,4,"FF8856")
		shape(14,9,19,19,3,"FF5255",45)
		shape(14,18,19,14,2,"FFBA64",0,false)
		shape(14,20,7,10,2,"7A4134")
	elseif key=="Store" or key=="Gamepasses" then
		shape(14,14,22,22,4,"64E8A1",16)
		shape(14,14,9,9,1,"214B49",16)
		shape(11,5,11,2,1,"D0FFE9",16,false)
	elseif key=="Backpack" or key=="Starter" then
		shape(14,6,11,8,4,"FFCD57")
		shape(14,15,21,22,6,"FE8756")
		shape(14,19,17,9,3,"FFD654")
		shape(14,16,5,6,1,"FFFCDE")
	elseif key=="Quests" then
		shape(14,15,19,23,3,"FFF4CD",-7)
		shape(13,4,10,5,2,"FF965C",-7)
		shape(11,17,9,4,2,"168B6D",45,false)
		shape(17,15,13,4,2,"168B6D",-50,false)
	elseif key=="Titles" then
		for i=-1,1 do shape(14+i*8,13,8,16,3,"FFCA31",i*20) end
		shape(14,20,24,8,3,"FFD649")
		shape(14,18,6,6,2,"F0497A",45)
	elseif key=="Achievements" or key=="Donate" then
		shape(9,20,8,14,1,"EF4670",22)
		shape(19,20,8,14,1,"EF4670",-22)
		shape(14,11,19,19,10,"FFB22A")
		shape(14,11,10,10,2,"FFF5A4",45,false)
	elseif key=="Music" then
		shape(10,13,4,16,2,"F4F7FF")
		shape(22,10,4,16,2,"F4F7FF")
		shape(16,6,16,6,2,"9EEBFF",-12)
		shape(7,21,11,8,4,"F4F7FF",-17)
		shape(19,18,11,8,4,"F4F7FF",-17)
	elseif key=="Friends" then
		shape(20,18,14,11,5,"B994FF")
		shape(20,8,10,10,5,"FFE3CD")
		shape(9,20,16,11,5,"57CEFF")
		shape(9,10,12,12,6,"FFD276")
	elseif key=="AutoOpen" then
		shape(14,7,22,9,3,"FCA645",-12)
		shape(14,18,24,14,3,"D47B35")
		shape(14,14,24,5,1,"FFDB5C")
		shape(14,17,7,8,2,"FFF2AC")
	elseif key=="Admin" then
		shape(13,16,6,23,2,"FFB14B",38)
		shape(17,9,20,10,2,"C8E6FF",38)
		shape(13,6,4,9,1,"FFFFFF",38,false)
	elseif key=="Rewards" then
		shape(9,6,10,7,3,"FFD53B",27)
		shape(19,6,10,7,3,"FFD53B",-27)
		shape(14,18,21,15,2,"FF556E")
		shape(14,11,25,6,2,"FF839F")
		shape(14,17,6,17,1,"FFEB62")
	elseif key=="More" then
		for i=0,2 do shape(5+i*9,14,6,6,3,"FFFFFF") end
	elseif key=="Stats" or key=="Floors" then
		for i,c in ipairs({"49E1F7","A784FF","8EEF80"}) do
			shape(8*i-2,24-i*3,7,6*i+2,2,c)
		end
	elseif key=="Settings" then
		for i=0,3 do shape(14,14,24,8,2,"BCD5FF",i*45) end
		shape(14,14,19,19,10,"BCD5FF",0,false)
		shape(14,14,9,9,5,"564388")
	elseif key=="Money" then
		for i=0,2 do shape(14,21-i*7,21,7,3,"FFCB30",-8) end
	elseif key=="Potions" or key=="Lights" then
		shape(14,7,9,12,2,"CBF6FF")
		shape(14,4,13,5,2,"FFB843")
		shape(14,18,20,17,8,"F25CBB")
		shape(10,15,7,3,2,"FFFFFF",-35,false)
	else
		shape(14,14,19,19,4,"E69BFF",45)
	end
end

function M.menuButton(b,key,small)
	M.round(b,small and 10 or 12)
	edge(b,ink,2.5)
	b.AutoButtonColor=false
	b.BackgroundColor3=white
	local paint=Instance.new("UIGradient",b)
	paint.Name="Paint"
	paint.Rotation=90
	local title=M.text(b,b.Text,0,0,1,1,small and 16 or 20,white,Enum.TextXAlignment.Center)
	title.Name="Title"
	title.Font=Enum.Font.FredokaOne
	title.Position=UDim2.fromOffset(small and 30 or 37,0)
	title.Size=UDim2.new(1,small and -36 or -44,1,0)
	b.TextTransparency=1
	symbol(b,key,small)
	M.press(b)
end

local function paintButton(b,top,bottom,darkText)
	b.Paint.Color=ColorSequence.new({
		ColorSequenceKeypoint.new(0,top:Lerp(white,.3)),ColorSequenceKeypoint.new(.1,top),
		ColorSequenceKeypoint.new(.82,bottom),ColorSequenceKeypoint.new(1,bottom:Lerp(ink,.27))})
	b.Title.TextColor3=darkText and ink or white
	b.Title.TextStrokeColor3=ink
	b.Title.TextStrokeTransparency=darkText and 1 or .42
end

function M.select(b,active,shop)
	local bright=shop and hex("FFF37B") or hex("DA9BFF")
	local shade=shop and hex("FF9B1C") or hex("8843EE")
	local top=active and bright or hex("5D537B")
	local bottom=active and shade or hex("332D49")
	paintButton(b,top,bottom,active and shop)
end

-- Quick controls keep their original Text so other HUD scripts can still
-- read the toggle state and the number of unclaimed rewards.
local hudColors={
	Titles={"8BE8FF","3D79F0"},
	Music={"58DAFF","247FCB"},
	Friends={"78E4C0","198574"},
	AutoOpen={"FFBB61","D66627"},
	Admin={"FF8290","DA304D"},
	Rewards={"FFF179","FFA01D"},
	More={"ADA7FF","6064CA"},
}
function M.hudButton(b,key)
	local small=key~="Titles" and key~="More"
	M.menuButton(b,key,small)
	local title=b.Title
	-- These fixed-width HUD controls stay on one line even with a state badge.
	title.TextScaled=false
	title.TextWrapped=false
	title.TextSize=key=="AutoOpen" and 13 or key=="Friends" and 14 or small and 16 or 18
	local badge=M.text(b,"",0,0,0,0,12,white,Enum.TextXAlignment.Center)
	badge.Name="Status"
	badge.AnchorPoint=Vector2.new(1,.5)
	badge.Position=UDim2.new(1,-6,.5,0)
	badge.Size=UDim2.fromOffset(29,19)
	badge.BackgroundTransparency=0
	badge.BackgroundColor3=ink
	badge.Font=Enum.Font.FredokaOne
	M.round(badge,7)
	local function update()
		local name,state=b.Text:match("^(.-): (%u+)$")
		local count=b.Text:match("•%s*(%d+)$")
		badge.Visible=state~=nil or count~=nil
		badge.Text=state or count or ""
		badge.TextColor3=state=="ON" and hex("83FFD0") or state=="OFF" and hex("FFB7C0") or gold
		title.Text=name or b.Text:gsub("%s*•%s*%d+$","")
		title.Size=UDim2.new(1,-title.Position.X.Offset-(badge.Visible and 38 or 6),1,0)
		local palette=hudColors[key]
		local top,bottom=hex(palette[1]),hex(palette[2])
		if state=="OFF" then top,bottom=hex("776D96"),hex("41395C") end
		paintButton(b,top,bottom,key=="Rewards")
	end
	b:GetPropertyChangedSignal("Text"):Connect(update)
	update()
end

function M.shell(panel,group)
	local shop=group=="Shop"
	local accent=shop and gold or plum
	M.round(panel,19)
	M.tint(panel,shop and hex("62401F") or hex("55258A"),hex("221832"),85)
	panel.BackgroundTransparency=0
	edge(panel,accent,4)
	local header=panel:FindFirstChild("MenuTitle")
	if not header then
		header=M.text(panel,"",0,0,0,0,27,accent,Enum.TextXAlignment.Center)
		header.Name="MenuTitle"
		header.Font=Enum.Font.FredokaOne
		header.TextStrokeTransparency=.12
		header.TextStrokeColor3=ink
		header.Position=UDim2.fromOffset(10,10)
		header.Size=UDim2.fromOffset(139,42)
	end
	header.TextColor3=accent
	header.Text=group=="Prestige" and "" or shop and "SHOP" or "MY STUFF"
end

function M.animateMenu(panel)
	local function button(b)
		if not b:IsA("GuiButton") then return end
		M.press(b)
		if b:IsA("TextButton") and b.BackgroundTransparency<.5 and not b:FindFirstChild("Paint") and not b:FindFirstChildOfClass("UIGradient") then
			if not b:FindFirstChildOfClass("UIStroke") then edge(b,ink,2) end
			local g=Instance.new("UIGradient",b)
			g.Rotation=90
			g.Color=ColorSequence.new(Color3.new(1,1,1),hex("D4CCEB"))
		end
	end
	for _,v in ipairs(panel:GetDescendants()) do button(v) end
	panel.DescendantAdded:Connect(button)
	panel:GetPropertyChangedSignal("Visible"):Connect(function()
		if panel.Visible then
			panel.Position=UDim2.fromScale(.5,.56)
			animate(panel,.29,Enum.EasingStyle.Back,{Position=UDim2.fromScale(.5,.5)})
		end
	end)
end

function M.shine(card)
	local film=Instance.new("Frame")
	film.Name="Shine"
	film.Size=UDim2.fromScale(1,1)
	film.BackgroundColor3=Color3.new(1,1,1)
	film.BorderSizePixel=0
	film.Active=false
	M.round(film,10)
	local g=Instance.new("UIGradient",film)
	g.Rotation=20
	g.Transparency=NumberSequence.new({
		NumberSequenceKeypoint.new(0,1),NumberSequenceKeypoint.new(.36,1),
		NumberSequenceKeypoint.new(.5,.79),NumberSequenceKeypoint.new(.64,1),NumberSequenceKeypoint.new(1,1)})
	g.Offset=Vector2.new(-1,0)
	film.Parent=card
	local shine=Tween:Create(g,TweenInfo.new(3.2,Enum.EasingStyle.Sine,Enum.EasingDirection.InOut,-1,false,2.6),{Offset=Vector2.new(1,0)})
	shine:Play()
	film.Destroying:Once(function() shine:Cancel() end)
end

-- Shared, non-interactive HUD notices below the event title and timer.
local stack,sequence=nil,0
function M.notice(message,color,duration,key,urgent)
	if not stack or not stack.Parent then
		local gui=Instance.new("ScreenGui")
		gui.Name="GameNotices"
		gui.ResetOnSpawn=false
		gui.DisplayOrder=75
		gui.Parent=game.Players.LocalPlayer:WaitForChild("PlayerGui")
		stack=Instance.new("Frame")
		stack.Name="Messages"
		stack.BackgroundTransparency=1
		stack.AnchorPoint=Vector2.new(.5,0)
		stack.Position=UDim2.new(.5,0,0,106)
		stack.Size=UDim2.new(.86,0,0,0)
		stack.AutomaticSize=Enum.AutomaticSize.Y
		local limit=Instance.new("UISizeConstraint",stack)
		limit.MaxSize=Vector2.new(640,1000)
		local list=Instance.new("UIListLayout",stack)
		list.HorizontalAlignment=Enum.HorizontalAlignment.Center
		list.SortOrder=Enum.SortOrder.LayoutOrder
		list.Padding=UDim.new(0,4)
		stack.Parent=gui
		local screens=gui.Parent
		local bound={}
		local function place()
			local top=math.huge
			for panel,screen in pairs(bound) do
				if panel.Parent and screen.Enabled and panel.Visible then
					top=math.min(top,panel.AbsolutePosition.Y)
				end
			end
			local compact=top<math.huge
			stack.Position=UDim2.new(.5,0,0,compact and 2 or 106)
			local rows={}
			for _,child in ipairs(stack:GetChildren()) do
				if child:IsA("TextLabel") then table.insert(rows,child) end
			end
			table.sort(rows,function(a,b)
				if (a.LayoutOrder<0)~=(b.LayoutOrder<0) then return a.LayoutOrder<0 end
				return a.LayoutOrder>b.LayoutOrder
			end)
			local used=0
			for i,row in ipairs(rows) do
				local height=math.max(24,row.AbsoluteSize.Y)+4
				row.Visible=i==1 or used+height<=top-3
				if row.Visible then used+=height end
			end
		end
		local panels={GemIndexUI={Panel=true},AdminPanel={Panel=true},RewardsUI={Frame=true,DailyRewards=true},CollectorUI={Collector=true},CashShopUI={Frame=true},GearShopUI={Frame=true}}
		local function watch(panel)
			local screen=panel.Parent
			if not screen or not screen:IsA("ScreenGui") or not panel:IsA("Frame") then return end
			local names=panels[screen.Name]
			if not names or not names[panel.Name] or bound[panel] then return end
			bound[panel]=screen
			panel:GetPropertyChangedSignal("Visible"):Connect(place)
			panel:GetPropertyChangedSignal("AbsolutePosition"):Connect(place)
			local connection=screen:GetPropertyChangedSignal("Enabled"):Connect(place)
			panel.Destroying:Connect(function() connection:Disconnect() bound[panel]=nil task.defer(place) end)
			place()
		end
		for _,screen in ipairs(screens:GetChildren()) do
			if panels[screen.Name] then for _,child in ipairs(screen:GetChildren()) do watch(child) end end
		end
		screens.DescendantAdded:Connect(watch)
		stack.ChildAdded:Connect(function(row)
			if row:IsA("TextLabel") then row:GetPropertyChangedSignal("AbsoluteSize"):Connect(place) end
			task.defer(place)
		end)
		stack.ChildRemoved:Connect(place)
	end
	if key then
		local previous=stack:FindFirstChild(key)
		if previous then previous:Destroy() end
	end
	local count,oldest=0,nil
	for _,row in ipairs(stack:GetChildren()) do
		if row:IsA("TextLabel") and row.LayoutOrder>=0 then
			count+=1
			if not oldest or row.LayoutOrder<oldest.LayoutOrder then oldest=row end
		end
	end
	if not urgent and count>=4 then oldest:Destroy() end
	sequence+=1
	local row=Instance.new("TextLabel")
	row.Name=key or "Notice"
	row.LayoutOrder=urgent and -sequence or sequence
	row.BackgroundTransparency=1
	row.Text=tostring(message)
	row.TextColor3=color or white
	row.Font=Enum.Font.GothamBlack
	row.TextSize=urgent and 20 or 17
	row.TextWrapped=true
	row.Size=UDim2.new(1,0,0,24)
	row.AutomaticSize=Enum.AutomaticSize.Y
	local outline=Instance.new("UIStroke")
	outline.ApplyStrokeMode=Enum.ApplyStrokeMode.Contextual
	outline.Color=hex("161221")
	outline.Thickness=1.8
	outline.Parent=row
	row.Parent=stack
	if not urgent then
		task.delay(math.max(.1,duration-.3),function()
			if not row.Parent then return end
			local tween=game:GetService("TweenService")
			tween:Create(row,TweenInfo.new(.3),{TextTransparency=1}):Play()
			tween:Create(outline,TweenInfo.new(.3),{Transparency=1}):Play()
		end)
	end
	game:GetService("Debris"):AddItem(row,duration)
	return row
end
return M
