local Merchant={}
local specials={
	{300,"Spins","5 Wheel Spins",15000,"Adds five extra spins at the wheel."},
	{200,"Super","Super Luck",20000,"+2× luck for 1 hour."},
	{150,"Instant","3 Instant Unboxes",25000,"Use the Instant prompt on a timed bench."},
	{120,"Decor","Collector cosmetic",40000,"Permanent. Equip from your base shop."},
	{100,"Ancient","Ancient Crate",75000,"Delivered straight to your base.",{11}},
	{40,"Seasonal","Seasonal Bundle",19999,"Snow, Blood Moon and High Noon.",{8,7,10}},
	{35,"Catalyst","Mutation Catalyst",100000,"One attempt to add a mutation. Existing ones stay."},
	{35,"Golden","Golden Collector’s Cache",75000,"Guaranteed Golden • 10 min base time.",{14}},
	{20,"Divine","Divine Crate",250000,"Delivered straight to your base.",{12}},
}
local potions={{"Luck","Luck","1.5× pass luck"},{"Speed","Unbox Speed","+25% unbox speed"},{"RMutation","Mutation","2× mutation chance"},{"Clover","Lucky Charm","10% base Lucky chance"}}
local decoration={"Path_Collector","Lamp_Collector","Tower_Collector"}
local eventTiers={7,8,10}
local function offer(id,name,price,n,info,crates)
	return {id=id,name=name,price=price,left=n,info=info,crates=crates}
