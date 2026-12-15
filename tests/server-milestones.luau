-- Edit mode command bar. Runs the current server logic with local mock services.
local src=game.ServerScriptService.GemTycoonMain.Source
local function section(first,last)
	local i=assert(src:find(first,1,true))
	return src:sub(i,assert(src:find(last,i,true))-1)
end
local code=[=[
local Players,workspace,Social,SNOW,announceEvent={},{},{ServerLuckUntil=0},{},{}
local count,drops,announcements,choice,draw=0,0,0,1,.5
local task={defer=function(fn) fn() end}
local math={max=math.max,random=function(n) if n then return choice end return draw end}
local os={time=function() return 100 end}
function Players:GetPlayers() return table.create(count,true) end
local function signal() return {Connect=function(self,fn) self.fire=fn end} end
Players.PlayerAdded=signal()
Players.ChildRemoved=signal()
function workspace:SetAttribute(k,v) self[k]=v end
function workspace:GetServerTimeNow() return 100 end
function announceEvent:FireAllClients(_,_,kind)
	assert(kind=="Milestone")
	announcements+=1
end
SNOW.WorldPool={{id=1,chance=.5},{id=2,chance=.5}}
function SNOW.HiddenDrop() end
local function randomCratePosition() return "place" end
local function spawnCrateAt(id,pos,free,manual,hidden,paid,bonus)
	assert(pos=="place" and not free and bonus)
	drops+=1
	return id
end
]=]..section("function SNOW.CollectorDrop()","function SNOW.WorldDrop(now)")..section("local function addServerLuck(seconds)","Social.CrateRain = startCrateRain")..[=[
local function population(n,goal)
	local signal=n>count and Players.PlayerAdded or Players.ChildRemoved
	count=n signal.fire()
	assert(workspace.MilestoneGoal==goal)
end
local function open(n)
	for _=1,n do Social.CountOpening() end
end
population(2,0) open(10)
assert(workspace.MilestoneOpened==0)
population(3,50) open(30)
population(2,0) open(20)
assert(workspace.MilestoneOpened==30)
population(4,50) open(17)
Social.CountOpening({AdminGift=true})
Social.CountOpening({RainDrop=true})
assert(workspace.MilestoneOpened==49 and drops==0)
open(1)
assert(drops==3 and workspace.ServerLuckEndsAt==700)
choice=2
population(5,75) open(74)
assert(drops==3)
open(1)
assert(drops==6 and workspace.ServerMutationEndsAt==700)
choice=3
population(6,100) open(99)
assert(drops==6)
open(1)
assert(drops==9 and workspace.ServerSpeedEndsAt==700)
open(80) population(4,50)
assert(drops==9)
open(1)
assert(workspace.MilestoneOpened==31 and announcements==4 and drops==12)
assert(workspace.ServerSpeedEndsAt==1300 and Social.ServerSpeedStart==100)
draw=.39 assert(SNOW.BonusDrop(1.5)==1 and SNOW.CollectorDrop()==2)
draw=.41 assert(SNOW.BonusDrop(1.5)==2)
return "PASS thresholds, pause, all sources, carryover, 3 drops, boost stacking, weight boundaries"
]=]
return assert(loadstring(code))()
