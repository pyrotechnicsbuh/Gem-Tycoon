return function(page,remote,money,M)
	local hex=Color3.fromHex
	local white,gold,muted=M.white,M.gold,M.muted
	local green,red,purple=hex("7EEAA9"),hex("FF8895"),hex("C592FF")
	local center,right=Enum.TextXAlignment.Center,Enum.TextXAlignment.Right
	local wrap=M.box(page,"PrestigeContent",.015,.022,.97,.956)
	wrap.BackgroundTransparency=1
	local hero=M.box(wrap,"Header",0,0,1,.177)
	M.tint(hero,hex("642AA1"),hex("2B203B"),4)
	M.icon(hero,"badge",.005,.01,.105,.98,purple)
	local title=M.text(hero,"PRESTIGE",.115,.075,.78,.5,34)
	local mult=M.text(hero,"",.116,.56,.77,.32,19,green)
	local left=M.box(wrap,"Requirements",0,.202,.493,.478)
	local rewards=M.box(wrap,"Rewards",.507,.202,.493,.478)
	M.text(left,"REQUIREMENTS",.036,.025,.91,.14,20,gold)
	local headline=M.text(rewards,"REWARDS",.036,.025,.91,.14,20,gold)
	local cash=M.card(M.box(left,"Cash",.029,.184,.942,.26),green)
	M.icon(cash,"cash",0,0,.16,1)
	local total=M.text(cash,"",.166,.08,.79,.43,18)
	local rail=M.box(cash,"Track",.166,.62,.785,.19,hex("181520"))
	local fill=M.box(rail,"Progress",0,0,0,1)
	M.bar(fill,true)
	local needs=M.box(left,"Gems",.029,.479,.942,.39)
	needs.BackgroundTransparency=1
	M.text(left,"On stands or in your backpack",.025,.878,.95,.1,14,muted,center)
	local items=M.box(rewards,"Items",.029,.184,.942,.765)
	items.BackgroundTransparency=1
	local rules=M.box(wrap,"Rules",0,.702,1,.129,hex("242130"))
	M.text(rules,"RESETS",.02,.08,.104,.38,16,red)
	M.text(rules,"Cash, stand and backpack gems, workbench and stashed crates, and stands or benches bought with Gems",.133,.08,.85,.38,16)
	M.text(rules,"KEEPS",.02,.53,.104,.38,16,green)
	M.text(rules,"Gems, cosmetics, titles, stash slots and Robux purchases",.133,.53,.85,.38,16)
	local button=Instance.new("TextButton",wrap)
	button.Name="Advance" button.Position=UDim2.fromScale(.28,.851) button.Size=UDim2.fromScale(.44,.098)
	button.Font=Enum.Font.GothamBlack button.TextColor3=white button.Text="Loading…" M.fit(button,22) M.round(button,12)
	button.BackgroundColor3=hex("733CAD")
	local note=M.text(wrap,"",.01,.954,.98,.046,15,muted,center)
	local last,ready,amount
	local function show(data)
		if not data then return end
		local nextLevel=data.Level+1
		title.Text="PRESTIGE  "..data.Level.."   →   "..nextLevel
		mult.Text="Cash multiplier    "..data.Mult.."×   →   "..data.NextMult.."×"
		headline.Text="PRESTIGE "..nextLevel.." REWARDS"
		local have=data.AvailableCash or 0
		amount="$"..money(data.NextCost)
		total.Text="$"..money(have).."  /  "..amount
		fill.Size=UDim2.fromScale(math.clamp(have/data.NextCost,0,1),1)
		fill.Visible=have>0
		ready=have>=data.NextCost
		local key=data.Level..table.concat(data.Unlocks,"|")
		for _,req in ipairs(data.Requirements) do
			key..=req.Name..tostring(req.Have)
			ready=ready and req.Have
		end
		button.Text="PRESTIGE "..nextLevel.."    •    "..amount
		button.BackgroundColor3=ready and hex("9142DE") or hex("514060")
		button.AutoButtonColor=ready
		if last==key then return end
		last=key
		needs:ClearAllChildren() items:ClearAllChildren()
		if #data.Requirements==0 then M.text(needs,"No gems required",0,0,1,1,18,green,center) end
		for i,req in ipairs(data.Requirements) do
			local h=1/#data.Requirements
			local row=M.card(M.box(needs,"Item",0,(i-1)*h,1,h-.055),req.Have and green or purple)
			local icon=M.icon(row,req.Name=="Gold Nugget" and "nugget" or "gem",0,0,.16,1,hex(req.Color or "51DDFF"))
			M.text(row,req.Name,.166,.12,.55,.76,18)
			M.text(row,req.Have and "Ready" or "Missing",.72,.12,.235,.76,16,req.Have and green or red,right)
		end
		local list={data.NextMult.."× Cash",table.unpack(data.Unlocks)}
		local rows=math.max(2,math.ceil(#list/2))
		for i,name in ipairs(list) do
			local col=(i-1)%2
			local row=math.floor((i-1)/2)
			local tile=M.card(M.box(items,"Unlock",col*.51,row/rows,.49,1/rows-.035),({green,hex("54C9FF"),gold})[i] or purple)
			local kind=({"cash","gem","coins"})[i] or (name:find("Floor") and "floor" or "badge")
			M.icon(tile,kind,.27,0,.46,.61,i==2 and hex("44CFFF") or hex("AB64EE"))
			local caption=M.text(tile,name,.04,.57,.92,.37,17,white,center)
			caption.TextWrapped=true
		end
	end
	return show,button,note,function() return ready end
end