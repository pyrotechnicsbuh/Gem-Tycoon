-- Studio Edit command bar or Luau CLI with the server source as the chunk argument.
-- All players, product IDs, purchases, saves and side effects here are fake.
local src = ... or game.ServerScriptService.GemTycoonMain.Source
local function section(first, last)
	local i = assert(src:find(first, 1, true), first)
	local j = assert(src:find(last, i + #first, true), last)
	return src:sub(i, j - 1) .. "\n"
end
local code = [=[
local pending, granted = "pending", "granted"
local Enum = {ProductPurchaseDecision={NotProcessedYet=pending, PurchaseGranted=granted}}
local Social, SNOW = {MailSaved={}, STASH_PRODUCT_ID=5}, {DonationById={}}
local MarketplaceService, ReplicatedStorage = {}, {}
local function require() return {ByProduct={}} end
local function player(id)
	return {UserId=id, Name="p"..id, Parent=true,
		GetAttribute=function(self,k) return self[k] end,
		SetAttribute=function(self,k,v) self[k]=v end}
end
local buyer, receiver = player(1), player(2)
local online = {[1]=buyer, [2]=receiver}
local Players = {GetPlayerByUserId=function(_,id) return online[id] end}
local profile, plotOf, savedPlot, saveAllowed, cosmetics = {}, {}, {}, {}, {}
local pendingGift, pendingPaid, pendingInstant, pendingCrateBuy = {}, {}, {}, {}
local GIFT_PRODUCTS, PASS_BY_KEY = {[3]="VIP"}, {VIP={Name="VIP", GiftProductId=3}}
local prompts, closed = 0, nil
function MarketplaceService:PromptProductPurchase() prompts+=1 end
MarketplaceService.PromptProductPurchaseFinished={Connect=function(_,f) closed=f end}
local RESPIN_PRODUCT_ID, WORKBENCH2_PRODUCT_ID, FAST_UNBOX_PRODUCT_ID = 4,6,7
local STEAL_GEM_PRODUCT_ID, STEAL_CRATE_PRODUCT_ID = 8,9
function SNOW.InstantTier(id) if id==10 then return 39 end end
local boosts, steals, openings, announcements, vip, statuses = 0,0,0,0,0,{}
local CashShop = {products={[1]=1}, summonProducts={[2]={}}}
function CashShop.grantSummon() boosts+=1 end
local CRATE_STOCK, RARITIES = {{Rarity=1}}, {{Name="Common"}}
local function notify() end
local function spinInfo() return {} end
local function refresh() end
local function refreshSign() end
local function checkVipGem() vip+=1 end
local function grantPaidSteal() steals+=1 return true end
local function updateBench() end
local function onBench() openings+=1 end
local announceEvent = {FireAllClients=function() announcements+=1 end}
local shopEvent = {FireClient=function() end}
local function getStat() return {Value=0} end
local function serializePlot(plot) return {Upgrades=table.clone(plot.Upgrades)} end
local function keyFor(p) return "User_"..p.UserId end
local function retry(f) return pcall(f) end
local function print() end
local function warn(...) error(table.concat({...}, " ")) end
local formatNumber = tostring
local task = {spawn=function(f,...) f(...) end}
function Social.LogPurchase(_,row) statuses[row.key]=row.status end
local function copy(t)
	if type(t)~="table" then return t end
	local out={}
	for k,v in pairs(t) do out[k]=copy(v) end
	return out
end
local db, blocked, duringWrite, stale = {}, {}, nil, nil
local store={}
function store:UpdateAsync(k, fn)
	if duringWrite then local f=duringWrite duringWrite=nil f(fn) end
	if blocked[k] then error("simulated write failure") end
	local data=fn(copy(db[k]))
	if data then db[k]=copy(data) end
	return data
end
local function join(p)
	local row=copy(db[keyFor(p)] or {})
	profile[p]=row.Profile or {}
	profile[p].GiftedPasses=profile[p].GiftedPasses or {}
	profile[p].PendingCrates=profile[p].PendingCrates or {}
	p.GemStealCredits=row.GemStealCredits
	p.CrateStealCredits=row.CrateStealCredits
	saveAllowed[p]=true
	plotOf[p]={Owner=p,Upgrades=row.Plot and row.Plot.Upgrades or {},Benches={}}
	pendingGift[p],pendingPaid[p],pendingInstant[p]=nil,nil,nil
end
]=] .. section("local function grantRobuxCrate(", "\nend\n") .. [=[
end
CashShop.grantRobux=grantRobuxCrate
]=] .. section("function SNOW.mergeDonations(", "Social.SaveFavorite=savePlayer")
	.. section("function Social.ClearGiftPrompt(", "-- A repeat purchase has a new PurchaseId")
	.. section("function Social.RecordStorePurchase(", "-- BANS (admin /ban)") .. [=[
local function buy(product,id)
	return MarketplaceService.ProcessReceipt({PlayerId=1,ProductId=product,PurchaseId=id,CurrencySpent=11})
end
join(buyer) join(receiver)
assert(buy(1,nil)==pending and buy(1,"")==pending and buy(88,"unknown")==pending)
saveAllowed[buyer]=nil
assert(buy(1,"a")==pending and not db.User_1)
saveAllowed[buyer]=true
-- Save snapshots taken before a purchase can't roll it back.
duringWrite=function(fn) stale=fn end
assert(savePlayer(buyer))
local count=0
local function totals()
	local p=db.User_1.Profile
	assert(p.RobuxSpent==11*count and p.ProductRobux==11*count,"spend mismatch at "..count)
end
for _,product in ipairs({1,1,2,4,5,6,7,8,9,10}) do
	local id="sale"..count
	blocked.User_1=true
	duringWrite=function() assert(buy(product,id)==pending,"concurrent duplicate") end
	assert(buy(product,id)==pending and statuses[id]=="Pending")
	assert(buy(product,id)==pending)
	blocked.User_1=nil
	assert(buy(product,id)==granted and statuses[id]=="Granted")
	count+=1
	totals()
	assert(db.User_1.Profile.StoreReceipts[id])
	join(buyer)
	assert(buy(product,id)==granted)
	totals()
end
assert(stale(copy(db.User_1))==nil)
local row=db.User_1
assert(#row.Profile.PendingCrates==2 and boosts==1 and row.Profile.ExtraSpins==1)
assert(row.Profile.StashRobux and row.Plot.Upgrades.Workbench2Paid and row.Plot.Upgrades.FastUnboxPlus)
assert(row.GemStealCredits==1 and row.CrateStealCredits==1 and row.Profile.InstantTiers["39"]==1)
-- Valid targets must not turn into fallback credits on retry.
pendingPaid[buyer]={Gem={Kind="Gem",Plot=plotOf[receiver]}}
local state={EndsAt=os.time()+100}
plotOf[buyer].Benches[1]=state
pendingInstant[buyer]={ProductId=10,Plot=plotOf[buyer],Slot=1,Target=state}
for _,product in ipairs({8,10}) do
	local id="live"..product
	blocked.User_1=true
	assert(buy(product,id)==pending)
	blocked.User_1=nil
	assert(buy(product,id)==granted and buy(product,id)==granted)
	count+=1
	totals()
end
assert(steals==1 and openings==1 and db.User_1.GemStealCredits==1 and db.User_1.Profile.InstantTiers["39"]==1)
-- No checkout on failed save. Cancelled prompts release the lock.
local function prompt() return Social.PromptPassGift(buyer,"VIP",PASS_BY_KEY.VIP,receiver).ok end
blocked.User_1=true
assert(not prompt() and prompts==0)
blocked.User_1=nil
assert(prompt() and not prompt() and prompts==1)
closed(1,3,false)
assert(not db.User_1.Profile.GiftTargets.VIP and not pendingGift[buyer])
assert(prompt() and prompts==2 and db.User_1.Profile.GiftTargets.VIP==2)
closed(1,3,true)
-- Crash before first receipt save. Recover the destination from checkout.
blocked.User_1=true
assert(buy(3,"gift")==pending and not profile[receiver].GiftedPasses.VIP)
join(buyer)
assert(not pendingGift[buyer] and profile[buyer].GiftTargets.VIP==2)
blocked.User_1=nil
blocked.User_2=true
assert(buy(3,"gift")==pending)
count+=1
totals()
assert(db.User_1.Profile.StoreReceipts.gift==2)
assert(not db.User_1.Profile.GiftTargets.VIP)
join(buyer)
pendingGift[buyer]={Key="VIP",TargetUserId=3,TargetName="p3"}
online[2]=nil
blocked.User_2=nil
assert(buy(3,"gift")==granted and buy(3,"gift")==granted)
assert(pendingGift[buyer].TargetUserId==3 and db.User_2.Profile.GiftedPasses.VIP and not db.User_3)
assert(not db.User_1.Profile.GiftedPasses.VIP and announcements==1)
assert(savePlayer(receiver) and db.User_2.Profile.GiftedPasses.VIP)
totals()
online[2]=receiver
pendingGift[buyer]={Key="VIP",TargetUserId=2,TargetName="p2"}
assert(buy(3,"gift")==granted and profile[receiver].GiftedPasses.VIP and vip==1)
assert(buy(3,"gift")==granted and vip==1 and announcements==1)
totals()
-- A crash with no successful write loses the in-memory grant. Redeliver once.
blocked.User_1=true
assert(buy(1,"crash")==pending)
join(buyer)
blocked.User_1=nil
assert(buy(1,"crash")==granted and buy(1,"crash")==granted)
count+=1
totals()
assert(#db.User_1.Profile.PendingCrates==3)
return count.." mock purchases passed save, retry, rejoin and gift checks"
]=]
return assert(loadstring(code))()
