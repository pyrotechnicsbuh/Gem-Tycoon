-- Run from Studio's Edit command bar. Uses the synced functions with isolated mock accounts.
local src=game.ServerScriptService.GemTycoonMain.Source
local function section(first,last)
	local i=assert(src:find(first,1,true))
	local j=assert(src:find(last,i, true))
	return src:sub(i,j-1)
end
local code=[=[
local Social,SNOW={}, {InstantTier=function() end,DonationById={}}
local player,prof,stat={},{},{Value=0}
local profile,plotOf,saveAllowed={[player]=prof},{[player]={}},{[player]=true}
local Players={GetPlayerByUserId=function() return player end}
local ReplicatedStorage=game.ReplicatedStorage
local cat=loadstring(ReplicatedStorage.RobuxStore.Source)()
local function require() return cat end

plotOf[player].Owner=player
local gems={Value=0}
local function getStat(_,name) return name=="Gems" and gems or stat end
local function notify() end
local function processPending() end
local function plotIncome() return 0 end
local formatNumber=tostring
local saved=false
local calls=0
local function savePlayer() calls+=1 return saved end
function player:SetAttribute() end
function SNOW.GiveGear() end
local os={time=function() return 1234567 end}
]=]..section("function Social.GrantStarter(","-- Closing the prompt")..section("function Social.GemPackReceipt(","MarketplaceService.ProcessReceipt = function")..[=[
local count=0
for id,v in pairs(cat.ByProduct) do
	if v.Kind=="Mythic" then continue end
	prof={PendingCrates={}}
	profile[player]=prof
	stat.Value=0 gems.Value=0 calls=0 saved=false
	local r={PlayerId=1,ProductId=id,PurchaseId="test",CurrencySpent=v.Item.Price}
	local function run(status)
		assert(Social.ProcessProduct(r).Name==status,v.Item.Name)
	end
	saveAllowed[player]=false
	run("NotProcessedYet")
	assert(not prof.ProductRobux and calls==0)
	saveAllowed[player]=true
	run("NotProcessedYet")
	run("NotProcessedYet")
	saved=true
	run("PurchaseGranted")
	run("PurchaseGranted")
	assert(calls==4 and prof.ProductRobux==v.Item.Price and prof.RobuxSpent==v.Item.Price)
	if v.Kind=="Starter" then
		assert(stat.Value==v.Item.Cash and gems.Value==v.Item.Gems and #prof.PendingCrates==1)
	elseif v.Kind=="Cash" then
		assert(stat.Value==v.Item.Min)
		r.PurchaseId="distinct"
		run("PurchaseGranted")
		assert(stat.Value==2*v.Item.Min and prof.ProductRobux==2*v.Item.Price)
	elseif v.Kind=="Potion" then
		assert(prof.Boosts[v.Item.Boost]==os.time()+60*v.Item.Minutes)
	else
		assert(gems.Value==v.Item.Amount)
	end
	count+=1
end
assert(count>0)
return count.." products passed failed-save, retry and spend checks"
]=]
return assert(loadstring(code))()
