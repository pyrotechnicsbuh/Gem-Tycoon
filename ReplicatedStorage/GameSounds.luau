--[[
	Gem Tycoon: the game's own sound effects.
	All effects sit in one audio file (SHEET). Each name below is the part of it to play, in seconds.
	Until that file has loaded, or if SHEET is 0, a soft built-in Roblox sound is used instead.

	GameSounds.play(name, speed, volume, parent, reach)
	  parent = a part, for a sound that comes from that spot (reach = how far it carries, in studs)
]]
local GameSounds = {}

local SHEET = 110929690307065
local REGIONS = {
	Grab = { 0.15, 0.6 },      -- pick up a crate
	Place = { 0.85, 1.49 },    -- set it on the workbench
	Land = { 1.74, 2.64 },     -- a crate hits the ground
	LandBig = { 2.89, 4.89 },  -- a Rare or better one does
	Fall = { 5.14, 6.84 },     -- air while it falls
	Tick = { 7.09, 7.35 },     -- wood knock: holding a button, countdowns
	Reel = { 7.6, 7.67 },      -- reel passing a tile
	Ready = { 7.92, 9.22 },    -- crate ready, goal reached
	Open = { 9.47, 10.52 },    -- the lid pops
	Gem = { 10.77, 12.77 },    -- a gem lands on its stand
	Coin = { 13.02, 13.48 },
	Payday = { 13.73, 16.08 }, -- first cash ever
	Note = { 16.33, 17.53 },   -- one marimba note, for little tunes
	Beat = { 17.78, 18.27 },   -- heartbeat drum before a big reveal
	Reveal = { 18.52, 22.02 }, -- Legendary and Secret reveals
	Lose = { 22.27, 23.52 },
}
-- { built-in file, speed, volume }
local BACKUP = {
	Grab = { "swoosh.wav", 1.25, 0.8 }, Place = { "Kerplunk.wav", 0.8, 0.8 }, Land = { "Kerplunk.wav", 0.6, 0.7 }, LandBig = { "Kerplunk.wav", 0.5, 0.9 },
	Fall = { "swoosh.wav", 0.55, 0.6 }, Tick = { "clickfast.wav", 1, 0.7 }, Reel = { "button.wav", 1, 0.6 }, Ready = { "electronicpingshort.wav", 1.5, 0.8 },
	Open = { "snap.wav", 0.9, 0.8 }, Gem = { "electronicpingshort.wav", 1.26, 0.7 }, Coin = { "electronicpingshort.wav", 1.8, 0.5 },
	Payday = { "victory.wav", 1, 0.8 }, Note = { "electronicpingshort.wav", 1, 0.9 }, Beat = { "electronicpingshort.wav", 0.4, 0.8 },
	Reveal = { "victory.wav", 1, 0.8 }, Lose = { "electronicpingshort.wav", 0.55, 0.9 },
}
GameSounds.Names = REGIONS

local Debris = game:GetService("Debris")
local id = "rbxassetid://" .. SHEET
local loaded = false
if SHEET ~= 0 then
	if game:GetService("RunService"):IsServer() then
		loaded = true -- players load it themselves
	else
		task.spawn(function()
			local first = Instance.new("Sound")
			first.SoundId = id
			first.Parent = game:GetService("SoundService")
			for _ = 1, 60 do
				if first.IsLoaded and first.TimeLength > 0 then loaded = true break end
				task.wait(0.5)
			end
			-- kept in place so the file stays in memory
		end)
	end
end

function GameSounds.play(name, speed, volume, parent, reach)
	local region, backup = REGIONS[name], BACKUP[name]
	if not region then warn("Unknown sound: " .. tostring(name)) return nil end
	speed, volume = speed or 1, volume or 0.6
	local s = Instance.new("Sound")
	s.Name = "Sound_" .. name
	if loaded then
		s.SoundId = id
		s.PlaybackRegionsEnabled = true
		s.PlaybackRegion = NumberRange.new(region[1], region[2])
		s.PlaybackSpeed, s.Volume = speed, volume
	else
		s.SoundId = "rbxasset://sounds/" .. backup[1]
		s.PlaybackSpeed, s.Volume = speed * backup[2], volume * backup[3]
	end
	if parent then
		s.RollOffMode, s.RollOffMinDistance, s.RollOffMaxDistance = Enum.RollOffMode.InverseTapered, 12, reach or 90
	end
	s.Parent = parent or game:GetService("SoundService")
	s:Play()
	Debris:AddItem(s, (region[2] - region[1]) / speed + 1.5)
	return s
end

return GameSounds
