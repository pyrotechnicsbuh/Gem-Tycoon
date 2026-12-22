-- Isolated referral and claim tests using the production functions with mock players and stores.
local src=... or game.ServerScriptService.GemTycoonMain.Source
local function section(first,last)
	local i=assert(src:find(first,1,true),first)
	return src:sub(i,assert(src:find(last,i+#first,true))-1).."\n"
end
local code=[=[
local now=1000
local os={time=function() return now end}
local game={GetService=function() return {IsStudio=function() return true end} end}
local records={}
local db={}
function db:GetAsync(k) return records[k] end
function db:UpdateAsync(k,fn)
	local new=fn(records[k] and table.clone(records[k]))
	if new then records[k]=new end
	return new
end
local DataStoreService={GetDataStore=function() return db end}
local DATASTORE_NAME="Mock"
local p={UserId=7}
function p:GetAttribute(k) return self[k] end
function p:SetAttribute(k,v) self[k]=v end
local connected=true
local Players={GetPlayerByUserId=function(_,id) if id==7 and connected then return p end end}
local profile,saveAllowed={[p]={PendingCrates={}}},{[p]=true}
local Social={Friends={},RunIncome=function() return 100 end}
local SNOW={Grave={}}
local titleHooks={bonus=function() return 0 end,unlock=function(player,id)
	assert(player==p and id=="Trendsetter" and profile[p].InviteTier==10)
	profile[p].title=id
end}
local function ownsPass() return false end
local function notify() end
local function retry(f) return pcall(f) end
local function savePlayer() return true end
]=]..section("local function plotIncome(","local function benchCount(")
..section("-- Friend referrals.","-- Christmas 2026. All rewards")
..[=[
local function join(uid,ref,friend)
	Social.RecordInvite({UserId=uid,GetJoinData=function() return {ReferredByPlayerId=ref} end,
		IsFriendsWithAsync=function(_,id) return id==ref and friend end})
end
local function claim(n) return Social.ClaimInvite(p,n).ok end
Social.ReadInvites(p)
join(7,7,true) join(8,nil,true) join(9,7,false) join(10,0,true)
assert(p.InviteCount==0 and not claim(3))
join(11,7,true) join(11,7,true) join(12,7,true)
assert(p.InviteCount==2 and not claim(3))
join(13,7,true)
saveAllowed[p]=false
assert(not claim(3))
saveAllowed[p]=true
assert(not claim(5) and not claim("3") and claim(3) and not claim(3))
local plot={Owner=p,Stands=1,StandGems={{}}}
assert(plotIncome(plot)==200 and plotIncome(plot,true)==100 and plotIncome(plot,false,true)==100)
assert(profile[p].Boosts.InviteCash==1900 and not profile[p].title)
connected=false
for id=14,25 do join(id,7,true) end
assert(p.InviteCount==3 and #records.u_7==10)
connected=true
Social.ReadInvites(p)
assert(p.InviteCount==10 and not claim(10) and claim(5) and not claim(5))
assert(profile[p].PendingCrates[1]==5 and not profile[p].title)
assert(claim(10) and not claim(10))
assert(profile[p].title=="Trendsetter" and profile[p].PendingCrates[2]==6)
assert(#profile[p].PendingCrates==2 and profile[p].Boosts.InviteCash==3700)
now=3700
assert(plotIncome(plot)==100)
profile[p]=table.clone(profile[p])
p.InviteCount=nil p.InviteTier=nil
Social.ReadInvites(p)
assert(p.InviteTier==10 and not claim(10) and not claim(3))
return "Invite tests passed"
]=]
return assert(loadstring(code))()
