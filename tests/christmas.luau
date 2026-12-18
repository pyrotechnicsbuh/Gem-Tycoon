-- Run in Studio Edit or pass the main script source as the first Luau CLI argument.
-- No real profiles, clocks, purchases, map objects or DataStore calls.
local src=... or game.ServerScriptService.GemTycoonMain.Source
src=src:gsub("\r\n","\n")
local function section(first,last)
	local i=assert(src:find(first,1,true),first)
	local j=assert(src:find(last,i+#first,true),last)
	return src:sub(i,j-1).."\n"
end
local code=[=[
local now=1798063200
local os={time=function() return now end}
local time=function() return 0 end
local Color3={fromRGB=function() return {} end,fromHex=function() return {} end}
local SNOW={Tier=8,HN={Tier=10},Grave={},Rain={},FrozenDuringEvent=.0625}
local player,stat={Name="Test"}, {Value=0}
local profile,saveAllowed,cosmetics={[player]={PendingCrates={}}},{[player]=true},{[player]={Redeemed={}}}
local function getStat() return stat end
local titleHooks={unlock=function(_,id) assert(id=="Xmas2026") end}
local function formatDuration(n) return tostring(n) end
local function savePlayer(p) return saveAllowed[p] end
local math=table.clone(math)
local draw=.1
math.random=function() return draw end
local function spawnCrateAt() end
local function randomCratePosition() end
function SNOW.HiddenDrop() end
local ANCIENT_TIER,DIVINE_TIER=11,12
]=]..section("local RARITIES = {","-- Old item names")
..section("function SNOW.CrateName(r)","local function makeCratePart(")
..section("local CODES = {","-- GROUP REWARD, VIP AND DAILY SPIN")
..section("local MUTATIONS = {","-- Distinct mutations")
..section("SNOW.Xmas = {","-- HIGH NOON EVENT")
..section("local REGULAR_BY_CRATE, SECRETS_BY_CRATE","local function gemName(")
..section("local function eventMutationChances(","local function prestigeOf(")
..section("SNOW.WorldPool={}","-- Extra world drops")
..section("function SNOW.WorldDrop(now)","end -- late-game crates")
..section("-- Christmas 2026. All rewards","do\n\tlocal x=SNOW.Xmas\n\tlocal island")
..[=[
local x=SNOW.Xmas
assert(x.Start==now and x.Finish==1799013600)
assert(not x.active(x.Start-1) and x.active(x.Start) and x.active(x.Finish-1) and not x.active(x.Finish))
assert(SNOW.CrateName(RARITIES[15])=="Christmas Present" and RARITIES[14].Golden and #SNOW.WorldPool==9)
local cumulative=0
for _,entry in ipairs(SNOW.WorldPool) do
	local tier=RARITIES[entry.id]
	assert(not tier.Event and not tier.Merchant)
	local mid=x.ElfChance+(1-x.ElfChance)*(cumulative+entry.chance/2)
	assert(x.elfTier(mid)==entry.id)
	cumulative+=entry.chance
end
assert(math.abs(cumulative-1)<1e-10 and x.elfTier(.54999)==15 and x.elfTier(.55)~=15)
assert(SNOW.WorldDrop(0)==15)
draw=.25
assert(SNOW.WorldDrop(0)~=15)
draw=.1
assert(SNOW.WorldDrop(1800)==9,"pity takes priority")
assert(eventMutationChances(1).Festive==.01 and x.StandChance==.0015)
SNOW.Active=true
local frozen=eventMutationChances(1)
assert(frozen.Frozen and frozen.Festive==.01)
SNOW.Active=false
assert(gemIncome({Id="CandyCane",Mutation="Golden Festive Festive"})==35*4)
assert(#REGULAR_BY_CRATE[15]==5 and #SECRETS_BY_CRATE[15]==1)
local function mean(tier)
	local sum,w=0,0
	for _,id in ipairs(REGULAR_BY_CRATE[tier]) do
		local d=GEMS[id]
		sum+=d.Weight*d.Income
		w+=d.Weight
	end
	local rare=GEMS[SECRETS_BY_CRATE[tier][1]]
	return sum/w*(1-rare.Chance)+rare.Income*rare.Chance
end
assert(math.abs(mean(15)-232.6)<.00001 and mean(15)<mean(7))
x.Mode="off"
assert(not x.active() and not x.claim(player).ok and not x.redeem(player).ok)
assert(not eventMutationChances(1) and SNOW.WorldDrop(0)~=15)
x.Mode="on"
saveAllowed[player]=false
assert(not x.redeem(player).ok and not x.claim(player).ok)
saveAllowed[player]=true
assert(x.redeem(player).ok and not x.redeem(player).ok)
local p=profile[player]
assert(stat.Value==500 and p.PendingCrates[1]==15 and p.Boosts.XmasLuck==now+900)
assert(x.claim(player).ok and not x.claim(player).ok and p.PendingCrates[2]==15)
profile[player]=table.clone(p)
now+=43199
assert(not x.claim(player).ok)
now+=1
assert(x.claim(player).ok)
assert(x.reset(player,"elf").ok and x.claim(player).ok)
assert(x.reset(player,"code").ok and x.redeem(player).ok and stat.Value==1000)
x.Mode="auto"
now=x.Finish
assert(not x.active() and not x.claim(player).ok)
return "Christmas checks passed. Base income per second: "..mean(15).." vs "..mean(7)
]=]
return assert(loadstring(code))()
