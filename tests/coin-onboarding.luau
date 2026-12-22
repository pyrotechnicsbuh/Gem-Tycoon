-- Run in Studio Edit or pass main source to Luau CLI. No real stores or analytics.
local src=(... or game.ServerScriptService.GemTycoonMain.Source):gsub("\r\n","\n")
local function section(first,last)
	local i=assert(src:find(first,1,true),first)
	return src:sub(i,assert(src:find(last,i+#first,true),last)-1).."\n"
end
local code=[=[
local Color3={fromRGB=function() return {} end,fromHex=function() return {} end}
local SNOW={gemReward=function(_,n) return n end}
local Social={IndexBonus=function() return 1 end}
local player,profile,saveAllowed={},{},{}
local task={defer=function() end}
local function luckFor() return 1 end
local function mutationMultFor() return 1 end
local function eventMutationChances() return {} end
local draw=0
local math=table.clone(math)
math.random=function() return draw end
local events={}
local service={IsStudio=function() return false end}
function service:LogOnboardingFunnelStepEvent(who,step,name)
	assert(who==player and step==#events+1)
	table.insert(events,name)
end
local game={GetService=function() return service end}
]=]..section("local RARITIES = {","-- Old item names")
..section("local MUTATIONS = {","-- Distinct mutations")
..section("local REGULAR_BY_CRATE, SECRETS_BY_CRATE","-- Builds the glowing gem part")
..section("function Social.CrateOdds(","-- Build static viewport geometry")
..section("function Social.BaseLikeText(","local function refresh(plot)")
..section("local function grant(player,prof,g,silent)","Social.ApplyGift=grant")
..section("-- One server-owned onboarding funnel","-- Stash upgrades:")
..[=[
assert(#SECRETS_BY_CRATE[2]==1 and SECRETS_BY_CRATE[2][1]=="AncientCoin")
assert(table.find(REGULAR_BY_CRATE[13],"CollectorCoin") and not table.find(REGULAR_BY_CRATE[13],"AncientCoin"))
assert(GEMS.CollectorCoin.Weight==25 and GEMS.CollectorCoin.Tier=="Common")
assert(rollGem(2,1,0).Id=="AncientCoin")
draw=.0001
assert(rollGem(2,1,0).Id~="AncientCoin" and rollGem(2,2,0).Id=="AncientCoin")
local function coin() return {Id="AncientCoin",Uid=45,Slot=1,Fav=true} end
local p={Backpack={coin()},PendingGems={coin()},ReelBackpack={coin()},Found={AncientCoin=true}}
local data={Profile=p,Plot={StandGems={coin()}}}
profile[player]=p
SNOW.CleanSavedGems(data)
for _,group in ipairs({data.Plot.StandGems,p.Backpack,p.PendingGems,p.ReelBackpack}) do
	local g=group[1]
	assert(g.Id=="CollectorCoin" and gemIncome(g)==3500 and g.Fav and g.Uid==45 and g.Slot==1)
end
assert(p.CoinIdsV2 and p.Found.CollectorCoin and not p.Found.AncientCoin)
local odds=Social.CrateOdds(player,2).gems[1]
assert(odds.name=="???" and odds.chance==.0001)
p.Backpack[1].Mutation="Golden"
p.Backpack[2]=coin()
p.Found.AncientCoin=true
SNOW.CleanSavedGems(data)
assert(gemIncome(p.Backpack[1])==7000 and gemIncome(p.Backpack[2])==1200)
assert(Social.CrateOdds(player,2).gems[1].name=="Ancient Coin")
assert(grant(player,p,{kind="gem",id="AncientCoin"},true))
assert(grant(player,p,{kind="gem",id="AncientCoin",coinIdsV2=true},true))
assert(p.PendingGems[2].Id=="CollectorCoin" and p.PendingGems[3].Id=="AncientCoin")
for n=0,2 do assert(Social.BaseLikeText("A",n)=="A's base\n"..n..(n==1 and " like" or " likes")) end
Social.BeginOnboarding(player,true) -- load failed
saveAllowed[player]=true
Social.BeginOnboarding(player,false) -- old profile
Social.Onboard(player,2)
assert(#events==0)
profile[player]={}
Social.BeginOnboarding(player,true)
Social.BeginOnboarding(player,true)
Social.Onboard(player,7)
Social.Onboard(player,2)
Social.Onboard(player,2)
assert(#events==2)
profile[player]=table.clone(profile[player])
Social.BeginOnboarding(player,false)
for i=3,6 do Social.Onboard(player,i) end
Social.Onboard(player,7)
assert(table.concat(events,"|")=="Joined|Picked up first crate|Put it on the workbench|Opened it|Put a gem on a stand|Collected first cash|Tried to steal")
return "Coin migration, odds, signs and onboarding passed"
]=]
return assert(loadstring(code))()
