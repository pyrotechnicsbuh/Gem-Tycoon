--[[
	Gem Tycoon: the "next goal" shown on screen until your first prestige.
	Sets the GoalText, GoalNow, GoalMax and GoalKind attributes that Showtime draws.
]]
local EarlyGame = {}

local Players = game:GetService("Players")

-- Next goal: the free Epic crate, then stands 4 and 5, then the first prestige
function EarlyGame.start(api)
	local function goal(player)
		local plot, prof = api.plots[player], api.profile[player]
		local opened = plot and prof and prof.Unboxed or 0
		if opened >= 2 and opened < 5 and not prof.StarterEpic then
			local left = 5 - opened
			return "OPEN " .. left .. " MORE " .. (left == 1 and "CRATE" or "CRATES") .. " = FREE EPIC!", opened - 2, 3, "Crates"
		end
		if not plot or not prof or not prof.TutorialDone or api.prestige(player) > 0 then return nil end
		local gems, cash = api.stat(player, "Gems"), api.stat(player, "Cash")
		if not gems or not cash then return nil end
		local price = api.standPrices[plot.Stands - api.startStands + 1]
		if plot.Stands < 5 and price then
			return "Display stand #" .. (plot.Stands + 1), gems.Value, price, "Gems"
		end
		local cost = api.prestigeCost(0)
		if cash.Value < cost then return "Your first prestige", cash.Value, cost, "Cash" end
		local needs, met = api.needs(player)
		if met then return "PRESTIGE READY! Tap Prestige", 1, 1, "Done" end
		local missing = {}
		for _, n in ipairs(needs) do if not n.Have then table.insert(missing, n.Name) end end
		return "Find for prestige: " .. table.concat(missing, ", "), 0, 1, "Find"
	end
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in ipairs(Players:GetPlayers()) do
				local ok, text, now, max, kind = pcall(goal, player)
				if not ok then text = nil end
				player:SetAttribute("GoalNow", text and now or nil)
				player:SetAttribute("GoalMax", text and max or nil)
				player:SetAttribute("GoalKind", text and kind or nil)
				player:SetAttribute("GoalText", text)
			end
		end
	end)
end

return EarlyGame
