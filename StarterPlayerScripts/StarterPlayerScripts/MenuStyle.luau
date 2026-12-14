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