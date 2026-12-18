-- Isolated server rules. Run in Studio Edit or pass main source to Luau CLI.
local src=... or game.ServerScriptService.GemTycoonMain.Source
src=src:gsub("\r\n","\n")
local function section(first,last)
	local i=assert(src:find(first,1,true),first)
	local j=assert(src:find(last,i+#first,true),last)
	return src:sub(i,j-1).."\n"
end
local code=[=[
local player={SetAttribute=function() end}
local p={Titles={}}
local profile,saveAllowed={[player]=p},{[player]=true}
local titleHooks,Social,SNOW={}, {Friends={},RunIncome=function() return 1000 end}, {Grave={}}
local function ownsPass() return false end
local NORMAL_WALKSPEED=16
]=]..section("-- Kept off the replicated title catalog","-- Each base's door")
..section("local function plotIncome(","local function benchCount(")
..section("local SPEED = { SpeedCoil","local function owned(prof, id)")
..section("local TITLES = {","local normalMutations =")
..section("local function hasTitle(player, id)","local function checkTitles(player)")
..[=[
local plot={Owner=player,StandGems={{}},Stands=1}
local hum={WalkSpeed=16}
local function check(speed,cash,mutation)
	updateSpeed(player,hum,nil)
	assert(hum.WalkSpeed==speed)
	assert(math.abs(plotIncome(plot)-cash)<1e-6 and plotIncome(plot,true)==1000)
	assert(math.abs(mutationMultFor(player)-mutation)<1e-8)
end
equipTitle(player,"Ninja")
check(16,1000,1)
for _,title in ipairs(TITLES) do unlockTitle(player,title.Id,true,title.Id=="Legend") end
check(18,1000,1)
updateSpeed(player,hum,"SpeedCoil")
assert(hum.WalkSpeed==26)
updateSpeed(player,hum,"SpeedCoil")
assert(hum.WalkSpeed==26)
equipTitle(player,"VIP")
check(16,1015,1)
equipTitle(player,"RareHunter")
check(16,1000,1.005)
p.TotemUntil=os.time()+100
check(16,1000,1.5*1.005)
p.TotemUntil=nil
for _,id in ipairs({"Donator","Creator","GOAT","Boss","Legend"}) do
	equipTitle(player,id)
	check(16,1000,1)
end
equipTitle(player,"Ninja")
for _,v in ipairs({0,6,9,12}) do
	hum.WalkSpeed=v
	updateSpeed(player,hum,"FusionCoil")
	assert(hum.WalkSpeed==v)
end
hum.WalkSpeed=16
check(18,1000,1)
equipTitle(player,nil)
check(16,1000,1)
return "Title checks passed"
]=]
return assert(loadstring(code))()
