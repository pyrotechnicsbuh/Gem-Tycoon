-- Persistent targeted gifts. MessagingService carries a wake-up only, never commands.
-- The player's saved sequence is committed with the rewards before pruning mail.
local Mail = {}
function Mail.new(db, services)
	local self = {}
	local busy, dirty, leaving = {}, {}, {}
	local function key(id) return "U"..id end
	function self.enqueue(id, gift, token)
		local ok, box = pcall(function()
			return db:UpdateAsync(key(id), function(old)
				local b = old or {seq=0, items={}, recent={}}
				if table.find(b.recent,token) then return b,{id} end
				if #b.items>=200 then return nil end
				b.seq+=1
				table.insert(b.items,{seq=b.seq,gift=gift})
				table.insert(b.recent,token)
				if #b.recent>64 then table.remove(b.recent,1) end
				return b,{id}
			end)
		end)
		if not ok then return false,"Delivery unconfirmed. Retry the same gift." end
		if not box then return false,"Recipient queue is full" end
		return true,"Gift queued"
	end
	function self.ack(id,seq)
		if not seq or seq<1 then return end
		local ok,err=pcall(function()
			db:UpdateAsync(key(id),function(b)
				if not b or not b.items[1] or b.items[1].seq>seq then return nil end
				while b.items[1] and b.items[1].seq<=seq do table.remove(b.items,1) end
				return b,{id}
			end)
		end)
		if not ok then warn("Gift cleanup deferred",err) end
	end
	function self.stop(player)
		leaving[player]=true
		dirty[player]=nil
	end
	setmetatable(leaving,{__mode="k"})
	function self.read(player)
		if not player or leaving[player] or not services.ready(player) then return end
		if busy[player] then dirty[player]=true return end
		busy[player]=true
		local ok,err=pcall(function()
			local options=Instance.new("DataStoreGetOptions")
			options.UseCache=false
			local b=db:GetAsync(key(player.UserId),options)
			local prof=services.ready(player)
			if not prof or leaving[player] or not b or not b.items[1] then return end
			local changed=false
			for _,entry in ipairs(b.items) do
				if entry.seq>(prof.AdminGiftSeq or 0) then
					if not services.apply(player,prof,entry.gift) then break end
					prof.AdminGiftSeq=entry.seq
					changed=true
				end
			end
			if changed then services.save(player)
			elseif b.items[1].seq<=(prof.AdminGiftSeq or 0) then services.cleanup(player) end
		end)
		busy[player]=nil
		if not ok then warn("Gift delivery deferred",err) end
		if dirty[player] then dirty[player]=nil task.defer(self.read,player) end
	end
	return self
end
return Mail