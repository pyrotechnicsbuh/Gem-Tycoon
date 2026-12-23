-- Run in Studio Edit. Real rules and raycasts, fake wallets, timers and daily store.
local src=game.ServerScriptService.GemTycoonMain.Source
local function part(a,b)
 local i=assert(src:find(a,1,true))
 return src:sub(i,assert(src:find(b,i+#a,true))-1).."\n"
end
local world=Instance.new("Folder",workspace)
world.Name="TestPickupArea"
game:GetService("Debris"):AddItem(world,5)
local code=[=[
local world=...
local day=10
local function today() return day end
local function formatMoney(v) return tostring(v) end
local cratesFolder=world
local Players={GetPlayers=function() return {} end}
local ISLAND_SIZE=500
local plots={{BaseCFrame=CFrame.new(80,0,20),Width=70,Depth=80}}
local player={UserId=10,Parent=true,Character={FindFirstChildOfClass=function() return {Health=100} end}}
local wallet={Value=0,Parent=true}
local function getStat() return wallet end
local plotOf,saveAllowed={[player]={}},{[player]=true}
local income=0
local function plotIncome() return income end
local db={}
function db:UpdateAsync(k,fn)
 local v=fn(self[k])
 if v then self[k]=v end
 return v
end
local DataStoreService={GetDataStore=function() return db end}
local testPay
local events,delayed={},{}
local task={defer=function(cb) cb() end,delay=function(sec,cb,arg) table.insert(delayed,{sec,cb,arg}) end}
local function getPlayerFromHit() return player end
local root={Parent=false}
local function getRoot() return root end
]=]..part("local function makePart(props)","-- audience:")..[=[
makePart({Size=Vector3.new(500,1,500),Position=Vector3.new(0,-.5,0),Parent=world})
local realPart=makePart
makePart=function(props)
 if props.Name=="Token" then return end
 if props.Parent.Name~="GroundPickups" then return realPart(props) end
 local hit={Name=props.Name,Position=props.Position,Touched={}}
 function hit.Touched:Connect(cb) events[hit]=cb end
 function hit:Destroy() events[self]=nil end
 return hit
end
addLabel=function() return {Parent={}} end
]=]..part("local crateRayParams =","-- LATE-GAME CRATES"):gsub("task.defer%(function%(%)%s*for slot", "testPay=pay\n task.defer(function() for slot")..[=[
local n,g,one=0,0
for box in pairs(events) do
 n+=1
 if box.Name=="GemPickup" then g+=1 else one=box end
 local v=plots[1].BaseCFrame:PointToObjectSpace(box.Position)
 assert(math.abs(v.X)>43 or math.abs(v.Z)>48)
end
assert(n==12 and g==2)
root.Position=one.Position
local cb=events[one]
cb() cb()
assert(wallet.Value==25 and #delayed==1 and delayed[1][1]==20)
delayed[1][2](delayed[1][3])
n=0 for _ in pairs(events) do n+=1 end assert(n==12)
income=103.5
testPay(player,false)
assert(wallet.Value==1060)
for i=1,51 do testPay(player,true) end
assert(wallet.Value==1110)
day+=1
testPay(player,true)
assert(wallet.Value==1111)
return "12 slots, 2 Gems, plot exclusion, single touch, payouts, 20s refill, cap and rollover passed"
]=]
local ok,result=pcall(assert(loadstring(code)),world)
world:Destroy()
assert(ok,result)
return result
