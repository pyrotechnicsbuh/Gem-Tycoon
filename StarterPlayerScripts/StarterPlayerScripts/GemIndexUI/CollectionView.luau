-- Gem Index. Only the selected crate has live ViewportFrames.
return function(page, panel, catalogValue, remote, formatMoney, formatTime, M)
	local hex = Color3.fromHex
	local white, muted, gold = hex("F8F5FF"),hex("B8B3CC"),hex("FFD250")
	local palette = {Common="CBC9DB", Uncommon="7DE397", Rare="72BCFF", Epic="C592FF",
		Legendary="FFCD55", Exotic="FF99DD", Mini="FFD250", Secret="FF96CA", Mega="FF767E", Ultra="7AF4FF"}
	local function chance(n)
		-- Below 0.1%: "1 in 2,500" (a percentage needs too many decimals to read)
		if n>0 and n<.001 then
			local count=tostring(math.floor(1/n+.5)):reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,","")
			return "1 in "..count
		end
		return string.format("%.2f",n*100):gsub("0+$",""):gsub("%.$","").."%"
	end
	local function box(parent,name,x,y,w,h,color,kind,radius)
		local f=Instance.new(kind or "Frame")
		f.Name=name
		f.BackgroundColor3=color
		f.BorderSizePixel=0
		f.Position=UDim2.fromOffset(x,y)
		f.Size=UDim2.fromOffset(w,h)
		if f:IsA("TextButton") then f.Text="" end
		local c=Instance.new("UICorner")
		c.CornerRadius=UDim.new(0,radius or 10)
		c.Parent=f
		f.Parent=parent
		return f
	end
	local center,right=Enum.TextXAlignment.Center,Enum.TextXAlignment.Right
	local function text(parent,x,y,w,h,str,color,size,align)
		local t=Instance.new("TextLabel")
		t.BackgroundTransparency=1
		t.Position=UDim2.fromOffset(x,y)
		t.Size=UDim2.fromOffset(w,h)
		t.Text=str
		t.TextColor3=color
		t.TextScaled=true
		t.Font=size>=16 and Enum.Font.GothamBlack or Enum.Font.GothamBold
		t.TextXAlignment=align or Enum.TextXAlignment.Left
		local limit=Instance.new("UITextSizeConstraint")
		limit.MaxTextSize=size
		limit.Parent=t
		t.Parent=parent
		return t
	end
	local function gradient(f,a,b,angle)
		local g=Instance.new("UIGradient")
		g.Color=ColorSequence.new(a,b)
		g.Rotation=angle
		g.Parent=f
	end
	local function scroll(parent,name)
		local f=Instance.new("ScrollingFrame")
		f.Name=name
		f.BackgroundTransparency=1
		f.BorderSizePixel=0
		f.ScrollingDirection=Enum.ScrollingDirection.Y
		f.ScrollBarThickness=4
		f.ScrollBarImageColor3=gold
		f.CanvasSize=UDim2.new()
		f.Parent=parent
		return f
	end
	local function model(parent,parts,x,y,w,h)
		if not parts or #parts==0 then return end
		local vp=Instance.new("ViewportFrame")
		vp.BackgroundTransparency=1
		vp.Position=UDim2.fromOffset(x,y)
		vp.Size=UDim2.fromOffset(w,h)
		vp.Ambient=hex("EAE4FF")
		vp.LightColor=Color3.new(1,1,1)
		local m=Instance.new("Model")
		for _,d in parts do
			local p=Instance.new(d[1])
			if d[7] then p.Shape=d[7] end
			if d[8] then Instance.new("SpecialMesh",p).MeshType=Enum.MeshType.Sphere end
			p.Anchored=true
			p.Size,p.CFrame,p.Color,p.Material,p.Transparency=d[2],d[3],d[4],d[5],d[6]
			p.Parent=m
		end
		m.Parent=vp
		local cf,size=m:GetBoundingBox()
		local cam=Instance.new("Camera")
		cam.FieldOfView=32
		cam.CFrame=CFrame.lookAt(cf.Position+Vector3.new(.45,.32,1).Unit*size.Magnitude*1.52,cf.Position)
		cam.Parent=vp
		vp.CurrentCamera=cam
		vp.Parent=parent
	end

	local side=box(page,"Crates",12,62,193,539,hex("242130"))
	text(side,15,7,130,29,"CRATES",gold,15)
	local nav=scroll(side,"CrateList")
	nav.Position=UDim2.fromOffset(0,39)
	nav.Size=UDim2.new(1,0,1,-42)
	local body=scroll(page,"Collection")
	local catalog,state,selected=nil,nil,1
	local meshes,loading={},{}
	local version=0
	local function visible() return page.Visible and panel.Visible end
	local function progress(i)
		local count,total=0,0
		for j,item in ipairs(catalog.Crates[i].Items) do
			if item.Tier~="Exotic" then
				total+=1
				if state.found[i][j] then count+=1 end
			end
		end
		return count,total
	end
	local function accent(crate)
		if crate.Name=="Mythic" then return hex("FF80BC") end
		if crate.Name=="Blood Moon" then return hex("FF626E") end
		return hex(crate.Color)
	end
	local function render(reset)
		if not visible() or not catalog or not state then return end
		local scale=panel:FindFirstChildOfClass("UIScale")
		local inner=page:FindFirstChildOfClass("UIScale")
		local width=math.floor(page.AbsoluteSize.X/((scale and scale.Scale or 1)*(inner and inner.Scale or 1)))
		if width<300 then return end
		local sidebar=math.clamp(math.floor(width*.173),139,193)
		side.Size=UDim2.new(0,sidebar,1,-74)
		body.Position=UDim2.fromOffset(sidebar+25,62)
		body.Size=UDim2.new(1,-sidebar-37,1,-74)
		local w=width-sidebar-43
		local christmas=workspace:GetAttribute("Christmas2026")==true
		if not christmas and catalog.Crates[selected].Event=="Christmas 2026" then
			selected=1
			reset=true
		end
		local i=selected
		local crate=catalog.Crates[i]
		local tint=accent(crate)
		local order={}
		for k,entry in ipairs(catalog.Crates) do
			if christmas or entry.Event~="Christmas 2026" then table.insert(order,k) end
		end
		table.sort(order,function(a,b)
			return a+(catalog.Crates[a].Event and 100 or 0)<b+(catalog.Crates[b].Event and 100 or 0)
		end)
		nav:ClearAllChildren()
		for position,k in ipairs(order) do
			local c=catalog.Crates[k]
			local color=accent(c)
			local count,total=progress(k)
			local btn=box(nav,c.Name,7,(position-1)*41,sidebar-14,36,
				k==i and hex("242130"):Lerp(color,.24) or hex("242130"),"TextButton",8)
			box(btn,"Marker",10,13,10,10,color,"Frame",3).Rotation=45
			local nameLabel=text(btn,30,0,sidebar-94,36,c.Name,k==i and color or white,14)
			if c.Merchant or c.FullName then nameLabel.TextWrapped=true end
			text(btn,sidebar-62,0,40,36,count.."/"..total,k==i and color or muted,13,right)
			btn.Activated:Connect(function()
				selected=k
				render(true)
			end)
		end
		nav.CanvasSize=UDim2.fromOffset(0,#order*41)
		body:ClearAllChildren()
		if reset then body.CanvasPosition=Vector2.zero end
		local count,total=progress(i)
		local hero=box(body,"Header",0,0,w,90,Color3.new(1,1,1))
		gradient(hero,hex("27162D"):Lerp(tint,.25),hex("2B203B"),0)
		local bar=math.floor(w*.31)
		local left=w<520 and 12 or 95
		local tw=w-left-bar-40
		text(hero,left,7,tw,33,string.upper(crate.Name)..((crate.Merchant or crate.FullName) and "" or " CRATE"),tint,25)
		local sum=0
		for _,c in ipairs(catalog.Crates) do sum+=c.Weight end
		local source=crate.Merchant and "The Collector • Standard + Golden" or crate.Event and (crate.Event.." only") or (crate.Weight>0 and chance(crate.Weight/sum).." drop" or (crate.Name=="Ancient" and "Buried" or "Special drop"))
		text(hero,left,38,tw,20,state.luck.."× luck  •  "..formatTime(crate.UnboxTime).." unbox    •    "..source,muted,14)
		local complete=state.claimed[i] or (total>0 and count==total)
		local reward=complete and "Collection complete!" or "Complete for "..formatMoney(state.rewards[i] or crate.CollectionReward).." Gems"
		text(hero,left,58,tw,23,reward,complete and hex("7EEAA9") or white,14)
		text(hero,w-bar-22,15,bar,28,count.." / "..total.." collected",white,17,right)
		box(hero,"Track",w-bar-22,55,bar,10,hex("151320"),"Frame",5)
		if count>0 then box(hero,"Progress",w-bar-22,55,bar*count/total,10,tint,"Frame",5) end

		local mesh=meshes[i]
		if mesh and w>=520 then model(hero,mesh.crate,4,4,86,82) end
		local cols=math.clamp(math.floor((w+10)/172),1,4)
		local cw=math.floor((w+10)/cols)-10
		for j,item in ipairs(crate.Items) do
			local x=((j-1)%cols)*(cw+10)
			local y=103+math.floor((j-1)/cols)*160
			local tier=item.Tier or crate.Name
			local color=palette[tier] and hex(palette[tier]) or tint
			local known=state.found[i][j]
			local f=box(body,"Gem"..j,x,y,cw,149,Color3.new(1,1,1))
			gradient(f,hex("252131"):Lerp(color,.15),hex("252131"),90)
			if tier~="Common" and tier~="Uncommon" then M.shine(f) end
			text(f,10,4,cw-86,22,tier=="Exotic" and "EXOTIC • BONUS" or tier:upper(),color,12)
			text(f,cw-76,4,66,22,chance(state.odds[i].items[j]),white,13,right)
			if known and mesh then
				model(f,mesh.gems[j],(cw-108)/2,23,108,76)
			else
				text(f,0,25,cw,68,known and "◆" or "?",known and hex(item.Color) or muted,42,center)
			end
			text(f,6,96,cw-12,25,known and item.Name or "???",white,17,center)
			text(f,4,120,cw-8,22,known and "$"..formatMoney(item.Income).."/s" or "Undiscovered",
				known and hex("7EEAA9") or muted,14,center)
		end
		local y=103+math.ceil(#crate.Items/cols)*160
		if #crate.Secrets>0 then
			local active=state.bonuses and state.bonuses[i]==1.1
			text(body,1,y-4,w-2,33,active and "SECRET GEMS    •    1.1× Luck active" or "SECRET GEMS    •    Complete this crate for 1.1× Luck",active and hex("7EEAA9") or gold,15)
			y+=33
			local n=math.clamp(math.floor((w+10)/228),1,math.min(3,#crate.Secrets))
			local sw=math.floor((w+10)/n)-10
			for j,secret in ipairs(crate.Secrets) do
				local f=box(body,"Secret"..j,((j-1)%n)*(sw+10),y+math.floor((j-1)/n)*92,sw,82,hex("2D253A"))
				local kind=secret.Kind
				M.shine(f)
				local name=state.secrets[i][j]
				text(f,12,6,sw-100,20,kind=="Secret" and "SECRET" or kind:upper().." SECRET",hex(palette[kind] or "FFFFFF"),12)
				text(f,sw-85,6,73,20,chance(state.odds[i].secrets[j]),muted,12,right)
				if name then text(f,12,25,sw-24,24,name,white,16) end
				local hint=text(f,12,name and 49 or 27,sw-24,name and 27 or 45,secret.Hint,name and muted or white,15)
				hint.TextWrapped=true
			end
			y+=math.ceil(#crate.Secrets/n)*92-10
		end
		body.CanvasSize=UDim2.fromOffset(0,y)
		if not mesh and not loading[i] then
			loading[i]=true
			task.spawn(function()
				for attempt=1,2 do
					local ok,data=pcall(function() return remote:InvokeServer("IndexModels",i) end)
					if ok and data then meshes[i]=data break end
					if not visible() or selected~=i then break end
					task.wait(.18)
				end
				loading[i]=nil
				if meshes[i] and selected==i and visible() then render(false) end
			end)
		end
	end
	local function refresh()
		version+=1
		local token=version
		if not visible() then body:ClearAllChildren() return end
		local ok,data=pcall(function() return game:GetService("HttpService"):JSONDecode(catalogValue.Value) end)
		if not ok then return end
		catalog=data
		if not catalog.Crates[selected] then selected=1 end
		local success,collection=pcall(function() return remote:InvokeServer("Collection") end)
		if token~=version or not visible() then return end
		if success and collection and collection.ok then
			state=collection
			render(true)
		else
			body.Size=UDim2.new(1,-240,1,-74)
			body.Position=UDim2.fromOffset(220,62)
			body:ClearAllChildren()
			text(body,0,0,260,50,"Loading collection...",muted,16)
			task.delay(2,function() if token==version then refresh() end end)
		end
	end
	page:GetPropertyChangedSignal("Visible"):Connect(refresh)
	workspace:GetAttributeChangedSignal("Christmas2026"):Connect(function()
		render(false)
		refresh()
	end)
	panel:GetPropertyChangedSignal("Visible"):Connect(refresh)
	page:GetPropertyChangedSignal("AbsoluteSize"):Connect(function() task.defer(render,false) end)
	catalogValue.Changed:Connect(function() table.clear(meshes) refresh() end)
	task.defer(refresh)
end
