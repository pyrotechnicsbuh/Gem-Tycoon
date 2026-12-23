-- Studio Edit. Exercise the actual construction and saved bench slots on all plots.
local src=game.ServerScriptService.GemTycoonMain.Source
local tutorial=game.StarterPlayer.StarterPlayerScripts.GemTutorial.Source
local function part(a,b)
 local i=assert(src:find(a,1,true),a)
 return src:sub(i,assert(src:find(b,i+#a,true),b)-1).."\n"
end
local code=[=[
local world=Instance.new("Folder")
local PLOT_COUNT,PLOT_RADIUS,FLOOR_HEIGHT=6,175,16
local STEAL_HOLD,STEAL_CRATE_PRICE,INSTANT_UNBOX_PRICE=2,39,39
local CollectionService={AddTag=function() end}
local PROMPT_TAG="GemPrompt"
local RARITIES={{UnboxTime=5}}
]=]..part("local function makePart(props)","local function addLight(")
..part("local BENCHES =","local function benchUnlocked")
..part("local function serializePlot(","-- Gives a player the first free base")
..part("local function buildPlot(index)","local plot = {")
..[=[
local plot={BenchParts={},BenchLabels={},BenchPrompts={},BenchStealPrompts={},BenchPaidPrompts={},BenchInstantPrompts={},StandParts={},Upgrades={Workbench2=true},Stands=8,Benches={}}
local prompt=makePrompt
]=]..part("local floor2, floor3, floor4 =","for i, spot in ipairs(standSpots)")
..part("-- Keep slot order stable.","cancel.Triggered:Connect")
..[=[
 assert(own.Parent==bench and own:GetAttribute("Audience")=="Owner")
 assert(steal.Parent==bench and paid.Parent==bench and cancel.Parent==bench and instant.Parent==bench)
 local v=base:PointToObjectSpace(bench.Position)
 assert(math.abs(v.Y-(2.5+16*(BENCHES.Floor[i]-1)))<.02)
 for _,s in ipairs(standSpots) do
  assert(math.abs(s[1]-v.X)>6.8 or math.abs(s[2]-v.Z)>4.8)
 end
 local x=({[1]=-12,[2]=-23,[5]=-34})[i]
 if x then assert(math.abs(v.X-x)<.01 and math.abs(v.Z+26)<.01) end
 plot.Benches[i]={Rarity=1,EndsAt=500+i,Duration=20+i,RewardPaid=i%2==1}
end
local GREEN=Color3.new()
local WORKBENCH2_PRICE,FAST_UNBOX_BONUS,FAST_UNBOX_PLUS_BONUS,FAST_UNBOX_PRICE=1,.1,.1,1
local function formatNumber(v) return tostring(v) end
]=]..part("-- Upgrade rows centred","-- Robux versions of the same")
..[=[
for _,pad in ipairs({plot.StandButton,plot.BenchButton,plot.FastButton}) do
 local v=base:PointToObjectSpace(pad.Position)
 assert(v.Z>19)
 for i,b in ipairs(plot.BenchParts) do assert((pad.Position-b.Position).Magnitude>8) end
end
local saved=serializePlot(plot)
plot.Benches={}
]=]..part("for _, b in ipairs(saved.Benches or {}) do","plot.Owner = player")
:gsub("end%s*end%s*$","end\n")
..[=[
assert(#plot.BenchParts==12 and #plot.Benches==12 and saved.Upgrades.Workbench2)
for i,b in ipairs(plot.Benches) do assert(b.EndsAt==500+i and b.Duration==20+i and b.RewardPaid==(i%2==1)) end
local player={Character=Instance.new("Model")}
local root=Instance.new("Part",player.Character)
root.Name="HumanoidRootPart"
local beam=Instance.new("Beam")
local fromAttachment=Instance.new("Attachment",root)
local toAttachment=Instance.new("Attachment",workspace.Terrain)
]=]..tutorial:sub(tutorial:find("local function pointAt(",1,true),tutorial:find("local function myPlot()",1,true)-1)..[=[
pointAt(model:FindFirstChild("Workbench1"))
assert((toAttachment.WorldPosition-plot.BenchParts[1].Position).Magnitude<.01)
toAttachment:Destroy() beam:Destroy() player.Character:Destroy()
end
for i=1,PLOT_COUNT do buildPlot(i) end
world:Destroy()
return "Six plots, 72 slots, four floors, prompts, save roundtrip and tutorial target passed"
]=]
assert(tutorial:find('pointAt(plot:FindFirstChild("Workbench1"))',1,true))
return assert(loadstring(code))()
