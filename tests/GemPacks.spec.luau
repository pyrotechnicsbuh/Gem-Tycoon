-- Edit mode only. No purchases, player changes or DataStore access.
local main=game.ServerScriptService.GemTycoonMain.Source
local ui=game.StarterPlayer.StarterPlayerScripts.GemIndexUI.Source
local catalog=game.ReplicatedStorage.RobuxStore.Source
assert(loadstring(main))
assert(loadstring(ui))
local store=assert(loadstring(catalog))()
local grant=assert(main:match("(function Social.GemPackReceipt.-\nend)"))
local run=assert(loadstring([[
local pack=...
local player,prof,gems={},{},{Value=0}
local Social,profile,saveAllowed={},{[player]=prof},{}
local saved=false
local function getStat() return gems end
local function savePlayer() return saved end
local function notify() end
local formatNumber=tostring
]]..grant.."\n"..[[
local function buy(id)
 return Social.GemPackReceipt(player,{PurchaseId=id,CurrencySpent=pack.Price},pack)
end
local decisions=Enum.ProductPurchaseDecision
assert(buy("A")==decisions.NotProcessedYet and gems.Value==0)
saveAllowed[player]=true
assert(buy(nil)==decisions.NotProcessedYet and gems.Value==0)
assert(buy("A")==decisions.NotProcessedYet and gems.Value==pack.Amount)
saved=true
assert(buy("A")==decisions.PurchaseGranted and gems.Value==pack.Amount)
assert(buy("B")==decisions.PurchaseGranted and gems.Value==pack.Amount*2)
assert(prof.RobuxSpent==pack.Price*2 and prof.ProductRobux==pack.Price*2)
]]))
assert(#store.Gems==5)
for i,p in ipairs(store.Gems) do
 assert(p.Amount==({500,2500,10000,25000,50000})[i])
 assert(p.Price==({29,99,299,649,1199})[i])
 if p.ProductId>0 then
  assert(store.ByProduct[p.ProductId].Kind=="Gems" and store.ByProduct[p.ProductId].Item==p)
  assert(p.IconId>=0) -- zero selects the native crystal pile
 end
 run(p)
end

-- Isolated card rendering with a local catalog copy and stubbed marketplace.
local function fn(start)
 local i=assert(ui:find("local function "..start.."(",1,true),start)
 return assert(ui:sub(i):match("^(.-\n%s*end)")).."\n"
end
local function part(start,stop)
 local i=assert(ui:find(start,1,true),start)
 local j=assert(ui:find(stop,i+#start,true),stop)
 return ui:sub(i,j-1).."\n"
end
local chunk=[[
local Store=...
local grid=Instance.new("Frame")
local CARD,GOLD,DARK,GREEN,TAB_OFF=Color3.new(),Color3.new(),Color3.new(),Color3.new(),Color3.new()
local task={spawn=function(f) f() end}
local MarketplaceService={GetProductInfo=function(_,id)
 for _,pack in Store.Gems do if pack.ProductId==id then return {IsForSale=true,PriceInRobux=pack.Price} end end
end}
for i,pack in Store.Gems do
 if pack.ProductId==0 then pack.ProductId=i pack.IconId=0 end
end
]]..part("local function formatMoney(n)","\nend\n").."\nend\n"..fn("corner")..fn("stroke")..part("local function label(parent, text, size, color, font, h)","-- the real Robux price")..part("local function card(order, title","-- Pick who gets a gift")..part("local function fillGems()","local function fillPotions()")..[[
assert(fillGems()==5)
for i,p in Store.Gems do
 local c=grid[p.Key]
 assert(c.LayoutOrder==i and c:FindFirstChild("Crystals",true))
 assert(#c:FindFirstChild("CrystalPile",true):GetChildren()==i)
 local b=c:FindFirstChildOfClass("TextButton")
 assert(b.Active and b.Text=="Buy "..formatMoney(p.Price).." R$")
end
grid:Destroy()
return "Five isolated cards built and buttons matched mock prices"
]]
return assert(loadstring(chunk))(store)