end
function Merchant.generate(api,user,epoch,owned)
	-- The same player sees the same stock on every server through this UTC half-hour.
	local rng=Random.new((user%2147483647+epoch*104729)%2147483647)
	local roll=rng:NextInteger(1,100)
	local qty=roll<=30 and 0 or roll<=75 and 1 or roll<=95 and 2 or 3
	local event=eventTiers[rng:NextInteger(1,3)]
	local list={
		offer("Cache","Collector’s Cache",25000,qty,"10 min base time • No Gem payout.",{13}),
		offer("Event",api.tiers[event].Name.." Crate",7500,rng:NextInteger(0,1),"An event crate, even out of season.",{event})
	}
	local options=table.clone(potions)
	for i=3,4 do
		local item=table.remove(options,rng:NextInteger(1,#options))
		list[i]=offer(item[1],item[2],2500,rng:NextInteger(1,4),item[3].." • 30 min each. Time stacks.")
	end
	local available={}
	for _,id in ipairs(decoration) do if not owned[id] then table.insert(available,id) end end
	local ticket=rng:NextInteger(1,#available==0 and 880 or 1000)
	for _,s in ipairs(specials) do
		if s[2]~="Decor" or #available>0 then
			ticket-=s[1]
			if ticket<=0 then
				local o=offer(s[2],s[3],s[4],1,s[5],s[6])
				if o.id=="Decor" then
					o.cosmetic=available[rng:NextInteger(1,#available)]
					o.name=api.shop[o.cosmetic].Name
				end
				list[5]=o
				break
			end
		end
	end
	return list
end

-- Reserve space for the whole order before spending any Gems.
function Merchant.plan(api,p,plot,crates)
	local plan={}
	local used=0
	for i=1,#plot.BenchParts do
		if not plot.Benches[i] and api.benchUnlocked(plot,i) then
			used+=1
			table.insert(plan,{kind="Workbench",slot=i,tier=crates[used]})
			if used==#crates then return plan end
		end
	end
	local stash=plot.StashOf()
	for i,v in ipairs(stash or {}) do
		if v==0 and plot.CanStash(i) then
			used+=1
			table.insert(plan,{kind="Stash",slot=i,tier=crates[used]})
			if used==#crates then return plan end
		end
	end
	if used+1==#crates and not api.carry[p] and api.root(p) then
		table.insert(plan,{kind="Hand",tier=crates[used+1]})
		return plan
	end
end

function Merchant.buy(api,p,prof,plot,stock,item)
	local gems=api.stat(p,"Gems")
	local cosmetic=api.cosmetics[p]
	if not item or item.left<1 then return false,"Sold out." end
	if not gems or gems.Value<item.price then return false,"Not enough Gems." end
	local now=os.time()
	local id=item.id
	local where={}
	if item.crates then
		local plan=Merchant.plan(api,p,plot,item.crates)
		if not plan then return false,"Free up a bench, a stash slot or your hands first." end
		local last=plan[#plan]
		if last.kind=="Hand" then
			local part=api.crate(last.tier,nil)
			if not api.startCarry(p,{Kind="Crate",RewardPaid=false,Rarity=last.tier},part) then return false,"Couldn’t carry that crate." end
		end
		for _,dest in ipairs(plan) do
			local i,t=dest.slot,dest.tier
			if dest.kind=="Workbench" then
				local duration=api.duration(plot,t)
				plot.Benches[i]={Rarity=t,RewardPaid=false,Duration=duration,EndsAt=now+duration}
			elseif dest.kind=="Stash" then plot.SetStash(i,t,false) end
			table.insert(where,dest.kind..(i and " "..i or ""))
		end
		task.defer(function()
			if plot.Owner~=p then return end
			for _,d in ipairs(plan) do if d.kind=="Workbench" then api.update(plot,d.slot) end end
			plot.UpdateStash()
		end)
	elseif id=="Decor" then
		if cosmetic.Owned[item.cosmetic] then return false,"Already owned." end
		cosmetic.Owned[item.cosmetic]=true
	elseif id=="Spins" then prof.ExtraSpins=(prof.ExtraSpins or 0)+5
	elseif id=="Instant" then prof.InstantUnboxCredits=(prof.InstantUnboxCredits or 0)+3
		for i in pairs(plot.Benches) do api.update(plot,i) end
	elseif id=="Catalyst" then prof.Catalysts=(prof.Catalysts or 0)+1
	else
		local key=id=="Super" and "RLuck" or id
		prof.Boosts=prof.Boosts or {}
		prof.Boosts[key]=math.max(prof.Boosts[key] or 0,now)+(id=="Super" and 3600 or 1800)
	end
	gems.Value-=item.price
	item.left-=1
	prof.CollectorBuys=(prof.CollectorBuys or 0)+1
	if prof.CollectorBuys>=100 then api.unlock(p,"Collector") end
	return true,item.name.."  •  "..(#where>0 and table.concat(where,", ") or "Purchased!")
end

local function candidates(gem)
	local list=gem.Mutation and gem.Mutation:split(" ") or {}
	local options={}
	local events={}
	for _,key in ipairs({"Frozen","Bloody","Scorched","Wet"}) do
		if not table.find(list,key) then table.insert(events,key) end
	end
	for _,entry in ipairs({{"Shiny",12},{"Golden",8},{"Rainbow",3}}) do
		if not table.find(list,entry[1]) then table.insert(options,entry) end
	end
	for _,key in ipairs(events) do table.insert(options,{key,2/#events}) end
	return list,options
end
function Merchant.canCatalyze(gem)
	local _,opts=candidates(gem)
	return #opts>0
end
function Merchant.catalyst(api,p,prof,uid,apply)
	if (prof.Catalysts or 0)<1 then return false,"No Catalysts left." end
	local tool=p.Character and p.Character:FindFirstChildOfClass("Tool")
	if not tool or not uid or tool:GetAttribute("GemUid")~=uid then return false,"Hold a backpack gem first." end
	for _,gem in ipairs(prof.Backpack) do
		if gem.Uid==uid and gem.Id==tool:GetAttribute("GemId") then
			local list,opts=candidates(gem)
			if #opts==0 then return false,"This gem has every Catalyst mutation." end
			if not apply then
				local lines={} local rest=100
				for _,e in ipairs(opts) do
					table.insert(lines,e[1].." "..string.format("%.2f",e[2]):gsub("0+$",""):gsub("%.$","").."%")
					rest-=e[2]
				end
				return true,api.gemName(gem).."\n"..table.concat(lines,"  •  ").."\nNo extra mutation "..math.round(rest).."%"
			end
			prof.Catalysts-=1
			local roll=math.random()*100
			for _,e in ipairs(opts) do
				roll-=e[2]
				if roll<0 then
					table.insert(list,e[1])
					gem.Mutation=table.concat(list," ")
					gem.Uid=nil
					tool:Destroy()
					api.mark(p,gem)
					return true,"Added "..e[1].."! Your gem is in your backpack."
				end
			end
			return true,"No extra mutation. Your gem is unchanged."
		end
	end
	return false,"Select a backpack gem."
end

local tierOrder={Common=1,Uncommon=2,Rare=3,Epic=4,Legendary=5,Exotic=6,Mini=7,Secret=8,Mega=9,Ultra=10}
local function describe(api,p,item)
	local lines={item.info}
	if item.id=="Catalyst" then
		table.insert(lines,"Unmutated gem • 75% unchanged, 12% Shiny, 8% Golden, 3% Rainbow, 2% event. Hold a gem to review its exact odds before use.")
	end
	for _,tier in ipairs(item.crates or {}) do
		local data=api.odds(p,tier==14 and 13 or tier)
		local names={}
		-- Sort the display copy only. Secret rolls are calculated first on the server.
		local gems=table.clone(data.gems)
		table.sort(gems,function(a,b)
			local x,y=tierOrder[a.tier] or 99,tierOrder[b.tier] or 99
			if x~=y then return x<y end
			if a.chance~=b.chance then return a.chance>b.chance end
			return a.name<b.name
		end)
		for _,v in ipairs(gems) do
			local pct=string.format("%.10f",v.chance*100):gsub("0+$",""):gsub("%.$","")
			if not v.normalChance and v.chance>=.0001 then pct=string.format("%.2f",v.chance*100):gsub("0+$",""):gsub("%.$","") end
			table.insert(names,(v.tier or "Other").."\t"..v.name.."   "..pct.."%")
		end
		local mutations={}
		for _,v in ipairs(data.mutations) do
			if tier~=14 or v.name~="Golden" then table.insert(mutations,v.name.." "..string.format("%.6g",v.chance*100).."%") end
		end
		if tier==14 then table.insert(mutations,"Golden 100%") end
		table.insert(lines,api.tiers[tier].Name.."  •  "..data.luck.."× luck"..(data.indexBonus>1 and "  •  1.1× Epic+ weights" or "").."\n"..table.concat(names,"\n").."\nMutations   "..table.concat(mutations,"   •   "))
	end
	return table.concat(lines,"\n\n")
end

function Merchant.start(api)
	local stall=require(game.ServerScriptService.CollectorStall)
	local remote=Instance.new("RemoteFunction")
	remote.Name="CollectorShop"
	local open=Instance.new("RemoteEvent")
	open.Name="Browse"
	open.Parent=remote
	local model,target,label,epoch,expires
	local last=setmetatable({},{__mode="k"})
	local function commit(p,prof)
		prof.CollectorRevision=(prof.CollectorRevision or 0)+1
		p:SetAttribute("Catalysts",prof.Catalysts or 0)
		p:SetAttribute("InstantUnboxCredits",prof.InstantUnboxCredits or 0)
		task.spawn(api.save,p)
	end
	remote.OnServerInvoke=function(p,action,key,visit)
		if (last[p] or 0)>os.clock() then return false,"Please wait." end
		last[p]=os.clock()+.18
		local allowed=api.canBuy(p)
		local prof=api.profile[p]
		local plot=api.plots[p]
		if not prof or not api.ready[p] or not plot or plot.Owner~=p or not api.cosmetics[p] then return false,"Your base is loading." end
		if action=="Preview" or action=="Use" then
			if not allowed then return false,"Unavailable for this account." end
			local ok,msg=Merchant.catalyst(api,p,prof,key,action=="Use")
			if ok and action=="Use" then commit(p,prof) end
			return ok,msg
		end
		local root=api.root(p)
		if not target or not root or (target.Position-root.Position).Magnitude>16 or os.time()>=expires or visit~=epoch then return false,"Visit The Collector in person." end
		local field=epoch<0 and "AdminCollectorStock" or "CollectorStock"
		local stock=prof[field]
		if not stock or stock.visit~=epoch then
			stock={visit=epoch,items=Merchant.generate(api,p.UserId,epoch,api.cosmetics[p].Owned)}
			prof[field]=stock
		end
		local msg=""
		if action=="Buy" then
			local item=stock.items[key]
			if not item or (not allowed and (item.crates or item.id=="Catalyst" or item.id=="Spins")) then return false,"Unavailable." end
			local ok
			ok,msg=Merchant.buy(api,p,prof,plot,stock,item)
			if not ok then return false,msg end
			commit(p,prof)
		end
		local items={}
		for i,item in ipairs(stock.items) do
			items[i]=table.clone(item)
			if item.id=="Cache" then items[i].info="10 min base time • No Gem payout." end
			items[i].details=describe(api,p,items[i])
			items[i].blocked=not allowed and (item.crates~=nil or item.id=="Catalyst" or item.id=="Spins")
		end
		return true,{items=items,count=prof.CollectorBuys or 0,balance=api.stat(p,"Gems").Value,msg=msg}
	end
	remote.Parent=game.ReplicatedStorage
	local previous
	-- Server uptime controls arrivals. UTC buckets only identify stock across servers.
	local nextVisit=1800
	local function arrive(id,finish)
		if model then
			model:Destroy()
			model,target=nil,nil
			open:FireAllClients(false)
		end
		epoch,expires=id,finish
		if os.time()>=expires then return end
		local gap=math.random(0,5)
		if gap==previous then gap=(gap+math.random(1,5))%6 end
		previous=gap
		local angle=math.rad(30+gap*60)
		local pos=175*Vector3.new(math.cos(angle),0,math.sin(angle))
		model,target,label=stall.build(api.world,CFrame.lookAt(pos,Vector3.zero))
		local prompt=api.prompt(target,"Browse",.2)
		prompt.ObjectText="The Collector"
		prompt.MaxActivationDistance=12
		prompt.Triggered:Connect(function(p)
			if target then open:FireClient(p,target.Position,expires,epoch) end
		end)
		api.announce:FireAllClients("","The Collector has arrived...","Collector")
		api.bonusDrop()
	end
	local function tickShop()
		local now=os.time()
		local uptime=time()
		if uptime>=nextVisit and (not model or now>=expires) then
			local due=nextVisit
			nextVisit=due+1800
			local started=now-math.floor(uptime-due)
			local window=math.floor(started/1800)
			arrive(window,started+Random.new(window):NextInteger(600,900))
		end
		if model then
			local left=expires-now
			if left<=0 then model:Destroy() model,target=nil,nil
			else label.Text=string.format("DEPARTS IN %02d:%02d",math.floor(left/60),left%60) end
		end
	end
	task.spawn(function()
		while true do
			local ok,err=pcall(tickShop)
			if not ok then warn("Collector",err) end
			task.wait(1)
		end
	end)
	return function(token)
		local seed=tonumber(token:sub(1,8),16)%2147483646+1
		local duration=Random.new(seed):NextInteger(600,900)
		nextVisit=time()+duration+1800
		arrive(-seed,os.time()+duration)
	end
end
return Merchant