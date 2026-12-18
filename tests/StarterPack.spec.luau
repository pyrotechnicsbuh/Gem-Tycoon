-- Run this chunk from Studio's Edit-mode command bar. Reads synced source and uses only in-memory mock players.
local s=game.ServerScriptService.GemTycoonMain.Source
local function part(start,stop)
 local i=assert(s:find(start,1,true),start)
 local j=assert(s:find(stop,i+#start,true),stop)
 return s:sub(i,j-1).."\n"
end
local body=[[
local item=...
local player={SetAttribute=function(self,k,v) self[k]=v end,GetAttribute=function(self,k)return self[k] end}
local Social,profile,saveAllowed,plotOf={},{},{},{}
local task={defer=function()end}
local cash,gems={Value=0},{Value=0}
local function getStat(p,k) return k=="Cash" and cash or gems end
local function notify() end
local saved=false
local function savePlayer() return saved end
local ReplicatedStorage={}
local function require()return {StarterPack=item}end
local prompts=0
local MarketplaceService={PromptProductPurchase=function()prompts+=1 end}
local function canBuyPaidRandom()return true end
local prof={PendingCrates={}}
profile[player]=prof plotOf[player]={Owner=player}
]]..part("function Social.GrantStarter","-- Closing the prompt")
..part("function Social.RecordStorePurchase","function Social.DeliverPassGift")
..part("function Social.ParseGift(input)","Social.ApplyGift=grant")..[[
local function prompt()
 local action="PromptStarter"
]]..part('if action == "PromptStarter"','if action == "StoreState"')..[[
end
local function receipt()
 local entry={Kind="Starter",Item=item}
 return Social.StoreReceipt(player,{PurchaseId="mock",CurrencySpent=item.Price},entry,{})
end
local gift=Social.ParseGift("/starterpack")
assert(gift.kind=="starterpack")
assert(not prompt().ok and not grant(player,prof,gift,true))
saveAllowed[player]=true
assert(prompt().ok and not prompt().ok and prompts==1)
assert(not grant(player,prof,gift,true))
assert(receipt()==Enum.ProductPurchaseDecision.NotProcessedYet)
saved=true
assert(receipt()==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(prof.RobuxSpent==item.Price and prof.ProductRobux==item.Price)
assert(not prompt().ok)
local ok,msg=grant(player,prof,gift,true)
assert(ok and msg and prof.StarterBought and player.StarterOwned)
assert(cash.Value==item.Cash and gems.Value==item.Gems and #prof.PendingCrates==1)
assert(prof.PermanentGear.FusionCoil and prof.Gear.FusionCoil)
prof={PendingCrates={}} profile[player]=prof player.StarterOwned=nil
assert(grant(player,prof,gift,true))
assert(grant(player,prof,gift,true))
assert(not prompt().ok and prompts==1)
assert(receipt()==Enum.ProductPurchaseDecision.PurchaseGranted)
assert(cash.Value==item.Cash*2 and gems.Value==item.Gems*2 and #prof.PendingCrates==1)
assert(prof.PendingCrates[1].Seconds==30 and prof.PendingCrates[1].Rarity==4)
return "Passed unavailable data, double prompt, gift during checkout, failed save/retry, paid then gift, gift twice then receipt, reward counts"
]]
return assert(loadstring(body))(assert(loadstring(game.ReplicatedStorage.RobuxStore.Source))().StarterPack)
