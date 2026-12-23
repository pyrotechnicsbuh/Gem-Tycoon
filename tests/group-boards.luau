-- Studio Edit, or pass the main and RewardsUI sources to the Luau CLI.
-- No real joins, remote calls or DataStore operations.
local main,ui=...
main=main or game.ServerScriptService.GemTycoonMain.Source
ui=ui or game.StarterPlayer.StarterPlayerScripts.RewardsUI.Source
local function section(src,first,last)
	local i=assert(src:find(first,1,true),first)
	return src:sub(i,assert(src:find(last,i+#first,true),last)-1).."\n"
end
assert(main:find('"LB_RobuxSpent_v1"',1,true))
assert(main:find('"LB_TotalEarned_v1"',1,true) and main:find('"LB_Playtime_v1"',1,true))
local code=[=[
local Social={Onboard=function() end}
local SNOW={gemReward=function(_,n) return n end}
local player={UserId=1}
function player:SetAttribute(key,val) self[key]=val end
function player:GetAttribute(key) return self[key] end
local p={PendingCrates={}}
local profile,saveAllowed,groupMember={[player]=p},{[player]=true},{}
local wallet={Value=0}
local function getStat() return wallet end
local task={defer=function() end}
local function notify() end
local RARITIES={[3]={Name="Rare"}}
]=]..section(main,"local GROUP_ID =","local VIP_GAMEPASS_ID")
..section(main,"function Social.TryGroupOffer(","-- Stash upgrades:")
..section(main,"function Social.GroupReward(","-- Runs after a player's save loads")
..section(main,"function SNOW.BoardScore(","-- Side = where the #1")
..[=[
-- Returning player and claimed reward both suppress the offer.
p.TutorialDone=true
Social.TryGroupOffer(player,true)
assert(not player.GroupOfferReady)
p.GroupOfferStage="waiting"
p.GroupRewardClaimed=true
Social.TryGroupOffer(player,true)
assert(not player.GroupOfferReady)
p.GroupRewardClaimed=false
p.TutorialDone=false
p.GroupOfferStage="waiting"
Social.TryGroupOffer(player,true)
assert(p.GroupOfferStage=="placed" and not player.GroupOfferReady)
p=table.clone(p)
profile[player]=p
p.TutorialDone=true
Social.TryGroupOffer(player,false)
assert(player.GroupOfferReady and p.GroupOfferStage==nil)
player.GroupOfferReady=nil
Social.TryGroupOffer(player,true)
assert(not player.GroupOfferReady)
local totals={TotalEarned=40005,Playtime=7200,RobuxSpent=500}
assert(SNOW.BoardScore({},"TotalEarned")==0 and SNOW.BoardScore({},"Playtime")==0)
assert(SNOW.BoardScore(totals,"TotalEarned")==40005 and SNOW.BoardScore(totals,"Playtime")==7200)
totals.BoardStartV2={TotalEarned=40005,Playtime=7200}
totals.TotalEarned+=40.5
totals.Playtime+=10
assert(SNOW.BoardScore(totals,"TotalEarned")==40045 and SNOW.BoardScore(totals,"Playtime")==7210)
assert(SNOW.BoardScore(totals,"RobuxSpent")==500 and totals.Playtime==7210)

-- Mock the join dialog, cooldown, server membership check and tutorial GUI.
local Enum={GroupMembershipStatus={None=0,Joined=1,JoinRequestPending=2,AlreadyMember=3}}
local groupId,answer,calls,waits,offers=GROUP_ID,0,0,0,0
local panel,calendar,mainMenu={},{},{}
local claim,M={}, {notice=function() end}
local function message() end
local GroupService={PromptJoinAsync=function(_,id) assert(id==GROUP_ID) return answer end}
local shopFunction={}
function shopFunction:InvokeServer(action)
	if action=="GroupInfo" then return {ok=true,groupId=GROUP_ID,claimed=p.GroupRewardClaimed} end
	assert(action=="ClaimGroup")
	calls+=1
	if calls==1 then return {ok=false,retry=true} end
	return Social.GroupReward(player)
end
local gui={Parent={FindFirstChild=function() return waits==0 end}}
local function showGroupOffer() offers+=1 end
function task.wait() waits+=1 end
function player:IsInGroupAsync() return self.member end
]=]..section(ui,"local joining=false","join.Activated:Connect")
..section(ui,"local offered=false",'player:GetAttributeChangedSignal("GroupOfferReady")')
..[=[
checkGroupOffer()
assert(offers==0)
player.GroupOfferReady=true
checkGroupOffer()
assert(offers==0)
player.TutorialDone=true
player.member=true
checkGroupOffer()
assert(offers==0 and waits==1)
offered=false
player.member=false
checkGroupOffer()
checkGroupOffer()
assert(offers==1)
groupAction(true)
answer=2
groupAction(true)
assert(calls==0 and wallet.Value==0)
answer=1
groupAction(true)
assert(calls==2 and waits==2 and claim.Text=="Claimed")
answer=3
groupAction(true)
groupAction(false)
assert(wallet.Value==50 and #p.PendingCrates==1 and p.PendingCrates[1]==3)
assert(groupMember[player] and p.GroupRewardClaimed)
return "Group offer, join retries, one-time reward and lifetime leaderboard scores passed"
]=]
return assert(loadstring(code))()
