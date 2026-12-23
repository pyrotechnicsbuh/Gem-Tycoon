--[[
	Gem Tycoon: chunky, Roblox-style models for gems, built from parts.

	GemModels.Apply(root, id, scale) builds the model for gem `id` around `root`
	(the stand display part or a tool handle), welds every piece to it and hides root.
	Returns true if this gem has a model, false to keep the old plain shape.

	- Pieces tagged "Tint" use the gem's own colour (root.Color, which already has
	  any mutation tint), so mutations still show, and Rainbow gems cycle them (GemFX).
	- Every model fits roughly a 1x1x1 box, scaled by root's size.
	- Shapes are random-looking but fixed per gem (seeded by its id).
]]

local GemModels = {}

local DEG = math.rad
local V = Vector3.new
local CF = CFrame.new
local ANG = CFrame.Angles
local function rgb(r, g, b) return Color3.fromRGB(r, g, b) end
local M = Enum.Material

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local STONE = rgb(112, 112, 120)
local DARK_STONE = rgb(78, 78, 86)

local function hash(s)
	local h = 7
	for i = 1, #s do h = (h * 31 + s:byte(i)) % 2147483647 end
	return h
end

------------------------------------------------------------------
-- Builder: places pieces relative to the gem's centre, in a 1-stud unit box
------------------------------------------------------------------
local B = {}
B.__index = B

local SHAPES = { Ball = Enum.PartType.Ball, Cylinder = Enum.PartType.Cylinder, Block = Enum.PartType.Block }

function B:r(a, b)
	return a + self.rng:NextNumber() * (b - a)
end

-- kind: "Block" | "Ball" | "Egg" (stretchable ball) | "Cylinder" (axis = X) | "Wedge" (high side +Z) | "Corner" (peak at +X,-Z)
function B:part(kind, size, cf, color, material, props)
	local p
	if kind == "Wedge" then
		p = Instance.new("WedgePart")
	elseif kind == "Corner" then
		p = Instance.new("CornerWedgePart")
	else
		p = Instance.new("Part")
		p.Shape = SHAPES[kind] or Enum.PartType.Block
		if kind == "Egg" then -- a ball that can be stretched (plain balls are always round)
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
	end
	p.Name = "GemPiece"
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Size = size * self.s
	p.CFrame = self.o * CF(cf.Position * self.s) * cf.Rotation
	p.Color = color
	p.Material = material or M.SmoothPlastic
	if props then
		for k, v in pairs(props) do
			if k == "Tint" then
				p:SetAttribute("Tint", v)
			else
				p[k] = v
			end
		end
	end
	-- A Weld (not a WeldConstraint): it stores the offset itself, so the piece stays in place even
	-- when the root is moved before it's in the world (field crates, carried gems and crates)
	local w = Instance.new("Weld")
	w.Part0 = self.root
	w.Part1 = p
	w.C0 = self.root.CFrame:ToObjectSpace(p.CFrame)
	w.Parent = p
	if self.orbit then p:SetAttribute("OrbitSpeed",self.orbit) end
	p.Parent = self.root
	return p
end

-- Square pyramid: base centred on cf, pointing along cf's +Y (4 corner wedges)
local QUADS = { { 1, 1, 90 }, { 1, -1, 180 }, { -1, -1, 270 }, { -1, 1, 0 } }
function B:pyramid(cf, w, h, color, mat, props)
	for _, q in ipairs(QUADS) do
		self:part("Corner", V(w / 2, h, w / 2), cf * CF(q[1] * w / 4, h / 2, q[2] * w / 4) * ANG(0, DEG(q[3]), 0), color, mat, props)
	end
end

-- Crystal: square shaft with a pointed tip, standing on cf along +Y
function B:crystal(cf, w, len, tip, color, mat, props)
	self:part("Block", V(w, len, w), cf * CF(0, len / 2, 0), color, mat, props)
	self:pyramid(cf * CF(0, len, 0), w, tip, color, mat, props)
end

-- Faceted cut gem: flat table on top, sloped crown, pointed bottom. cf = the widest line (girdle)
function B:cut(cf, w, crownH, pavH, color, mat, props)
	local t = w * 0.55
	local e = (w - t) / 2
	self:part("Block", V(t, crownH, t), cf * CF(0, crownH / 2, 0), color, mat, props)
	for i = 0, 3 do
		self:part("Wedge", V(t, crownH, e), cf * ANG(0, DEG(90 * i), 0) * CF(0, crownH / 2, -(t + e) / 2), color, mat, props)
	end
	for _, q in ipairs(QUADS) do
		self:part("Corner", V(e, crownH, e), cf * CF(q[1] * (t + e) / 2, crownH / 2, q[2] * (t + e) / 2) * ANG(0, DEG(q[3]), 0), color, mat, props)
	end
	self:pyramid(cf * ANG(math.pi, 0, 0), w, pavH, color, mat, props)
end

-- Flat triangle between three points, built from two thin wedges
function B:tri(p1, p2, p3, color, mat, props)
	local ab, ac, bc = p2 - p1, p3 - p1, p3 - p2
	local d1, d2, d3 = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	-- the longest side goes between p2 and p3
	if d1 > d2 and d1 > d3 then p1, p3 = p3, p1 elseif d2 > d3 and d2 > d1 then p1, p2 = p2, p1 end
	ab, ac, bc = p2 - p1, p3 - p1, p3 - p2
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	self:part("Wedge", V(0.026, height, math.abs(ab:Dot(back))), CFrame.fromMatrix((p1 + p2) / 2, right, up, back), color, mat, props)
	self:part("Wedge", V(0.026, height, math.abs(ac:Dot(back))), CFrame.fromMatrix((p1 + p3) / 2, -right, up, -back), color, mat, props)
end

-- Lumpy rock: one main block plus a few smaller blocks. Returns the main block's frame and size (for specks)
function B:chunk(cf, size, color, mat, lumps, props, noTurn)
	local mainCF = noTurn and cf or cf * ANG(0, DEG(self:r(-20, 20)), 0)
	self:part("Block", size, mainCF, color, mat, props)
	for _ = 1, lumps or 3 do
		local ls = size * V(self:r(0.45, 0.65), self:r(0.45, 0.7), self:r(0.45, 0.65))
		local off = V(self:r(-0.5, 0.5) * size.X, self:r(-0.3, 0.1) * size.Y, self:r(-0.5, 0.5) * size.Z)
		local shade = color:Lerp(self:r(0, 1) > 0.5 and WHITE or BLACK, self:r(0, 0.08))
		self:part("Block", ls, mainCF * CF(off) * ANG(DEG(self:r(-25, 25)), DEG(self:r(0, 90)), DEG(self:r(-25, 25))), shade, mat, props)
	end
	return mainCF, size
end

-- Little cubes poking out of a block's sides and top (ore specks)
local FACES = { Vector3.xAxis, Vector3.zAxis, -Vector3.xAxis, Vector3.yAxis, -Vector3.zAxis }
function B:specks(cf, size, n, color, mat, sMin, sMax, props)
	for i = 1, n do
		local f = FACES[(i - 1) % #FACES + 1]
		local c = self:r(sMin, sMax)
		local x, y, z = self:r(-0.32, 0.32) * size.X, self:r(-0.25, 0.32) * size.Y, self:r(-0.32, 0.32) * size.Z
		if f.X ~= 0 then x = f.X * size.X / 2 elseif f.Y ~= 0 then y = size.Y / 2 else z = f.Z * size.Z / 2 end
		self:part("Block", V(c, c, c), cf * CF(x, y, z) * ANG(DEG(self:r(0, 45)), DEG(self:r(0, 45)), DEG(self:r(0, 45))), color, mat, props)
	end
end

-- Crystal pointed at both ends, centred on cf
function B:shard(cf, w, len, tip, color, mat, props)
	self:part("Block", V(w, len, w), cf, color, mat, props)
	self:pyramid(cf * CF(0, len / 2, 0), w, tip, color, mat, props)
	self:pyramid(cf * CF(0, -len / 2, 0) * ANG(math.pi, 0, 0), w, tip, color, mat, props)
end

-- Octahedron (two pyramids base to base), centred on cf
function B:octa(cf, w, h, color, mat, props)
	self:pyramid(cf, w, h / 2, color, mat, props)
	self:pyramid(cf * ANG(math.pi, 0, 0), w, h / 2, color, mat, props)
end

-- Ring standing up, facing Z (n blocks around a circle)
function B:ring(cf, radius, thick, n, color, mat, props)
	local seg = 2 * math.pi * radius / n * 1.08
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		self:part("Block", V(seg, thick, thick), cf * CF(math.cos(a) * radius, math.sin(a) * radius, 0) * ANG(0, 0, a + math.pi / 2), color, mat, props)
	end
end

-- Puffy heart facing Z, centred on cf. a = size of the square part
function B:heart(cf, a, thick, color, mat, props)
	local k = a / (2 * math.sqrt(2))
	self:part("Block", V(a, a, thick), cf * CF(0, -k * 0.6, 0) * ANG(0, 0, DEG(45)), color, mat, props)
	for _, s in ipairs({ -1, 1 }) do
		self:part("Egg", V(a * 1.02, a * 1.02, thick * 1.15), cf * CF(s * k, k * 0.4, 0), color, mat, props)
	end
end

-- Flat star facing Z (n points), centred on cf
function B:star(cf, points, len, w, thick, color, mat, props)
	self:part("Cylinder", V(thick, w * 1.9, w * 1.9), cf * ANG(0, DEG(90), 0), color, mat, props)
	for i = 0, points - 1 do
		local a = i / points * math.pi * 2
		-- each point is a flat pyramid lying in the star's plane
		self:pyramid(cf * ANG(0, 0, -a) * CF(0, w * 0.7, 0), w, len, color, mat, props)
	end
end

-- Crown: a band with n spikes. spikes = { {height}, ... } or a number
function B:crown(color, mat, props, n, spikeH, inner, jewels)
	self:part("Cylinder", V(0.3, 0.82, 0.82), CF(0, -0.25, 0) * ANG(0, 0, DEG(90)), color, mat, props)
	if inner then
		self:part("Cylinder", V(0.32, 0.68, 0.68), CF(0, -0.24, 0) * ANG(0, 0, DEG(90)), inner, M.Fabric)
	end
	for i = 0, n - 1 do
		local a = i / n * math.pi * 2
		local h = type(spikeH) == "table" and spikeH[i % #spikeH + 1] or spikeH
		self:pyramid(CF(math.cos(a) * 0.33, -0.1, math.sin(a) * 0.33) * ANG(0, -a, 0), 0.18, h, color, mat, props)
		if jewels then
			self:part("Ball", V(0.12, 0.12, 0.12), CF(math.cos(a + math.pi / n) * 0.42, -0.25, math.sin(a + math.pi / n) * 0.42), jewels[i % #jewels + 1], M.Glass, { Reflectance = 0.3 })
		end
	end
end

-- Crystal cluster on a small rock. list = { {x, z, tiltX, tiltZ, width, length}, ... }
function B:cluster(rock, list, color, mat, props)
	if rock then
		self:chunk(CF(0, -0.38, 0), V(0.75, 0.25, 0.65), rock, M.Slate, 2)
	end
	for _, k in ipairs(list) do
		local cf = CF(k[1], rock and -0.3 or -0.42, k[2]) * ANG(DEG(k[3]), DEG(self:r(0, 90)), DEG(k[4]))
		self:crystal(cf, k[5], k[6], k[5] * 1.1, color, mat, props)
	end
end

-- The raw ore itself: a chunky lump of the metal, with lighter and darker nubs on it (no rock around it)
function B:ore(_, oreColor, oreMat, n, sMin, sMax, oreProps)
	local props = { Tint = true }
	if oreProps then for k, v in pairs(oreProps) do props[k] = v end end
	local cf, size = self:chunk(CF(0, -0.05, 0), V(0.75, 0.6, 0.7), oreColor, oreMat or M.SmoothPlastic, 4, props)
	local half = math.ceil((n or 8) / 2)
	self:specks(cf, size, half, oreColor:Lerp(WHITE, 0.25), oreMat or M.SmoothPlastic, sMin or 0.16, sMax or 0.24, props)
	self:specks(cf, size, (n or 8) - half, oreColor:Lerp(BLACK, 0.2), oreMat or M.SmoothPlastic, sMin or 0.16, sMax or 0.24, props)
	return cf, size
end

------------------------------------------------------------------
-- Models. c = the gem's colour (with mutation tint). Tag gem-coloured pieces T.
------------------------------------------------------------------
local T = { Tint = true }
local function with(a, b)
	local t = {}
	for k, v in pairs(a) do t[k] = v end
	for k, v in pairs(b) do t[k] = v end
	return t
end
local SHINY = with(T, { Reflectance = 0.25 })
local CLEAR = with(T, { Transparency = 0.15, Reflectance = 0.15 }) -- see-through crystal (Glass)
local METAL = with(T, { Reflectance = 0.35 })

local MODELS = {}

-- Keepsakes remain renderable after the seasonal map is gone.
MODELS.CandyCane=function(b)
	for i=0,5 do
		b:part("Block",V(.19,.17,.19),CF(-.2,-.48+i*.16,0),i%2==0 and WHITE or rgb(228,24,57),M.SmoothPlastic)
	end
	for i=1,7 do
		local a=i*math.pi/7
		b:part("Block",V(.19,.16,.19),CF(.04-.24*math.cos(a),.32+.24*math.sin(a),0)*ANG(0,0,-a),i%2==1 and WHITE or rgb(228,24,57),M.SmoothPlastic)
	end
end
MODELS.Snowflake=function(b,c)
	for i=1,6 do
		local arm=ANG(0,0,i*math.pi/3)
		b:part("Block",V(.075,.57,.11),arm*CF(0,.27,0),c,M.Ice)
		for _,s in ipairs({-1,1}) do
			b:part("Block",V(.05,.2,.08),arm*CF(.065*s,.39,0)*ANG(0,0,-s*.75),WHITE,M.Neon)
		end
	end
	b:part("Ball",V(.26,.26,.26),CF(),c,M.Neon)
end
MODELS.ChristmasOrnament=function(b,c)
	b:part("Ball",V(.92,.92,.92),CF(),c,M.Metal)
	b:part("Cylinder",V(.095,.94,.94),ANG(0,0,DEG(90)),rgb(255,209,71),M.Metal)
	b:part("Block",V(.24,.17,.24),CF(0,.48,0),rgb(255,204,61),M.Metal)
	b:ring(CF(0,.64,0),.1,.035,8,WHITE,M.Metal)
end
MODELS.GingerbreadMan=function(b,c)
	b:part("Ball",V(.52,.52,.52),CF(0,.34,0),c,M.SmoothPlastic)
	b:part("Block",V(.4,.51,.22),CF(0,-.08,0),c,M.SmoothPlastic)
	for _,s in ipairs({-1,1}) do
		b:part("Block",V(.43,.18,.2),CF(.31*s,.04,0)*ANG(0,0,.29*s),c,M.SmoothPlastic)
		b:part("Block",V(.2,.41,.22),CF(.18*s,-.41,0)*ANG(0,0,.43*s),c,M.SmoothPlastic)
		b:part("Ball",V(.075,.075,.075),CF(.095*s,.38,-.24),WHITE,M.SmoothPlastic)
		b:part("Ball",V(.09,.09,.09),CF(0,-.08+.1*s,-.12),s==1 and rgb(255,40,52) or rgb(36,221,110),M.Neon)
	end
	b:part("Block",V(.14,.035,.04),CF(0,.26,-.25),WHITE,M.SmoothPlastic)
end
MODELS.SantasHat=function(b,c)
	b:part("Cylinder",V(.22,1,1),CF(0,-.32,0)*ANG(0,0,DEG(90)),WHITE,M.Snow)
	for i=0,4 do
		local w=.87-i*.14
		b:part("Cylinder",V(.19,w,w),CF(.022*i*i,-.19+.14*i,0)*ANG(0,0,DEG(90-11*i)),c,M.Fabric)
	end
	b:part("Ball",V(.28,.28,.28),CF(.52,.33,0),WHITE,M.Snow)
end
MODELS.NorthStar=function(b,c)
	b:star(ANG(0,0,DEG(45)),4,.34,.175,.1,WHITE,M.Neon)
	b:star(CF(0,0,-.06),4,.57,.2,.12,c,M.Metal)
	b:part("Ball",V(.25,.25,.25),CF(0,0,-.15),WHITE,M.Neon)
end

-- Small gem lying around the map: an eight-sided cut with a flat top and a sharp point.
MODELS.GroundGem = function(b, c)
	local shine = { Reflectance = 0.08 }
	local deep = rgb(28, 150, 255)
	local function ring(i, r, y)
		local a = i * math.pi / 4
		return V(math.cos(a) * r, y, math.sin(a) * r)
	end
	for i = 0, 7 do
		local even = i % 2 == 0
		local t1, t2 = ring(i, 0.27, 0.38), ring(i + 1, 0.27, 0.38)
		local g1, g2 = ring(i, 0.47, 0.14), ring(i + 1, 0.47, 0.14)
		local side = c:Lerp(WHITE, even and 0.35 or 0.12)
		b:tri(V(0, 0.38, 0), t1, t2, c:Lerp(WHITE, 0.6), M.Glass, shine)
		b:tri(t1, g1, g2, side, M.Glass, shine)
		b:tri(t1, g2, t2, side, M.Glass, shine)
		b:tri(g1, g2, V(0, -0.48, 0), c:Lerp(deep, even and 0.55 or 1), M.Glass, shine)
	end
end

-- COMMON CRATE ------------------------------------------------------
MODELS.Dirt = function(b, c)
	b:chunk(CF(0, -0.1, 0), V(0.95, 0.55, 0.85), c, M.Ground, 3, T)
	-- a tiny sprout on top
	local green = rgb(95, 185, 70)
	b:part("Block", V(0.06, 0.25, 0.06), CF(0.1, 0.28, 0), green)
	b:part("Block", V(0.22, 0.04, 0.12), CF(0, 0.4, 0) * ANG(0, 0, DEG(-20)), green)
	b:part("Block", V(0.22, 0.04, 0.12), CF(0.2, 0.4, 0) * ANG(0, 0, DEG(20)), green)
end

MODELS.Stone = function(b, c)
	b:chunk(CF(0, -0.05, 0), V(0.9, 0.7, 0.85), c, M.Slate, 4, T)
end

MODELS.ClayLump = function(b, c)
	b:part("Ball", V(0.72, 0.72, 0.72), CF(-0.08, -0.1, 0), c, M.SmoothPlastic, T)
	b:part("Ball", V(0.55, 0.55, 0.55), CF(0.22, -0.18, 0.12), c:Lerp(BLACK, 0.05), M.SmoothPlastic, T)
	b:part("Ball", V(0.45, 0.45, 0.45), CF(0.05, 0.18, -0.08), c:Lerp(WHITE, 0.05), M.SmoothPlastic, T)
end

MODELS.Flint = function(b, c)
	b:chunk(CF(0, -0.2, 0), V(0.8, 0.45, 0.7), c, M.Slate, 2, T)
	-- a sharp knapped point on top
	b:pyramid(CF(0.05, 0.02, 0) * ANG(DEG(8), DEG(45), DEG(-10)), 0.38, 0.55, c:Lerp(rgb(40, 50, 70), 0.3), M.SmoothPlastic, SHINY)
end

MODELS.Coal = function(b, c)
	local cf, size = b:chunk(CF(0, -0.05, 0), V(0.8, 0.65, 0.75), c, M.Basalt, 4, T)
	b:specks(cf, size, 5, rgb(70, 70, 78), M.Foil, 0.08, 0.13, { Reflectance = 0.3 })
end

MODELS.Geode = function(b, c)
	b:part("Block", V(0.95, 0.8, 0.7), CF(0, 0, -0.05), rgb(140, 125, 112), M.Slate)
	b:part("Block", V(0.7, 0.6, 0.72), CF(0, 0.02, -0.08) * ANG(0, 0, DEG(45)), rgb(125, 112, 100), M.Slate)
	-- cracked-open face full of crystals
	b:part("Block", V(0.7, 0.58, 0.06), CF(0, 0.02, 0.3), c:Lerp(BLACK, 0.45), M.SmoothPlastic, T)
	local spots = { { -0.2, 0.15 }, { 0.15, 0.18 }, { 0, -0.05 }, { -0.18, -0.15 }, { 0.2, -0.12 } }
	for i, s in ipairs(spots) do
		b:pyramid(CF(s[1], s[2] + 0.02, 0.32) * ANG(DEG(90), DEG(45), 0) * ANG(DEG(b:r(-15, 15)), 0, DEG(b:r(-15, 15))),
			0.14 + 0.03 * (i % 2), 0.22, c, M.Glass, SHINY)
	end
end

MODELS.Fossil = function(b, c)
	b:part("Block", V(1, 0.75, 0.3), CF(0, 0, 0), rgb(150, 132, 108), M.Sandstone)
	b:part("Block", V(0.6, 0.4, 0.3), CF(0.3, -0.25, -0.02) * ANG(0, 0, DEG(20)), rgb(140, 122, 100), M.Sandstone)
	local bone = c:Lerp(WHITE, 0.4)
	local z = 0.16
	-- fish skeleton: head, spine, ribs, tail
	b:part("Ball", V(0.2, 0.2, 0.08), CF(-0.32, 0.02, z), bone, M.SmoothPlastic, T)
	b:part("Block", V(0.6, 0.05, 0.05), CF(0.02, 0.02, z), bone, M.SmoothPlastic, T)
	for i, len in ipairs({ 0.32, 0.28, 0.22, 0.15 }) do
		b:part("Block", V(0.04, len, 0.04), CF(-0.16 + (i - 1) * 0.12, 0.02, z) * ANG(0, 0, DEG(-12)), bone, M.SmoothPlastic, T)
	end
	b:part("Block", V(0.16, 0.04, 0.04), CF(0.38, 0.07, z) * ANG(0, 0, DEG(35)), bone, M.SmoothPlastic, T)
	b:part("Block", V(0.16, 0.04, 0.04), CF(0.38, -0.03, z) * ANG(0, 0, DEG(-35)), bone, M.SmoothPlastic, T)
end

MODELS.FoolsGold = function(b, c)
	-- pyrite grows in little cubes
	local cubes = { { 0.46, 0, -0.08, 0 }, { 0.36, 0.26, -0.12, 0.1 }, { 0.32, -0.2, -0.15, 0.22 }, { 0.26, 0.08, 0.22, 0.2 }, { 0.22, -0.28, 0.12, -0.18 } }
	for _, q in ipairs(cubes) do
		b:part("Block", V(q[1], q[1], q[1]), CF(q[2], q[3], q[4]) * ANG(DEG(b:r(-20, 20)), DEG(b:r(0, 90)), DEG(b:r(-20, 20))), c:Lerp(rgb(205, 150, 15), 0.7), M.SmoothPlastic, with(T, { Reflectance = 0.2 }))
	end
end

MODELS.SuspiciousRock = function(b, c)
	b:chunk(CF(0, -0.05, 0), V(0.95, 0.75, 0.8), c, M.Slate, 3, T, true)
	-- ...it has eyes
	for _, side in ipairs({ -1, 1 }) do
		b:part("Ball", V(0.26, 0.26, 0.26), CF(side * 0.15, 0.12, 0.38), WHITE, M.SmoothPlastic)
		b:part("Ball", V(0.11, 0.11, 0.11), CF(side * 0.15 + 0.04, 0.09, 0.5), BLACK, M.SmoothPlastic)
	end
end

-- UNCOMMON CRATE ----------------------------------------------------
MODELS.CopperOre = function(b, c)
	local cf, size = b:ore(STONE, c:Lerp(rgb(215, 110, 35), 0.5), M.SmoothPlastic, 8, 0.16, 0.24, { Reflectance = 0.08 })
	b:specks(cf, size, 2, rgb(80, 185, 150), M.SmoothPlastic, 0.1, 0.14) -- green patina
end

MODELS.TinOre = function(b, c)
	b:ore(DARK_STONE, c, M.Foil, 8, 0.15, 0.22, { Reflectance = 0.2 })
end

MODELS.IronOre = function(b, c)
	b:ore(rgb(128, 124, 122), c:Lerp(rgb(235, 175, 140), 0.5), M.SmoothPlastic, 9, 0.15, 0.22)
end

MODELS.SaltCrystal = function(b, c)
	-- salt grows as stacked cubes
	local cubes = { { 0.42, -0.05, -0.12, 0 }, { 0.34, 0.25, 0.12, -0.05 }, { 0.3, -0.25, -0.2, 0.15 }, { 0.26, 0.02, 0.2, 0.2 }, { 0.22, 0.22, -0.05, 0.25 }, { 0.2, -0.22, 0.18, -0.2 } }
	for i, q in ipairs(cubes) do
		b:part("Block", V(q[1], q[1], q[1]), CF(q[2], q[3], q[4]) * ANG(0, DEG(b:r(-25, 25)), 0),
			c:Lerp(rgb(200, 215, 235), (i % 3) * 0.12), M.Glass, with(T, { Transparency = 0.1 }))
	end
end

MODELS.SilverOre = function(b, c)
	b:ore(DARK_STONE, c, M.Foil, 8, 0.15, 0.23, { Reflectance = 0.45 })
end

MODELS.CobaltOre = function(b, c)
	b:ore(STONE, c, M.SmoothPlastic, 9, 0.15, 0.23, { Reflectance = 0.15 })
end

MODELS.PlatinumOre = function(b, c)
	b:ore(DARK_STONE, c, M.Foil, 6, 0.22, 0.3, { Reflectance = 0.5 })
end

MODELS.MithrilOre = function(b, c)
	local cf, size = b:ore(nil, c, M.SmoothPlastic, 7, 0.12, 0.18, { Reflectance = 0.35 })
	-- two little crystals growing out of the top
	b:crystal(cf * CF(-0.15, size.Y / 2 - 0.05, 0.05) * ANG(0, DEG(45), DEG(12)), 0.14, 0.18, 0.14, c, M.Glass, SHINY)
	b:crystal(cf * CF(0.12, size.Y / 2 - 0.05, -0.1) * ANG(DEG(-10), DEG(20), DEG(-15)), 0.11, 0.12, 0.1, c, M.Glass, SHINY)
end

MODELS.AncientCoin = function(b, c)
	-- a big old coin standing on its edge (cylinder axis = X, so it faces sideways)
	local face = ANG(0, DEG(90), 0)
	b:part("Cylinder", V(0.14, 0.95, 0.95), CF(0, 0, 0) * face, c, M.Foil, METAL)
	b:part("Cylinder", V(0.18, 0.72, 0.72), CF(0, 0, 0) * face, c:Lerp(BLACK, 0.18), M.Foil, METAL)
	b:part("Block", V(0.2, 0.2, 0.2), CF(0, 0, 0) * ANG(0, 0, DEG(45)), rgb(60, 40, 20), M.SmoothPlastic) -- square hole
	-- a few nicks in the rim
	for _, a in ipairs({ 30, 160, 250 }) do
		local r = math.rad(a)
		b:part("Block", V(0.08, 0.08, 0.2), CF(math.cos(r) * 0.47, math.sin(r) * 0.47, 0), c:Lerp(BLACK, 0.35), M.SmoothPlastic, T)
	end
end

-- RARE CRATE --------------------------------------------------------
MODELS.Quartz = function(b, c)
	b:cluster(nil, { { 0, 0, 0, 0, 0.26, 0.5 }, { 0.2, 0.08, 10, -28, 0.2, 0.32 }, { -0.2, -0.05, -12, 26, 0.18, 0.28 } }, c, M.Glass, CLEAR)
end

MODELS.Obsidian = function(b, c)
	-- sharp volcanic glass: chunky shards
	b:part("Block", V(0.6, 0.45, 0.5), CF(0, -0.22, 0) * ANG(0, DEG(15), DEG(8)), c, M.SmoothPlastic, with(T, { Reflectance = 0.06 }))
	b:part("Wedge", V(0.4, 0.6, 0.4), CF(-0.1, 0.25, 0.02) * ANG(0, DEG(-30), 0), c, M.SmoothPlastic, with(T, { Reflectance = 0.06 }))
	b:part("Wedge", V(0.3, 0.45, 0.3), CF(0.2, 0.15, -0.05) * ANG(0, DEG(150), DEG(-10)), c:Lerp(WHITE, 0.08), M.SmoothPlastic, with(T, { Reflectance = 0.06 }))
end

MODELS.Jade = function(b, c)
	-- a smooth polished pebble
	b:part("Egg", V(0.85, 0.55, 0.7), CF(0, -0.05, 0) * ANG(0, DEG(20), DEG(8)), c, M.SmoothPlastic, with(T, { Reflectance = 0.2 }))
	b:part("Egg", V(0.4, 0.18, 0.3), CF(0.12, 0.13, 0.08) * ANG(0, DEG(20), DEG(8)), c:Lerp(WHITE, 0.3), M.SmoothPlastic, with(T, { Reflectance = 0.2 }))
end

MODELS.Amethyst = function(b, c)
	b:cluster(nil, {
		{ 0, 0, 0, 0, 0.24, 0.42 }, { 0.2, 0.1, 8, -30, 0.2, 0.3 }, { -0.2, 0.05, -5, 28, 0.2, 0.28 },
		{ 0.05, -0.2, -30, 5, 0.18, 0.26 }, { -0.05, 0.22, 30, 0, 0.16, 0.22 },
	}, c, M.Glass, with(T, { Transparency = 0.05, Reflectance = 0.15 }))
end

MODELS.Garnet = function(b, c)
	b:cut(CF(0, 0.05, 0), 0.75, 0.22, 0.5, c, M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.Aquamarine = function(b, c)
	-- one long crystal with a small one at its foot
	b:crystal(CF(0, -0.5, 0) * ANG(DEG(6), DEG(45), DEG(-6)), 0.3, 0.62, 0.28, c, M.Glass, CLEAR)
	b:crystal(CF(0.2, -0.5, 0.1) * ANG(DEG(10), DEG(20), DEG(-35)), 0.16, 0.28, 0.16, c, M.Glass, CLEAR)
end

MODELS.Tanzanite = function(b, c)
	b:cut(CF(0, 0.05, 0) * ANG(0, DEG(45), 0), 0.75, 0.2, 0.55, c, M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.Alexandrite = function(b, c)
	-- colour-change gem: green on top, raspberry underneath
	local cf = CF(0, 0.05, 0)
	local w, ch, ph = 0.8, 0.22, 0.52
	local t, e = w * 0.55, w * 0.225
	local top = with(T, { Reflectance = 0.2 })
	b:part("Block", V(t, ch, t), cf * CF(0, ch / 2, 0), c, M.Glass, top)
	for i = 0, 3 do
		b:part("Wedge", V(t, ch, e), cf * ANG(0, DEG(90 * i), 0) * CF(0, ch / 2, -(t + e) / 2), c, M.Glass, top)
	end
	for _, q in ipairs(QUADS) do
		b:part("Corner", V(e, ch, e), cf * CF(q[1] * (t + e) / 2, ch / 2, q[2] * (t + e) / 2) * ANG(0, DEG(q[3]), 0), c, M.Glass, top)
	end
	b:pyramid(cf * ANG(math.pi, 0, 0), w, ph, rgb(170, 50, 120), M.Glass, { Reflectance = 0.2 })
end

MODELS.VipGem = function(b, c)
	b:cut(CF(0, -0.05, 0), 0.75, 0.2, 0.45, c, M.Glass, with(T, { Reflectance = 0.25 }))
	-- a little crown on top
	local gold = rgb(255, 205, 60)
	b:part("Block", V(0.34, 0.08, 0.34), CF(0, 0.2, 0), gold, M.SmoothPlastic, { Reflectance = 0.3 })
	for _, q in ipairs({ { 0.13, 0.13 }, { -0.13, 0.13 }, { 0.13, -0.13 }, { -0.13, -0.13 } }) do
		b:pyramid(CF(q[1], 0.24, q[2]), 0.08, 0.14, gold, M.SmoothPlastic, { Reflectance = 0.3 })
	end
end

MODELS.CrystalSkull = function(b, c)
	local skull = with(T, { Transparency = 0.2, Reflectance = 0.2 })
	b:part("Ball", V(0.8, 0.72, 0.82), CF(0, 0.12, -0.02), c, M.Glass, skull) -- cranium
	b:part("Block", V(0.56, 0.3, 0.5), CF(0, -0.18, 0.12), c, M.Glass, skull) -- cheeks
	b:part("Block", V(0.44, 0.16, 0.36), CF(0, -0.36, 0.16), c, M.Glass, skull) -- jaw
	local dark = rgb(20, 40, 90)
	for _, s in ipairs({ -1, 1 }) do
		b:part("Ball", V(0.2, 0.2, 0.12), CF(s * 0.14, 0.0, 0.36), rgb(60, 140, 255), M.Neon) -- glowing eyes
		b:part("Block", V(0.07, 0.08, 0.04), CF(s * 0.05, -0.36, 0.34), WHITE, M.SmoothPlastic) -- teeth
	end
	b:part("Block", V(0.07, 0.08, 0.04), CF(0.15, -0.36, 0.33), WHITE, M.SmoothPlastic)
	b:part("Block", V(0.07, 0.08, 0.04), CF(-0.15, -0.36, 0.33), WHITE, M.SmoothPlastic)
	b:pyramid(CF(0, -0.15, 0.36) * ANG(DEG(90), 0, 0), 0.1, 0.06, dark, M.SmoothPlastic) -- nose
end

-- EPIC CRATE --------------------------------------------------------
MODELS.Topaz = function(b, c)
	b:shard(CF(0, 0, 0) * ANG(DEG(10), DEG(45), DEG(-12)), 0.32, 0.45, 0.25, c, M.Glass, CLEAR)
end

MODELS.Sapphire = function(b, c)
	b:cut(CF(0, 0.08, 0) * ANG(0, DEG(45), 0), 0.78, 0.26, 0.5, c, M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.Emerald = function(b, c)
	-- rectangular step cut
	local p = with(T, { Transparency = 0.1, Reflectance = 0.2 })
	b:part("Block", V(0.78, 0.36, 0.56), CF(0, -0.08, 0), c:Lerp(BLACK, 0.12), M.Glass, p)
	b:part("Block", V(0.66, 0.12, 0.44), CF(0, 0.16, 0), c, M.Glass, p)
	b:part("Block", V(0.52, 0.08, 0.3), CF(0, 0.25, 0), c:Lerp(WHITE, 0.15), M.Glass, p)
	b:part("Block", V(0.66, 0.1, 0.44), CF(0, -0.31, 0), c:Lerp(BLACK, 0.2), M.Glass, p)
end

MODELS.Ruby = function(b, c)
	b:cut(CF(0, 0.05, 0), 0.8, 0.22, 0.5, c, M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.Spinel = function(b, c)
	-- spinel grows as perfect octahedra
	b:octa(CF(0, 0, 0) * ANG(DEG(10), DEG(30), DEG(8)), 0.62, 0.9, c, M.Glass, with(T, { Reflectance = 0.2 }))
	b:octa(CF(0.3, -0.25, 0.12) * ANG(DEG(-15), DEG(10), DEG(20)), 0.26, 0.38, c:Lerp(WHITE, 0.1), M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.Tourmaline = function(b, c)
	-- "watermelon" crystal: green body, pink tip
	local pink = rgb(240, 110, 160)
	local cf = CF(0, -0.48, 0) * ANG(DEG(5), DEG(45), DEG(-5))
	b:part("Block", V(0.3, 0.55, 0.3), cf * CF(0, 0.275, 0), c, M.Glass, CLEAR)
	b:part("Block", V(0.3, 0.15, 0.3), cf * CF(0, 0.625, 0), pink, M.Glass, { Transparency = 0.15, Reflectance = 0.15 })
	b:pyramid(cf * CF(0, 0.7, 0), 0.3, 0.25, pink, M.Glass, { Transparency = 0.15, Reflectance = 0.15 })
	b:crystal(CF(-0.2, -0.48, 0.05) * ANG(DEG(8), DEG(20), DEG(30)), 0.16, 0.3, 0.15, c, M.Glass, CLEAR)
end

MODELS.ImperialJade = function(b, c)
	-- a polished jade bangle
	b:ring(CF(0, 0, 0), 0.34, 0.16, 12, c, M.SmoothPlastic, with(T, { Reflectance = 0.25 }))
	b:ring(CF(0, 0, 0), 0.34, 0.1, 12, c:Lerp(WHITE, 0.25), M.SmoothPlastic, with(T, { Reflectance = 0.25 }))
end

MODELS.StarSapphire = function(b, c)
	-- smooth dome with a six-rayed star on top
	b:part("Egg", V(0.85, 0.62, 0.85), CF(0, -0.05, 0), c, M.Glass, with(T, { Reflectance = 0.25 }))
	b:part("Cylinder", V(0.08, 0.8, 0.8), CF(0, -0.07, 0) * ANG(0, 0, DEG(90)), c:Lerp(BLACK, 0.3), M.SmoothPlastic, T)
	for i = 0, 2 do
		b:part("Block", V(0.4, 0.03, 0.04), CF(0, 0.245, 0) * ANG(0, DEG(60 * i), 0), rgb(235, 240, 255), M.Neon)
	end
end

MODELS.PhoenixFeather = function(b, c)
	-- a glowing feather: quill plus vanes that fade red > orange > yellow
	local tilt = CF(0, 0, 0) * ANG(0, 0, DEG(-18))
	b:part("Block", V(0.04, 1.0, 0.04), tilt, rgb(255, 235, 180), M.Neon)
	local cols = { rgb(220, 40, 20), rgb(245, 80, 20), c, c:Lerp(rgb(255, 200, 40), 0.5), rgb(255, 215, 60), rgb(255, 240, 140) }
	local widths = { 0.16, 0.24, 0.28, 0.27, 0.22, 0.13 }
	for i = 1, 6 do
		local y = -0.32 + (i - 1) * 0.14
		for _, s in ipairs({ -1, 1 }) do
			local w = widths[i]
			b:part("Block", V(w, 0.15, 0.03), tilt * CF(s * (w / 2 + 0.01), y, 0) * ANG(0, 0, DEG(s * 28)), cols[i],
				i >= 5 and M.Neon or M.SmoothPlastic, i == 3 and T or nil)
		end
	end
end

MODELS.EyeOfTheStorm = function(b, c)
	-- a glass orb with a thundercloud and a lightning bolt inside
	b:part("Ball", V(0.95, 0.95, 0.95), CF(0, 0, 0), c, M.Glass, with(T, { Transparency = 0.7, Reflectance = 0.2 }))
	local cloud = rgb(85, 88, 100)
	b:part("Ball", V(0.38, 0.3, 0.38), CF(-0.12, 0.15, 0), cloud, M.SmoothPlastic)
	b:part("Ball", V(0.42, 0.34, 0.4), CF(0.1, 0.18, 0.02), cloud:Lerp(WHITE, 0.1), M.SmoothPlastic)
	b:part("Ball", V(0.3, 0.24, 0.3), CF(0.02, 0.28, -0.05), cloud:Lerp(WHITE, 0.15), M.SmoothPlastic)
	local bolt = rgb(255, 235, 90)
	b:part("Block", V(0.07, 0.21, 0.07), CF(0, 0.03, 0.02) * ANG(0, 0, DEG(-25)), bolt, M.Neon)
	b:part("Block", V(0.12, 0.06, 0.07), CF(0.004, -0.06, 0.02), bolt, M.Neon)
	b:part("Block", V(0.07, 0.21, 0.07), CF(0.008, -0.15, 0.02) * ANG(0, 0, DEG(-25)), bolt, M.Neon)
	-- metal stand ring
	b:part("Cylinder", V(0.1, 0.5, 0.5), CF(0, -0.47, 0) * ANG(0, 0, DEG(90)), rgb(90, 95, 110), M.Foil, { Reflectance = 0.3 })
end

-- LEGENDARY CRATE ---------------------------------------------------
MODELS.GoldNugget = function(b, c)
	local gold = with(T, { Reflectance = 0.3 })
	local g = c:Lerp(rgb(240, 175, 20), 0.4)
	b:part("Ball", V(0.55, 0.55, 0.55), CF(-0.1, -0.1, 0), g, M.SmoothPlastic, gold)
	b:part("Ball", V(0.45, 0.45, 0.45), CF(0.2, -0.15, 0.1), g:Lerp(WHITE, 0.08), M.SmoothPlastic, gold)
	b:part("Ball", V(0.4, 0.4, 0.4), CF(0.05, 0.15, -0.08), g, M.SmoothPlastic, gold)
	b:part("Block", V(0.3, 0.3, 0.3), CF(-0.25, 0.05, 0.15) * ANG(DEG(30), DEG(20), DEG(40)), g:Lerp(BLACK, 0.06), M.SmoothPlastic, gold)
	b:part("Block", V(0.25, 0.25, 0.25), CF(0.22, 0.08, -0.12) * ANG(DEG(15), DEG(45), DEG(10)), g, M.SmoothPlastic, gold)
end

MODELS.Opal = function(b, c)
	-- milky oval with flashes of colour
	b:part("Egg", V(0.9, 0.5, 0.65), CF(0, -0.05, 0), c, M.SmoothPlastic, with(T, { Reflectance = 0.2 }))
	local flashes = { rgb(255, 110, 180), rgb(90, 230, 140), rgb(80, 170, 255), rgb(255, 190, 70), rgb(170, 110, 255) }
	for i, col in ipairs(flashes) do
		local a = i / #flashes * math.pi * 2
		b:part("Block", V(0.12, 0.04, 0.09), CF(math.cos(a) * 0.2, 0.17 - math.abs(math.cos(a)) * 0.05, math.sin(a) * 0.12) * ANG(0, a, 0), col, M.Neon)
	end
end

MODELS.BlackPearl = function(b, c)
	-- a dark pearl in an open clam shell
	local shell = rgb(215, 190, 185)
	b:part("Egg", V(0.95, 0.22, 0.8), CF(0, -0.3, 0.05), shell, M.SmoothPlastic)
	b:part("Egg", V(0.95, 0.22, 0.8), CF(0, 0.05, -0.32) * ANG(DEG(-60), 0, 0), shell:Lerp(BLACK, 0.06), M.SmoothPlastic)
	b:part("Egg", V(0.8, 0.1, 0.65), CF(0, -0.24, 0.05), rgb(240, 225, 235), M.SmoothPlastic, { Reflectance = 0.3 }) -- inside
	b:part("Ball", V(0.42, 0.42, 0.42), CF(0, -0.05, 0.08), c, M.SmoothPlastic, with(T, { Reflectance = 0.45 }))
end

MODELS.Diamond = function(b, c)
	b:cut(CF(0, 0.1, 0), 0.82, 0.24, 0.6, c, M.Glass, with(T, { Transparency = 0.1, Reflectance = 0.35 }))
end

MODELS.RedBeryl = function(b, c)
	b:cluster(nil, { { 0, 0, 0, 0, 0.24, 0.35 }, { 0.2, 0.05, 5, -25, 0.2, 0.25 }, { -0.18, 0.08, -8, 25, 0.18, 0.22 } }, c, M.Glass, with(T, { Transparency = 0.05, Reflectance = 0.2 }))
end

MODELS.Painite = function(b, c)
	b:shard(CF(0, 0, 0) * ANG(DEG(12), DEG(30), DEG(20)), 0.3, 0.55, 0.22, c, M.Glass, with(T, { Reflectance = 0.2 }))
	b:shard(CF(-0.22, -0.18, 0.1) * ANG(DEG(-10), DEG(10), DEG(-35)), 0.18, 0.25, 0.14, c:Lerp(BLACK, 0.15), M.Glass, with(T, { Reflectance = 0.2 }))
end

MODELS.BlueDiamond = function(b, c)
	-- a big blue diamond on a gold ring
	local gold = rgb(255, 200, 60)
	b:ring(CF(0, -0.18, 0), 0.28, 0.08, 12, gold, M.SmoothPlastic, { Reflectance = 0.35 })
	b:cut(CF(0, 0.22, 0) * ANG(0, DEG(45), 0), 0.5, 0.16, 0.22, c, M.Glass, with(T, { Transparency = 0.05, Reflectance = 0.3 }))
end

MODELS.PinkStarDiamond = function(b, c)
	b:star(CF(0, 0, 0), 5, 0.3, 0.26, 0.18, c, M.Glass, with(T, { Reflectance = 0.3 }))
	b:octa(CF(0, 0, 0) * ANG(DEG(90), 0, 0), 0.32, 0.4, c:Lerp(WHITE, 0.35), M.Glass, with(T, { Reflectance = 0.3 }))
end

MODELS.DragonsEye = function(b, c)
	-- a glowing slit-pupil eye in a scaly rim
	b:part("Egg", V(0.8, 0.62, 0.5), CF(0, 0, 0), c, M.Neon, T)
	b:part("Egg", V(0.105, 0.39, 0.075), CF(0, 0, 0.219), BLACK, M.SmoothPlastic)
	local scale = rgb(70, 25, 25)
	b:ring(CF(0, 0, 0.02) * ANG(0, 0, 0), 0.4, 0.14, 12, scale, M.Slate)
	for _, s in ipairs({ -1, 1 }) do -- little horns
		b:pyramid(CF(s * 0.28, 0.42, 0) * ANG(0, 0, DEG(-s * 25)), 0.12, 0.25, scale, M.Slate)
	end
end

MODELS.CrownOfTheIsland = function(b, c)
	local gold = with(T, { Reflectance = 0.3 })
	local g = c:Lerp(rgb(255, 190, 30), 0.4)
	b:part("Cylinder", V(0.32, 0.85, 0.85), CF(0, -0.25, 0) * ANG(0, 0, DEG(90)), g, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.34, 0.7, 0.7), CF(0, -0.24, 0) * ANG(0, 0, DEG(90)), rgb(150, 20, 40), M.Fabric) -- velvet inside
	for i = 0, 4 do
		local a = i / 5 * math.pi * 2
		b:pyramid(CF(math.cos(a) * 0.34, -0.09, math.sin(a) * 0.34) * ANG(0, -a, 0), 0.2, 0.36, g, M.SmoothPlastic, gold)
		b:part("Ball", V(0.11, 0.11, 0.11), CF(math.cos(a) * 0.35, 0.3, math.sin(a) * 0.35), g, M.SmoothPlastic, gold)
		local jewel = ({ rgb(220, 30, 50), rgb(40, 110, 240), rgb(40, 200, 100), rgb(220, 30, 50), rgb(40, 110, 240) })[i + 1]
		b:part("Ball", V(0.12, 0.12, 0.12), CF(math.cos(a + 0.63) * 0.43, -0.25, math.sin(a + 0.63) * 0.43), jewel, M.Glass, { Reflectance = 0.3 })
	end
end

MODELS.HeartOfTheIsland = function(b, c)
	-- a glowing green heart with a tiny palm tree sprouting from it
	b:heart(CF(0, -0.05, 0), 0.55, 0.42, c, M.Glass, with(T, { Transparency = 0.25, Reflectance = 0.2 }))
	b:heart(CF(0, -0.05, 0), 0.33, 0.25, c, M.Neon, T)
	local trunk = rgb(150, 105, 60)
	b:part("Block", V(0.06, 0.2, 0.06), CF(0.02, 0.36, 0) * ANG(0, 0, DEG(-8)), trunk, M.Wood)
	b:part("Block", V(0.055, 0.14, 0.055), CF(0.05, 0.5, 0) * ANG(0, 0, DEG(-18)), trunk, M.Wood)
	local leaf = rgb(60, 190, 70)
	for i = 0, 4 do
		b:part("Block", V(0.26, 0.03, 0.08), CF(0.07, 0.58, 0) * ANG(0, DEG(i * 72), DEG(-20)) * CF(0.12, 0, 0), leaf)
	end
end

-- MYTHIC CRATE ------------------------------------------------------
MODELS.StarfireCrystal = function(b, c)
	b:cluster(nil, { { 0, 0, 0, 0, 0.26, 0.5 }, { 0.2, 0.08, 10, -28, 0.2, 0.34 }, { -0.2, -0.05, -12, 26, 0.2, 0.3 }, { 0, -0.2, -28, 0, 0.16, 0.24 } }, c, M.Glass, CLEAR)
	b:part("Ball", V(0.26, 0.26, 0.26), CF(0, -0.32, 0), c:Lerp(rgb(255, 200, 120), 0.4), M.Neon, T) -- fire inside
end

MODELS.FrozenHeart = function(b, c)
	b:heart(CF(0, -0.05, 0), 0.55, 0.4, c, M.Ice, with(T, { Transparency = 0.15 }))
	for _, k in ipairs({ { -0.2, 20 }, { 0.22, -15 }, { 0.02, 3 } }) do -- icicles on top
		b:pyramid(CF(k[1], 0.28, 0) * ANG(0, DEG(45), DEG(k[2])), 0.1, 0.22, c:Lerp(WHITE, 0.4), M.Ice, T)
	end
end

MODELS.AbyssalPearl = function(b, c)
	b:part("Ball", V(0.66, 0.66, 0.66), CF(0, 0, 0), c, M.SmoothPlastic, with(T, { Reflectance = 0.45 }))
	b:ring(CF(0, 0, 0) * ANG(DEG(70), 0, DEG(15)), 0.44, 0.04, 14, rgb(70, 230, 230), M.Neon) -- glowing deep-sea ring
end

MODELS.DragonScale = function(b, c)
	-- three overlapping dragon scales
	for i, k in ipairs({ { -0.18, 0.12, -0.04 }, { 0.18, 0.12, -0.04 }, { 0, -0.1, 0.06 } }) do
		local col = c:Lerp(BLACK, i == 3 and 0 or 0.15)
		local cf = CF(k[1], k[2], k[3]) * ANG(DEG(-10), 0, 0)
		b:part("Egg", V(0.46, 0.5, 0.12), cf, col, M.SmoothPlastic, with(T, { Reflectance = 0.25 }))
		b:part("Block", V(0.04, 0.36, 0.06), cf * CF(0, -0.02, 0.05), col:Lerp(WHITE, 0.3), M.SmoothPlastic, T) -- ridge
		b:pyramid(cf * CF(0, -0.2, 0) * ANG(math.pi, 0, 0) * ANG(0, DEG(45), 0), 0.24, 0.18, col, M.SmoothPlastic, with(T, { Reflectance = 0.25 }))
	end
end

MODELS.ThunderCrystal = function(b, c)
	-- a crystal grown in a lightning-bolt zigzag
	local p = with(T, { Reflectance = 0.25 })
	c = c:Lerp(rgb(255, 200, 0), 0.45)
	b:shard(CF(0.08, 0.25, 0) * ANG(0, 0, DEG(-35)), 0.2, 0.3, 0.14, c, M.Glass, p)
	b:part("Block", V(0.32, 0.17, 0.17), CF(0, 0.02, 0), c:Lerp(WHITE, 0.2), M.Neon, T)
	b:shard(CF(-0.06, -0.24, 0) * ANG(0, 0, DEG(-35)), 0.2, 0.3, 0.14, c, M.Glass, p)
end

MODELS.TimeCrystal = function(b, c)
	-- an hourglass made of crystal, with glowing sand
	local gold = rgb(230, 190, 90)
	for _, y in ipairs({ 0.43, -0.43 }) do
		b:part("Cylinder", V(0.08, 0.6, 0.6), CF(0, y, 0) * ANG(0, 0, DEG(90)), gold, M.SmoothPlastic, { Reflectance = 0.3 })
	end
	for _, s in ipairs({ { 0.06, -1 }, { -0.06, 1 } }) do -- pairs of posts
		b:part("Block", V(0.05, 0.8, 0.05), CF(0.24 * s[2], 0, 0.14), gold, M.SmoothPlastic, { Reflectance = 0.3 })
		b:part("Block", V(0.05, 0.8, 0.05), CF(-0.24 * s[2], 0, -0.14), gold, M.SmoothPlastic, { Reflectance = 0.3 })
	end
	b:pyramid(CF(0, 0.39, 0) * ANG(math.pi, 0, 0), 0.42, 0.36, c, M.Glass, with(T, { Transparency = 0.35 }))
	b:pyramid(CF(0, -0.39, 0), 0.42, 0.36, c, M.Glass, with(T, { Transparency = 0.35 }))
	b:pyramid(CF(0, -0.39, 0), 0.26, 0.16, c:Lerp(WHITE, 0.3), M.Neon, T) -- sand
end

MODELS.SoulGem = function(b, c)
	-- a glass orb with a swirling soul, held in a dark claw
	b:part("Ball", V(0.62, 0.62, 0.62), CF(0, 0.1, 0), c, M.Glass, with(T, { Transparency = 0.35, Reflectance = 0.2 }))
	b.orbit=1.2
	for i = 0, 3 do
		local a = i * math.pi / 2
		b:part("Ball", V(0.14 - i * 0.02, 0.14 - i * 0.02, 0.14 - i * 0.02), CF(math.cos(a) * 0.1, 0.06 + i * 0.05, math.sin(a) * 0.1), c:Lerp(WHITE, 0.4), M.Neon, T)
	end
	b.orbit=nil
	local claw = rgb(45, 35, 60)
	b:part("Cylinder", V(0.1, 0.4, 0.4), CF(0, -0.32, 0) * ANG(0, 0, DEG(90)), claw, M.SmoothPlastic, { Reflectance = 0.2 })
	for i = 0, 2 do
		local a = i / 3 * math.pi * 2
		b:part("Wedge", V(0.07, 0.36, 0.12), CF(math.cos(a) * 0.26, -0.12, math.sin(a) * 0.26) * ANG(0, -a + math.pi / 2, 0) * ANG(DEG(-15), 0, 0), claw, M.SmoothPlastic, { Reflectance = 0.2 })
	end
end

MODELS.PhilosophersStone = function(b, c)
	b:octa(CF(0, 0, 0) * ANG(0, DEG(20), 0), 0.64, 0.95, c, M.Glass, with(T, { Transparency = 0.3, Reflectance = 0.2 }))
	b:octa(CF(0, 0, 0) * ANG(0, DEG(20), 0), 0.32, 0.48, c:Lerp(rgb(255, 170, 60), 0.35), M.Neon, T)
end

MODELS.MeteoriteCore = function(b, c)
	-- a round scorched space rock with molten cracks
	b:part("Ball", V(0.78, 0.78, 0.78), CF(0, 0, 0), c, M.Basalt, T)
	for i = 1, 6 do
		local dir = CFrame.Angles(DEG(b:r(-70, 70)), DEG(i * 60), 0)
		local k = b:r(0.26, 0.36)
		b:part("Block", V(k, k, k), dir * CF(0, 0, -0.27) * ANG(DEG(b:r(0, 45)), DEG(b:r(0, 45)), 0), c:Lerp(BLACK, b:r(0, 0.15)), M.Basalt, T)
	end
	local lava = rgb(255, 120, 30)
	for i = 1, 5 do
		local dir = CFrame.Angles(DEG(b:r(-50, 50)), DEG(i * 72 + 20), 0)
		b:part("Block", V(0.04, 0.3, 0.04), dir * CF(0, 0, -0.39) * ANG(0, 0, DEG(b:r(-50, 50))), lava, M.Neon)
	end
	b:part("Ball", V(0.22, 0.22, 0.22), CF(0.14, 0.3, 0.12), lava:Lerp(rgb(255, 220, 120), 0.4), M.Neon)
end

MODELS.VoidShard = function(b, c)
	-- a black shard with purple light leaking out of it
	b:shard(CF(0, 0, 0) * ANG(DEG(10), DEG(45), DEG(-15)), 0.3, 0.55, 0.28, rgb(20, 8, 35), M.Glass, { Reflectance = 0.35 })
	b:shard(CF(0, 0, 0) * ANG(DEG(10), DEG(45), DEG(-15)), 0.32, 0.18, 0.05, c, M.Neon, T) -- glowing band
	b:shard(CF(-0.24, -0.2, 0.05) * ANG(DEG(-15), DEG(20), DEG(30)), 0.14, 0.22, 0.12, rgb(20, 8, 35), M.Glass, { Reflectance = 0.35 })
end

MODELS.ShardOfCreation = function(b, c)
	-- white crystal shards bursting out of a bright core, each tip a different colour
	b:part("Ball", V(0.36, 0.36, 0.36), CF(0, 0, 0), c, M.Neon, T)
	local tips = { rgb(255, 120, 140), rgb(255, 210, 110), rgb(140, 255, 160), rgb(120, 200, 255), rgb(200, 140, 255), rgb(255, 255, 255) }
	local dirs = { { 0, 0 }, { 60, 0 }, { 60, 120 }, { 60, 240 }, { 120, 60 }, { 120, 300 } }
	for i, d in ipairs(dirs) do
		local cf = ANG(0, DEG(d[2]), 0) * ANG(DEG(d[1]), 0, 0)
		b:part("Block", V(0.14, 0.3, 0.14), cf * CF(0, 0.28, 0), c, M.Glass, with(T, { Transparency = 0.1, Reflectance = 0.3 }))
		b:pyramid(cf * CF(0, 0.43, 0), 0.14, 0.16, tips[i], M.Neon)
	end
end

-- CELESTIAL CRATE ---------------------------------------------------
MODELS.MoonRock = function(b, c)
	b:part("Ball", V(0.8, 0.8, 0.8), CF(0, 0, 0), c, M.Slate, T)
	-- craters
	for i, k in ipairs({ { 20, 30, 0.22 }, { -25, 140, 0.16 }, { 50, 250, 0.18 }, { -10, 320, 0.12 }, { 75, 90, 0.14 } }) do
		local dir = ANG(0, DEG(k[2]), 0) * ANG(DEG(k[1]), 0, 0)
		b:part("Cylinder", V(0.05, k[3], k[3]), dir * CF(0, 0, -0.38) * ANG(0, DEG(90), 0), c:Lerp(BLACK, 0.25), M.Slate, T)
	end
end

MODELS.Stardust = function(b, c)
	-- a little heap of glittering star grains
	for i = 1, 10 do
		local a = i * 2.4
		local r = 0.06 + (i % 3) * 0.1
		local k = 0.12 + (i % 2) * 0.05
		b:part("Block", V(k, k, k), CF(math.cos(a) * r, -0.32 + (10 - i) * 0.035 + (i % 2) * 0.05, math.sin(a) * r) * ANG(DEG(45), DEG(i * 37), DEG(35)),
			i % 3 == 0 and c:Lerp(WHITE, 0.5) or c, i % 3 == 0 and M.Neon or M.Glass, T)
	end
	b:octa(CF(0, 0.12, 0) * ANG(0, DEG(20), 0), 0.2, 0.3, c:Lerp(WHITE, 0.4), M.Neon, T)
end

MODELS.Moonstone = function(b, c)
	b:part("Egg", V(0.85, 0.55, 0.7), CF(0, -0.05, 0), c, M.Glass, with(T, { Transparency = 0.25, Reflectance = 0.2 }))
	b:part("Egg", V(0.55, 0.3, 0.45), CF(0, 0.0, 0), rgb(130, 170, 255), M.Neon) -- blue glow inside
end

MODELS.Sunstone = function(b, c)
	b:cut(CF(0, 0.05, 0) * ANG(0, DEG(45), 0), 0.78, 0.22, 0.48, c, M.Glass, with(T, { Reflectance = 0.25 }))
	for i = 0, 5 do -- glitter
		local a = i * math.pi / 3
		b:part("Block", V(0.05, 0.05, 0.05), CF(math.cos(a) * 0.15, 0.28, math.sin(a) * 0.15) * ANG(0, a, DEG(45)), rgb(255, 230, 140), M.Neon)
	end
end

MODELS.CometShard = function(b, c)
	local cf = CF(0.12, 0.12, 0) * ANG(0, 0, DEG(-50))
	b:shard(cf, 0.26, 0.3, 0.2, c, M.Glass, CLEAR)
	b:part("Ball", V(0.2, 0.2, 0.2), cf, c:Lerp(WHITE, 0.5), M.Neon, T)
	-- glowing tail
	for i = 1, 3 do
		b:part("Block", V(0.05, 0.4 - i * 0.07, 0.05), cf * CF((i - 2) * 0.08, -0.35 - i * 0.04, 0), c:Lerp(WHITE, 0.3 + i * 0.1), M.Neon, T)
	end
end

MODELS.StarlightCrystal = function(b, c)
	-- a four-pointed twinkle
	b:octa(CF(0, 0, 0) * ANG(0, DEG(45), 0), 0.24, 1.0, c, M.Glass, CLEAR)
	b:octa(CF(0, 0, 0) * ANG(0, 0, DEG(90)) * ANG(0, DEG(45), 0), 0.24, 0.8, c, M.Glass, CLEAR)
	b:part("Ball", V(0.2, 0.2, 0.2), CF(0, 0, 0), c:Lerp(WHITE, 0.5), M.Neon, T)
end

MODELS.NebulaOpal = function(b, c)
	b:part("Egg", V(0.9, 0.6, 0.7), CF(0, 0, 0), c, M.Glass, with(T, { Transparency = 0.35, Reflectance = 0.2 }))
	for i, col in ipairs({ rgb(255, 110, 210), rgb(90, 200, 255), rgb(200, 130, 255), WHITE }) do
		local a = i * 1.6
		b:part("Ball", V(0.2, 0.2, 0.2), CF(math.cos(a) * 0.18, (i % 2) * 0.08 - 0.04, math.sin(a) * 0.12), col, M.Neon)
	end
end

MODELS.GalaxyHeart = function(b, c)
	b:heart(CF(0, -0.05, 0), 0.55, 0.42, c, M.Glass, with(T, { Transparency = 0.3, Reflectance = 0.2 }))
	b:heart(CF(0, -0.05, 0), 0.3, 0.2, rgb(120, 70, 220), M.Neon)
	for _, k in ipairs({ { -0.18, 0.08 }, { 0.2, 0.12 }, { 0.05, -0.18 }, { -0.05, 0.2 } }) do -- little stars
		b:part("Block", V(0.05, 0.05, 0.05), CF(k[1], k[2], 0.2) * ANG(0, 0, DEG(45)), WHITE, M.Neon)
	end
end

MODELS.ShootingStar = function(b, c)
	local cf = CF(0.15, 0.15, 0)
	b:star(cf, 5, 0.22, 0.2, 0.14, c, M.Neon, T)
	for i, col in ipairs({ rgb(255, 210, 90), rgb(255, 150, 200), rgb(140, 190, 255) }) do -- trail
		b:part("Block", V(0.55 - i * 0.1, 0.06, 0.06), cf * ANG(0, 0, DEG(35)) * CF(-0.4 + i * 0.03, (i - 2) * 0.08, 0), col, M.Neon)
	end
end

MODELS.SupernovaCore = function(b, c)
	b:part("Ball", V(0.42, 0.42, 0.42), CF(0, 0, 0), c, M.Neon, T)
	b:part("Ball", V(0.66, 0.66, 0.66), CF(0, 0, 0), rgb(255, 170, 80), M.Glass, { Transparency = 0.6 })
	local dirs = { { 0, 0 }, { 180, 0 }, { 90, 0 }, { 90, 90 }, { 90, 180 }, { 90, 270 }, { 45, 45 }, { 135, 225 } }
	for i, d in ipairs(dirs) do -- light bursting out
		local cf = ANG(0, DEG(d[2]), 0) * ANG(DEG(d[1]), 0, 0)
		b:pyramid(cf * CF(0, 0.26, 0) * ANG(0, DEG(45), 0), 0.12, i <= 6 and 0.3 or 0.2, i % 2 == 0 and rgb(255, 200, 90) or c, M.Neon)
	end
end

MODELS.BlackHole = function(b, c)
	-- a pitch-black ball inside a glowing, tilted disc of swirling light
	b:part("Ball", V(0.5, 0.5, 0.5), CF(0, 0, 0), c, M.SmoothPlastic, T)
	local tilt = ANG(DEG(58), 0, DEG(15))
	b:ring(tilt, 0.36, 0.06, 16, rgb(255, 150, 60), M.Neon)
	b:ring(tilt, 0.46, 0.05, 18, rgb(200, 90, 255), M.Neon)
	b:ring(tilt, 0.28, 0.04, 14, rgb(255, 230, 170), M.Neon)
end

-- SNOW CRATE (Snowstorm) --------------------------------------------
local ICE = with(T, { Transparency = 0.15 })

MODELS.Snowball = function(b, c)
	b:part("Ball", V(0.72, 0.72, 0.72), CF(0, -0.02, 0), c, M.Snow, T)
	b:part("Ball", V(0.3, 0.3, 0.3), CF(0.25, 0.15, 0.1), c, M.Snow, T)
	b:part("Ball", V(0.24, 0.24, 0.24), CF(-0.22, 0.2, -0.12), c, M.Snow, T)
end

MODELS.Icicle = function(b, c)
	-- icicles hanging from a little lump of ice
	b:part("Block", V(0.7, 0.18, 0.45), CF(0, 0.38, 0) * ANG(0, DEG(10), 0), c:Lerp(WHITE, 0.4), M.Ice, T)
	for _, k in ipairs({ { -0.2, 0.05, 0.75 }, { 0.02, -0.05, 0.9 }, { 0.22, 0.08, 0.6 }, { -0.05, 0.15, 0.5 } }) do
		b:pyramid(CF(k[1], 0.3, k[2]) * ANG(math.pi, DEG(45), 0), 0.17, k[3], c, M.Ice, ICE)
	end
end

MODELS.FrostQuartz = function(b, c)
	b:cluster(nil, { { 0, 0, 0, 0, 0.26, 0.48 }, { 0.2, 0.08, 10, -28, 0.2, 0.32 }, { -0.2, -0.05, -12, 26, 0.18, 0.3 } }, c, M.Ice, ICE)
end

MODELS.GlacierShard = function(b, c)
	b:shard(CF(0, 0, 0) * ANG(DEG(8), DEG(30), DEG(-14)), 0.38, 0.5, 0.3, c, M.Ice, ICE)
	b:shard(CF(0.24, -0.22, 0.08) * ANG(DEG(-12), DEG(10), DEG(-40)), 0.18, 0.22, 0.14, c:Lerp(WHITE, 0.3), M.Ice, ICE)
end

MODELS.AuroraCrystal = function(b, c)
	-- a crystal striped with aurora colours
	local cf = CF(0, -0.48, 0) * ANG(DEG(4), DEG(45), DEG(-6))
	local bands = { rgb(80, 120, 255), rgb(150, 90, 255), c }
	for i, col in ipairs(bands) do
		b:part("Block", V(0.32, 0.2, 0.32), cf * CF(0, 0.1 + (i - 1) * 0.2, 0), col, M.Glass, with(T, { Transparency = 0.1, Reflectance = 0.15 }))
	end
	b:pyramid(cf * CF(0, 0.6, 0), 0.32, 0.3, c:Lerp(WHITE, 0.3), M.Neon, T)
end

MODELS.PolarPearl = function(b, c)
	b:part("Block", V(0.8, 0.14, 0.65), CF(0, -0.32, 0) * ANG(0, DEG(15), 0), rgb(200, 230, 255), M.Ice, { Transparency = 0.1 }) -- ice floe
	b:part("Ball", V(0.5, 0.5, 0.5), CF(0, -0.02, 0), c, M.SmoothPlastic, with(T, { Reflectance = 0.4 }))
end

MODELS.FrostDiamond = function(b, c)
	b:cut(CF(0, 0.08, 0), 0.8, 0.22, 0.55, c, M.Glass, with(T, { Transparency = 0.1, Reflectance = 0.3 }))
	for i = 0, 2 do -- a snowflake on top
		b:part("Block", V(0.34, 0.03, 0.04), CF(0, 0.315, 0) * ANG(0, DEG(60 * i), 0), WHITE, M.Neon)
	end
end

MODELS.WinterCrown = function(b, c)
	b:crown(c, M.Ice, ICE, 7, { 0.45, 0.28, 0.36 }, nil, { rgb(120, 200, 255), WHITE })
end

MODELS.SnowGlobe = function(b, c)
	b:part("Cylinder", V(0.22, 0.7, 0.7), CF(0, -0.38, 0) * ANG(0, 0, DEG(90)), rgb(120, 70, 40), M.Wood)
	b:part("Ball", V(0.78, 0.78, 0.78), CF(0, 0.08, 0), c, M.Glass, with(T, { Transparency = 0.65, Reflectance = 0.2 }))
	b:part("Cylinder", V(0.06, 0.6, 0.6), CF(0, -0.25, 0) * ANG(0, 0, DEG(90)), WHITE, M.Snow) -- snowy floor
	b:pyramid(CF(0, -0.22, 0) * ANG(0, DEG(45), 0), 0.3, 0.42, rgb(40, 140, 70), M.SmoothPlastic) -- tiny tree
	for i = 1, 6 do -- snowflakes
		b:part("Ball", V(0.05, 0.05, 0.05), CF(math.cos(i) * 0.22, 0.05 + (i % 3) * 0.1, math.sin(i * 1.7) * 0.2), WHITE, M.Neon)
	end
end

MODELS.HeartOfTheBlizzard = function(b, c)
	b:heart(CF(0, 0, 0), 0.55, 0.42, c, M.Ice, with(T, { Transparency = 0.2 }))
	b:heart(CF(0, 0, 0), 0.32, 0.24, c:Lerp(WHITE, 0.3), M.Neon, T)
	for i = 0, 2 do -- big snowflake behind
		b:part("Block", V(1.1, 0.05, 0.05), CF(0, 0.02, -0.12) * ANG(0, 0, DEG(60 * i + 30)), WHITE, M.Ice)
	end
end

-- BLOOD MOON CRATE --------------------------------------------------
MODELS.RottenBone = function(b, c)
	local cf = CF(0, 0, 0) * ANG(DEG(15), DEG(30), DEG(35))
	b:part("Cylinder", V(0.75, 0.16, 0.16), cf, c, M.SmoothPlastic, T)
	for _, x in ipairs({ -0.4, 0.4 }) do
		for _, z in ipairs({ -0.08, 0.08 }) do
			b:part("Ball", V(0.2, 0.2, 0.2), cf * CF(x, 0, z), c, M.SmoothPlastic, T)
		end
	end
	b:part("Block", V(0.12, 0.17, 0.17), cf * CF(0.1, 0, 0), rgb(110, 130, 60), M.SmoothPlastic) -- mouldy patch
end

MODELS.Bloodstone = function(b, c)
	b:part("Egg", V(0.85, 0.55, 0.7), CF(0, -0.05, 0), c:Lerp(rgb(60, 0, 10), 0.3), M.SmoothPlastic, with(T, { Reflectance = 0.08 }))
	for i = 1, 5 do
		local a = i * 1.3
		b:part("Ball", V(0.08, 0.08, 0.08), CF(math.cos(a) * 0.25, 0.15 + (i % 2) * 0.04, math.sin(a) * 0.18), rgb(255, 40, 50), M.Neon)
	end
end

MODELS.VampireFang = function(b, c)
	local cf = CF(0, -0.05, 0) * ANG(0, 0, DEG(12))
	b:part("Block", V(0.3, 0.28, 0.3), cf * CF(0, 0.3, 0), c, M.SmoothPlastic, T)
	b:pyramid(cf * CF(0, 0.16, 0) * ANG(math.pi, DEG(45), 0), 0.3, 0.6, c, M.SmoothPlastic, T)
	b:part("Ball", V(0.1, 0.1, 0.1), cf * CF(0.01, -0.47, 0), rgb(190, 0, 20), M.SmoothPlastic, { Reflectance = 0.3 }) -- drop
	b:part("Block", V(0.32, 0.1, 0.32), cf * CF(0, 0.47, 0), rgb(150, 40, 50), M.SmoothPlastic) -- gum
end

MODELS.CrimsonHeart = function(b, c)
	b:heart(CF(0, 0, 0), 0.55, 0.42, c, M.Glass, with(T, { Transparency = 0.2, Reflectance = 0.2 }))
	b:heart(CF(0, 0, 0), 0.32, 0.24, c:Lerp(rgb(255, 120, 120), 0.3), M.Neon, T)
end

MODELS.Moonshard = function(b, c)
	-- a crescent moon, thick in the middle, pointed at the ends
	local n = 9
	for i = 0, n - 1 do
		local t = i / (n - 1)
		local a = math.rad(-110 + t * 220)
		local thick = 0.08 + math.sin(t * math.pi) * 0.16
		b:part("Block", V(0.16, thick, thick), CF(math.cos(a) * 0.36 - 0.05, math.sin(a) * 0.36, 0) * ANG(0, 0, a + math.pi / 2), c, M.Glass, with(T, { Reflectance = 0.2 }))
	end
end

MODELS.CursedRuby = function(b, c)
	b:cut(CF(0, 0.05, 0), 0.8, 0.22, 0.5, c, M.Glass, with(T, { Transparency = 0.25, Reflectance = 0.2 }))
	b:octa(CF(0, 0.02, 0), 0.25, 0.3, rgb(170, 40, 255), M.Neon) -- something trapped inside
end

MODELS.BloodChalice = function(b, c)
	local gold = with(T, { Reflectance = 0.12 })
	c = c:Lerp(rgb(215, 160, 35), 0.55)
	b:part("Cylinder", V(0.08, 0.5, 0.5), CF(0, -0.45, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.4, 0.1, 0.1), CF(0, -0.22, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Ball", V(0.16, 0.16, 0.16), CF(0, -0.2, 0), c, M.SmoothPlastic, gold)
	b:part("Egg", V(0.62, 0.5, 0.62), CF(0, 0.08, 0), c, M.SmoothPlastic, gold) -- cup
	b:part("Cylinder", V(0.36, 0.66, 0.66), CF(0, 0.38, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.02, 0.58, 0.58), CF(0, 0.55, 0) * ANG(0, 0, DEG(90)), rgb(150, 0, 15), M.SmoothPlastic, { Reflectance = 0.3 }) -- blood
	b:part("Ball", V(0.1, 0.1, 0.1), CF(0.33, 0.4, 0), rgb(150, 0, 15), M.SmoothPlastic, { Reflectance = 0.3 }) -- drip
end

MODELS.BloodCrown = function(b, c)
	b:crown(c, M.SmoothPlastic, with(T, { Reflectance = 0.08 }), 5, 0.36, rgb(30, 10, 15), { rgb(20, 20, 25), rgb(255, 30, 40) })
end

MODELS.EyeOfTheBloodMoon = function(b, c)
	-- a blood-red moon with an eye opening in it
	b:part("Ball", V(0.9, 0.9, 0.9), CF(0, 0, 0), rgb(150, 20, 25), M.Slate)
	for _, k in ipairs({ { 40, 120, 0.2 }, { -30, 200, 0.16 }, { 60, 300, 0.14 } }) do
		b:part("Cylinder", V(0.05, k[3], k[3]), ANG(0, DEG(k[2]), 0) * ANG(DEG(k[1]), 0, 0) * CF(0, 0, -0.43) * ANG(0, DEG(90), 0), rgb(100, 10, 15), M.Slate)
	end
	b:part("Egg", V(0.56, 0.34, 0.2), CF(0, 0, 0.38), BLACK, M.SmoothPlastic)
	b:part("Egg", V(0.28, 0.28, 0.1), CF(0, 0, 0.47), c, M.Neon, T) -- iris
	b:part("Egg", V(0.075, 0.19, 0.035), CF(0, 0, 0.51), BLACK, M.SmoothPlastic) -- slit
end

-- HIGH NOON CRATE ---------------------------------------------------
MODELS.Tumbleweed = function(b, c)
	-- a ball of tangled dry twigs
	for i = 1, 16 do
		local cf = ANG(DEG(b:r(0, 180)), DEG(b:r(0, 360)), DEG(b:r(0, 180)))
		b:part("Block", V(0.04, 0.04, b:r(0.55, 0.8)), cf * CF(b:r(-0.12, 0.12), b:r(-0.12, 0.12), 0),
			c:Lerp(i % 3 == 0 and BLACK or WHITE, b:r(0, 0.15)), M.Wood, T)
	end
end

MODELS.DesertGlass = function(b, c)
	b:chunk(CF(0, -0.05, 0), V(0.65, 0.5, 0.6), c, M.Glass, 3, with(T, { Transparency = 0.25, Reflectance = 0.15 }))
end

MODELS.CactusFlower = function(b, c)
	local green = rgb(70, 160, 80)
	b:part("Cylinder", V(0.55, 0.32, 0.32), CF(0, -0.15, 0) * ANG(0, 0, DEG(90)), green, M.SmoothPlastic)
	b:part("Ball", V(0.32, 0.32, 0.32), CF(0, 0.12, 0), green, M.SmoothPlastic)
	b:part("Cylinder", V(0.22, 0.16, 0.16), CF(0.22, -0.08, 0) * ANG(0, 0, DEG(90)), green, M.SmoothPlastic) -- arm
	b:part("Ball", V(0.16, 0.16, 0.16), CF(0.22, 0.03, 0), green, M.SmoothPlastic)
	b:part("Block", V(0.14, 0.12, 0.16), CF(0.12, -0.15, 0), green, M.SmoothPlastic)
	for i = 0, 4 do -- flower on top
		local a = i / 5 * math.pi * 2
		b:part("Egg", V(0.16, 0.05, 0.1), CF(math.cos(a) * 0.09, 0.3, math.sin(a) * 0.09) * ANG(0, -a, DEG(15)), c, M.SmoothPlastic, T)
	end
	b:part("Ball", V(0.09, 0.09, 0.09), CF(0, 0.32, 0), rgb(255, 220, 80), M.SmoothPlastic)
	b:part("Cylinder", V(0.12, 0.46, 0.46), CF(0, -0.45, 0) * ANG(0, 0, DEG(90)), rgb(190, 100, 60), M.SmoothPlastic) -- little pot
end

MODELS.SunbakedAmber = function(b, c)
	-- a drop of amber with a bug stuck inside
	b:part("Egg", V(0.8, 0.6, 0.65), CF(0, -0.03, 0), c, M.Glass, with(T, { Transparency = 0.35, Reflectance = 0.15 }))
	local bug = rgb(45, 30, 20)
	b:part("Egg", V(0.18, 0.1, 0.12), CF(0, 0, 0), bug, M.SmoothPlastic)
	b:part("Ball", V(0.08, 0.08, 0.08), CF(0.11, 0.01, 0), bug, M.SmoothPlastic)
	for i = -1, 1 do
		b:part("Block", V(0.02, 0.02, 0.22), CF(i * 0.05, -0.02, 0) * ANG(0, DEG(i * 20), 0), bug, M.SmoothPlastic)
	end
end

MODELS.SheriffsStar = function(b, c)
	local p = with(T, { Reflectance = 0.15 })
	b:star(CF(0, 0, 0), 5, 0.26, 0.3, 0.1, c, M.SmoothPlastic, p)
	for i = 0, 4 do -- round tips
		local a = i / 5 * math.pi * 2
		b:part("Ball", V(0.12, 0.12, 0.12), CF(math.sin(a) * 0.47, math.cos(a) * 0.47, 0), c, M.SmoothPlastic, p)
	end
	b:part("Cylinder", V(0.12, 0.26, 0.26), CF(0, 0, 0) * ANG(0, DEG(90), 0), c:Lerp(BLACK, 0.2), M.SmoothPlastic, p)
end

MODELS.RattlerFang = function(b, c)
	-- a long curved snake fang
	b:part("Block", V(0.22, 0.25, 0.22), CF(-0.1, 0.32, 0) * ANG(0, 0, DEG(-10)), c, M.SmoothPlastic, T)
	b:part("Block", V(0.18, 0.3, 0.18), CF(-0.04, 0.08, 0) * ANG(0, 0, DEG(-20)), c, M.SmoothPlastic, T)
	b:pyramid(CF(0.03, -0.06, 0) * ANG(math.pi, DEG(45), DEG(-35)), 0.18, 0.4, c, M.SmoothPlastic, T)
	b:part("Ball", V(0.07, 0.07, 0.07), CF(0.27, -0.38, 0), rgb(120, 220, 60), M.Neon) -- venom
end

MODELS.GoldenSpur = function(b, c)
	local p = with(T, { Reflectance = 0.25 })
	-- U-shaped band
	for i = 0, 6 do
		local a = math.rad(200 + i * 20)
		b:part("Block", V(0.16, 0.13, 0.13), CF(math.cos(a) * 0.32 - 0.12, math.sin(a) * 0.32, 0) * ANG(0, 0, a + math.pi / 2), c, M.SmoothPlastic, p)
	end
	b:part("Block", V(0.3, 0.1, 0.1), CF(0.12, 0, 0), c, M.SmoothPlastic, p) -- shank
	b:part("Cylinder", V(0.07, 0.16, 0.16), CF(0.34, 0, 0) * ANG(0, DEG(90), 0), c, M.SmoothPlastic, p) -- spinning rowel
	for i = 0, 3 do
		b:part("Block", V(0.05, 0.46, 0.05), CF(0.34, 0, 0) * ANG(0, 0, DEG(45 * i)) * ANG(0, DEG(45), 0), c, M.SmoothPlastic, p)
	end
end

MODELS.OutlawsTreasure = function(b, c)
	-- a little treasure chest spilling gold
	local wood = rgb(120, 75, 40)
	local p = with(T, { Reflectance = 0.25 })
	b:part("Block", V(0.8, 0.4, 0.5), CF(0, -0.25, 0), wood, M.Wood)
	b:part("Block", V(0.82, 0.06, 0.52), CF(0, -0.07, 0), c, M.SmoothPlastic, p) -- trim
	b:part("Block", V(0.8, 0.3, 0.06), CF(0, 0.15, -0.28) * ANG(DEG(-25), 0, 0), wood, M.Wood) -- open lid
	b:part("Block", V(0.12, 0.14, 0.04), CF(0, -0.15, 0.26), c, M.SmoothPlastic, p) -- lock
	b:part("Egg", V(0.7, 0.24, 0.42), CF(0, -0.05, 0), c, M.SmoothPlastic, p) -- pile of gold
	for i, k in ipairs({ { -0.2, 0.06, 0.1, 20 }, { 0.15, 0.08, -0.05, -15 }, { 0.3, -0.02, 0.15, 50 }, { -0.05, 0.12, 0.0, 70 } }) do
		b:part("Cylinder", V(0.03, 0.16, 0.16), CF(k[1], k[2], k[3]) * ANG(0, DEG(k[4]), DEG(70)), c:Lerp(WHITE, 0.15), M.SmoothPlastic, p)
	end
	b:part("Ball", V(0.1, 0.1, 0.1), CF(0.05, 0.1, 0.12), rgb(220, 30, 50), M.Glass) -- a ruby
end

MODELS.MiragePearl = function(b, c)
	-- a shimmering, half-there pearl
	b:part("Ball", V(0.6, 0.6, 0.6), CF(0, 0, 0), c, M.Glass, with(T, { Transparency = 0.45, Reflectance = 0.3 }))
	b:part("Ball", V(0.34, 0.34, 0.34), CF(0, 0, 0), c:Lerp(WHITE, 0.4), M.Neon, T)
	for i, y in ipairs({ -0.38, -0.46 }) do -- heat-haze rings
		b:ring(CF(0, y, 0) * ANG(DEG(90), 0, 0), 0.24 + i * 0.06, 0.025, 12, c, M.Glass, with(T, { Transparency = 0.4 }))
	end
end

MODELS.NoonSun = function(b, c)
	-- a sun with a clock face, both hands stuck on twelve
	b:part("Cylinder", V(0.18, 0.62, 0.62), CF(0, 0, 0) * ANG(0, DEG(90), 0), c, M.Neon, T)
	local ray = c:Lerp(rgb(255, 160, 40), 0.4)
	for i = 0, 11 do
		local a = i / 12 * math.pi * 2
		local len = i % 3 == 0 and 0.22 or 0.15
		b:part("Block", V(0.1, 0.1, 0.08), CF(math.sin(a) * (0.29 + len / 3), math.cos(a) * (0.29 + len / 3), 0) * ANG(0, 0, -a) * ANG(0, 0, DEG(45)) * CF(0, 0, 0), ray, M.Neon, T)
		b:part("Wedge", V(0.08, len, 0.1), CF(math.sin(a) * (0.33 + len / 2), math.cos(a) * (0.33 + len / 2), 0) * ANG(0, 0, -a) * ANG(0, DEG(90), 0), ray, M.Neon, T)
	end
	b:part("Cylinder", V(0.04, 0.5, 0.5), CF(0, 0, 0.1) * ANG(0, DEG(90), 0), rgb(255, 250, 225), M.SmoothPlastic) -- clock face
	local ink = rgb(70, 45, 20)
	b:part("Block", V(0.05, 0.2, 0.03), CF(0, 0.08, 0.13), ink, M.SmoothPlastic) -- hour hand
	b:part("Block", V(0.035, 0.24, 0.03), CF(0, 0.1, 0.14), ink, M.SmoothPlastic) -- minute hand
	b:part("Cylinder", V(0.04, 0.06, 0.06), CF(0, 0, 0.15) * ANG(0, DEG(90), 0), ink, M.SmoothPlastic)
	for i = 0, 3 do -- 12, 3, 6, 9 marks
		local a = i * math.pi / 2
		b:part("Block", V(0.03, 0.06, 0.02), CF(math.sin(a) * 0.2, math.cos(a) * 0.2, 0.13) * ANG(0, 0, -a), ink, M.SmoothPlastic)
	end
end

-- a little feathered wing sticking out sideways (side = 1 right, -1 left)
function B:wing(cf, side, size, color, mat)
	for i = 0, 2 do
		local len = size * (1 - i * 0.22)
		self:part("Block", V(len, size * 0.24, 0.05), cf * CF(0, -i * size * 0.22, 0) * ANG(0, 0, DEG(side * (32 - i * 10))) * CF(side * len / 2, 0, 0),
			color:Lerp(WHITE, i * 0.15), mat or M.SmoothPlastic)
	end
end

-- LEGENDARY EXOTIC --------------------------------------------------
MODELS.RoyalSceptre = function(b, c)
	local gold = with(T, { Reflectance = 0.25 })
	local cf = ANG(0, 0, DEG(-20))
	b:part("Cylinder", V(0.95, 0.08, 0.08), cf * CF(0, -0.05, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Ball", V(0.14, 0.14, 0.14), cf * CF(0, -0.52, 0), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.08, 0.22, 0.22), cf * CF(0, 0.38, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:cut(cf * CF(0, 0.5, 0), 0.26, 0.08, 0.14, rgb(200, 245, 255), M.Glass, { Reflectance = 0.3 })
	b:part("Ball", V(0.1, 0.1, 0.1), cf * CF(0, 0.12, 0.05), rgb(220, 30, 50), M.Glass, { Reflectance = 0.3 })
end

-- ANCIENT CRATE -----------------------------------------------------
MODELS.TempleStone = function(b, c)
	local cf, size = b:chunk(CF(0, -0.05, 0), V(0.8, 0.65, 0.75), c, M.Sandstone, 2, T)
	b:part("Block", V(0.83, 0.08, 0.78), cf * CF(0, 0.12, 0), rgb(230, 185, 70), M.SmoothPlastic, { Reflectance = 0.2 })
end

MODELS.RuneStone = function(b, c)
	b:part("Block", V(0.6, 0.85, 0.24), CF(0, 0, 0) * ANG(0, 0, DEG(4)), c, M.Slate, T)
	b:pyramid(CF(0, 0.42, 0) * ANG(0, 0, DEG(4)), 0.6, 0.12, c, M.Slate, T)
	local glow = rgb(90, 220, 255)
	for _, z in ipairs({ 0.125, -0.125 }) do
		b:part("Block", V(0.05, 0.4, 0.02), CF(-0.08, 0.05, z), glow, M.Neon)
		b:part("Block", V(0.2, 0.05, 0.02), CF(0.02, 0.2, z) * ANG(0, 0, DEG(-30)), glow, M.Neon)
		b:part("Block", V(0.2, 0.05, 0.02), CF(0.02, -0.05, z) * ANG(0, 0, DEG(30)), glow, M.Neon)
	end
end

MODELS.ClayTablet = function(b, c)
	local cf = CF(0, 0, 0) * ANG(DEG(-15), DEG(10), 0)
	b:part("Block", V(0.65, 0.85, 0.14), cf, c, M.SmoothPlastic, T)
	for row = 0, 4 do -- carved writing
		for col = 0, 2 do
			b:part("Wedge", V(0.06, 0.06, 0.1), cf * CF(-0.18 + col * 0.18 + (row % 2) * 0.04, 0.28 - row * 0.14, 0.06) * ANG(DEG(90), 0, 0), c:Lerp(BLACK, 0.4), M.SmoothPlastic, T)
		end
	end
end

MODELS.BronzeScarab = function(b, c)
	local p = with(T, { Reflectance = 0.08 })
	c = c:Lerp(rgb(160, 95, 30), 0.4)
	b:part("Egg", V(0.55, 0.32, 0.75), CF(0, -0.05, 0.02), c, M.SmoothPlastic, p)
	b:part("Block", V(0.02, 0.06, 0.6), CF(0, 0.1, 0.02), c:Lerp(BLACK, 0.4), M.SmoothPlastic, T) -- wing line
	b:part("Egg", V(0.32, 0.2, 0.22), CF(0, -0.03, -0.42), c:Lerp(BLACK, 0.15), M.SmoothPlastic, p) -- head
	for _, s in ipairs({ -1, 1 }) do
		for i = -1, 1 do
			b:part("Block", V(0.22, 0.04, 0.04), CF(s * 0.32, -0.15, i * 0.18) * ANG(0, DEG(s * i * 20), DEG(s * -25)), c:Lerp(BLACK, 0.3), M.SmoothPlastic, T)
		end
	end
	b:part("Ball", V(0.14, 0.14, 0.14), CF(0, 0.12, 0.1), rgb(60, 140, 255), M.Glass, { Reflectance = 0.3 }) -- jewel on its back
end

MODELS.ObsidianBlade = function(b, c)
	-- a stone dagger, point up
	local p = with(T, { Reflectance = 0.3 })
	b:part("Block", V(0.22, 0.5, 0.06), CF(0, 0.12, 0), c, M.SmoothPlastic, p)
	b:part("Wedge", V(0.06, 0.25, 0.11), CF(0.055, 0.495, 0) * ANG(0, DEG(-90), 0), c, M.SmoothPlastic, p)
	b:part("Wedge", V(0.06, 0.25, 0.11), CF(-0.055, 0.495, 0) * ANG(0, DEG(90), 0), c, M.SmoothPlastic, p)
	b:part("Block", V(0.38, 0.07, 0.1), CF(0, -0.15, 0), rgb(220, 175, 70), M.SmoothPlastic, { Reflectance = 0.2 }) -- guard
	b:part("Cylinder", V(0.3, 0.09, 0.09), CF(0, -0.33, 0) * ANG(0, 0, DEG(90)), rgb(110, 70, 40), M.Wood) -- grip
	b:part("Ball", V(0.12, 0.12, 0.12), CF(0, -0.5, 0), rgb(220, 175, 70), M.SmoothPlastic, { Reflectance = 0.2 })
end

MODELS.JadeMask = function(b, c)
	local p = with(T, { Reflectance = 0.2 })
	b:part("Egg", V(0.66, 0.85, 0.22), CF(0, 0, 0), c, M.SmoothPlastic, p)
	local dark = c:Lerp(BLACK, 0.6)
	for _, s in ipairs({ -1, 1 }) do
		b:part("Block", V(0.16, 0.07, 0.04), CF(s * 0.14, 0.1, 0.1), dark, M.SmoothPlastic, T) -- eyes
	end
	b:part("Block", V(0.2, 0.05, 0.04), CF(0, -0.2, 0.1), dark, M.SmoothPlastic, T) -- mouth
	b:part("Wedge", V(0.08, 0.14, 0.06), CF(0, -0.03, 0.12), c:Lerp(WHITE, 0.15), M.SmoothPlastic, T) -- nose
	b:part("Block", V(0.68, 0.08, 0.2), CF(0, 0.3, 0.01), rgb(230, 185, 70), M.SmoothPlastic, { Reflectance = 0.2 }) -- gold band
end

MODELS.SunDisc = function(b, c)
	local p = with(T, { Reflectance = 0.2 })
	b:part("Cylinder", V(0.1, 0.62, 0.62), CF(0, 0, 0) * ANG(0, DEG(90), 0), c, M.SmoothPlastic, p)
	for i = 0, 7 do
		local a = i / 8 * math.pi * 2
		b:part("Block", V(0.08, 0.18, 0.06), CF(math.sin(a) * 0.38, math.cos(a) * 0.38, 0) * ANG(0, 0, -a), c, M.SmoothPlastic, p)
	end
	b:part("Cylinder", V(0.13, 0.4, 0.4), CF(0, 0, 0) * ANG(0, DEG(90), 0), c:Lerp(rgb(200, 120, 20), 0.35), M.SmoothPlastic, p)
	b:part("Ball", V(0.16, 0.16, 0.16), CF(0, 0, 0.05), rgb(220, 30, 40), M.Glass, { Reflectance = 0.3 })
end

MODELS.PharaohsMask = function(b, c)
	local p = with(T, { Reflectance = 0.25 })
	local blue = rgb(40, 70, 190)
	-- striped headdress behind and beside the face
	b:part("Block", V(0.8, 0.55, 0.22), CF(0, 0.12, -0.08), c, M.SmoothPlastic, p)
	for i = 0, 3 do
		b:part("Block", V(0.82, 0.05, 0.24), CF(0, 0.3 - i * 0.12, -0.08), blue, M.SmoothPlastic)
	end
	for _, s in ipairs({ -1, 1 }) do
		b:part("Block", V(0.18, 0.5, 0.2), CF(s * 0.32, -0.25, -0.02), c, M.SmoothPlastic, p)
		for i = 0, 2 do
			b:part("Block", V(0.2, 0.05, 0.22), CF(s * 0.32, -0.08 - i * 0.14, -0.02), blue, M.SmoothPlastic)
		end
	end
	b:part("Egg", V(0.42, 0.55, 0.22), CF(0, -0.05, 0.06), c, M.SmoothPlastic, p) -- face
	for _, s in ipairs({ -1, 1 }) do
		b:part("Block", V(0.12, 0.05, 0.04), CF(s * 0.09, 0.03, 0.17), rgb(20, 20, 30), M.SmoothPlastic)
	end
	b:part("Block", V(0.08, 0.2, 0.08), CF(0, -0.4, 0.06), blue, M.SmoothPlastic) -- beard
	b:part("Block", V(0.06, 0.12, 0.06), CF(0, 0.32, 0.06), rgb(220, 40, 40), M.SmoothPlastic) -- little cobra
end

MODELS.GoldenIdol = function(b, c)
	local p = with(T, { Reflectance = 0.3 })
	b:part("Block", V(0.5, 0.12, 0.4), CF(0, -0.46, 0), c:Lerp(BLACK, 0.15), M.SmoothPlastic, p) -- base
	b:part("Block", V(0.32, 0.42, 0.26), CF(0, -0.18, 0), c, M.SmoothPlastic, p) -- body
	b:part("Ball", V(0.36, 0.36, 0.36), CF(0, 0.2, 0), c, M.SmoothPlastic, p) -- head
	b:part("Block", V(0.42, 0.08, 0.3), CF(0, 0.38, 0), c, M.SmoothPlastic, p) -- headdress
	for _, s in ipairs({ -1, 1 }) do
		b:part("Block", V(0.08, 0.28, 0.08), CF(s * 0.2, -0.14, 0.06) * ANG(DEG(-20), 0, 0), c, M.SmoothPlastic, p) -- arms
		b:part("Ball", V(0.07, 0.07, 0.07), CF(s * 0.07, 0.22, 0.16), rgb(230, 30, 40), M.Neon) -- red eyes
	end
end

MODELS.CursedAmulet = function(b, c)
	local gold = rgb(200, 160, 60)
	b:ring(CF(0, -0.05, 0), 0.3, 0.09, 12, gold, M.SmoothPlastic, { Reflectance = 0.2 })
	b:part("Egg", V(0.42, 0.48, 0.16), CF(0, -0.05, 0), c, M.Neon, T)
	for i = 1, 4 do -- chain going up
		b:part("Ball", V(0.08, 0.08, 0.08), CF(math.sin(i) * 0.04, 0.27 + i * 0.07, 0), gold, M.SmoothPlastic, { Reflectance = 0.2 })
	end
end

MODELS.EternalTorch = function(b, c)
	b:part("Cylinder", V(0.6, 0.12, 0.12), CF(0, -0.22, 0) * ANG(0, 0, DEG(90)), rgb(110, 75, 45), M.Wood)
	b:part("Cylinder", V(0.14, 0.3, 0.3), CF(0, 0.1, 0) * ANG(0, 0, DEG(90)), rgb(210, 170, 70), M.SmoothPlastic, { Reflectance = 0.2 })
	b:part("Egg", V(0.3, 0.42, 0.3), CF(0, 0.32, 0), c, M.Neon, T)
	b:part("Egg", V(0.18, 0.3, 0.18), CF(0.02, 0.4, 0), rgb(255, 235, 140), M.Neon)
	b:pyramid(CF(0, 0.45, 0) * ANG(0, DEG(45), 0), 0.12, 0.18, c, M.Neon, T)
end

MODELS.CrystalPyramid = function(b, c)
	b:pyramid(CF(0, -0.42, 0), 0.95, 0.85, c, M.Glass, with(T, { Transparency = 0.3, Reflectance = 0.25 }))
	b:pyramid(CF(0, -0.3, 0), 0.45, 0.42, c:Lerp(WHITE, 0.4), M.Neon, T)
	b:pyramid(CF(0, 0.26, 0), 0.24, 0.18, rgb(255, 205, 70), M.SmoothPlastic, { Reflectance = 0.3 }) -- gold capstone
end

-- DIVINE CRATE ------------------------------------------------------
MODELS.CloudStone = function(b, c)
	for _, k in ipairs({ { 0, -0.05, 0, 0.55 }, { -0.25, -0.12, 0.05, 0.42 }, { 0.26, -0.12, -0.03, 0.44 }, { 0.05, 0.12, -0.08, 0.4 }, { -0.05, -0.15, 0.2, 0.36 } }) do
		b:part("Ball", V(k[4], k[4], k[4]), CF(k[1], k[2], k[3]), c, M.SmoothPlastic, T)
	end
end

MODELS.Celestine = function(b, c)
	b:cluster(nil, { { 0, 0, 0, 0, 0.24, 0.48 }, { 0.2, 0.08, 10, -28, 0.2, 0.34 }, { -0.2, -0.05, -12, 26, 0.18, 0.3 }, { 0.02, -0.2, -26, 0, 0.16, 0.24 } }, c, M.Glass, CLEAR)
end

MODELS.HaloQuartz = function(b, c)
	b:shard(CF(0, -0.08, 0) * ANG(DEG(6), DEG(45), DEG(-6)), 0.3, 0.42, 0.22, c, M.Glass, CLEAR)
	b.orbit=0.78
	b:ring(CF(0, 0.45, 0) * ANG(DEG(90), 0, 0), 0.22, 0.04, 12, rgb(255, 220, 110), M.Neon)
	b.orbit=nil
end

MODELS.SunbeamShard = function(b, c)
	b:shard(CF(0, 0, 0) * ANG(DEG(10), DEG(30), DEG(-15)), 0.3, 0.5, 0.25, c, M.Glass, with(T, { Transparency = 0.1, Reflectance = 0.2 }))
	b:shard(CF(0, 0, 0) * ANG(DEG(10), DEG(30), DEG(-15)), 0.14, 0.4, 0.15, c:Lerp(WHITE, 0.4), M.Neon, T)
end

MODELS.AngelsTear = function(b, c)
	-- a teardrop
	local p = with(T, { Transparency = 0.15, Reflectance = 0.25 })
	b:part("Ball", V(0.55, 0.55, 0.55), CF(0, -0.18, 0), c, M.Glass, p)
	b:pyramid(CF(0, -0.02, 0) * ANG(0, DEG(45), 0), 0.39, 0.5, c, M.Glass, p)
	b:part("Ball", V(0.14, 0.14, 0.14), CF(-0.1, -0.08, 0.2), WHITE, M.Neon) -- shine
end

MODELS.HeavenlyPearl = function(b, c)
	b:part("Ball", V(0.55, 0.55, 0.55), CF(0, 0, 0), c, M.SmoothPlastic, with(T, { Reflectance = 0.4 }))
	b:wing(CF(0.22, 0.08, 0), 1, 0.34, WHITE)
	b:wing(CF(-0.22, 0.08, 0), -1, 0.34, WHITE)
end

MODELS.SeraphCrystal = function(b, c)
	b:octa(CF(0, 0, 0) * ANG(0, DEG(20), 0), 0.45, 0.8, c, M.Glass, with(T, { Reflectance = 0.25 }))
	for _, y in ipairs({ 0.14, -0.06 }) do
		b:wing(CF(0.12, y, 0), 1, 0.3, WHITE)
		b:wing(CF(-0.12, y, 0), -1, 0.3, WHITE)
	end
end

MODELS.HolyGrail = function(b, c)
	local gold = with(T, { Reflectance = 0.25 })
	b:part("Cylinder", V(0.08, 0.46, 0.46), CF(0, -0.46, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.36, 0.1, 0.1), CF(0, -0.24, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Ball", V(0.16, 0.16, 0.16), CF(0, -0.2, 0), c, M.SmoothPlastic, gold)
	b:part("Egg", V(0.56, 0.44, 0.56), CF(0, 0.06, 0), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.3, 0.6, 0.6), CF(0, 0.32, 0) * ANG(0, 0, DEG(90)), c, M.SmoothPlastic, gold)
	b:part("Cylinder", V(0.02, 0.52, 0.52), CF(0, 0.47, 0) * ANG(0, 0, DEG(90)), rgb(255, 250, 220), M.Neon) -- holy light
	b:ring(CF(0, 0.66, 0) * ANG(DEG(90), 0, 0), 0.2, 0.035, 12, rgb(255, 230, 120), M.Neon)
end

MODELS.AngelsHalo = function(b, c)
	b.orbit=-0.42
	b:ring(CF(0, 0.05, 0) * ANG(DEG(70), 0, 0), 0.38, 0.1, 16, c, M.Neon, T)
	b.orbit=nil
	for i, k in ipairs({ { -0.2, -0.3, 30 }, { 0.15, -0.38, -20 }, { 0.3, -0.2, 50 } }) do -- floating feathers
		b:part("Egg", V(0.08, 0.26, 0.03), CF(k[1], k[2], 0.1) * ANG(0, 0, DEG(k[3])), WHITE, M.SmoothPlastic)
	end
end

MODELS.WingsOfDawn = function(b, c)
	b:part("Ball", V(0.24, 0.24, 0.24), CF(0, 0, 0), rgb(255, 245, 210), M.Neon)
	for _, s in ipairs({ -1, 1 }) do
		for i = 0, 3 do
			local len = 0.55 - i * 0.1
			local col = c:Lerp(WHITE, i * 0.25)
			b:part("Block", V(len, 0.13, 0.05), CF(s * 0.08, 0.15 - i * 0.12, 0) * ANG(0, 0, DEG(s * (35 - i * 14))) * CF(s * len / 2, 0, 0), col, M.SmoothPlastic, i == 0 and T or nil)
		end
	end
end

MODELS.Divinium = function(b, c)
	-- the purest ore: a radiant white-gold crystal cluster with a halo above it
	local glass = with(T, { Transparency = 0.15, Reflectance = 0.3 })
	b:cluster(nil, {
		{ 0, 0, 0, 0, 0.3, 0.55 }, { 0.24, 0.06, 8, -30, 0.22, 0.4 }, { -0.24, 0.04, -6, 30, 0.22, 0.36 },
		{ 0.04, -0.24, -30, 6, 0.2, 0.32 }, { -0.04, 0.24, 30, -4, 0.18, 0.3 },
	}, c, M.Glass, glass)
	b:part("Ball", V(0.34, 0.34, 0.34), CF(0, -0.28, 0), rgb(255, 245, 200), M.Neon) -- glowing core
	b.orbit=0.65
	b:ring(CF(0, 0.55, 0) * ANG(DEG(90), 0, 0), 0.24, 0.045, 14, rgb(255, 220, 110), M.Neon)
	b.orbit=nil
end

------------------------------------------------------------------
-- CRATES: a chunky wooden crate with edge beams, plus a small themed touch each.
-- Unit box: the crate fills -0.5..0.5. Every builder gets b (builder) and r (rarity entry).
------------------------------------------------------------------
local WOOD = rgb(150, 105, 65)

-- body + 12 edge beams
function B:crateBox(body, bodyMat, trim, trimMat, trimProps, bodyProps)
	self:part("Block", V(0.96, 0.96, 0.96), CF(), body, bodyMat or M.WoodPlanks, bodyProps)
	local t, e = 0.12, 0.5 - 0.05
	for _, a in ipairs({ -e, e }) do
		for _, bb in ipairs({ -e, e }) do
			self:part("Block", V(1.02, t, t), CF(0, a, bb), trim, trimMat or M.WoodPlanks, trimProps)
			self:part("Block", V(t, 1.02, t), CF(a, 0, bb), trim, trimMat or M.WoodPlanks, trimProps)
			self:part("Block", V(t, t, 1.02), CF(a, bb, 0), trim, trimMat or M.WoodPlanks, trimProps)
		end
	end
end

-- call fn(cf) for each of the 4 side faces; cf sits on the face, +Z pointing out
function B:sides(fn)
	for k = 0, 3 do
		fn(ANG(0, DEG(90 * k), 0) * CF(0, 0, 0.5))
	end
end

-- a diagonal plank brace on each side face
function B:braces(color, mat)
	self:sides(function(cf)
		self:part("Block", V(1.1, 0.1, 0.04), cf * CF(0, 0, 0.005) * ANG(0, 0, DEG(45)), color, mat or M.WoodPlanks)
	end)
end

local CRATES = {}
CRATES["Christmas Present"]=function(b)
	local gold=rgb(255,209,65)
	b:part("Block",V(1,1,1),CF(),rgb(196,24,56),M.SmoothPlastic)
	b:part("Block",V(1.05,.2,1.05),CF(0,.41,0),rgb(14,138,84),M.SmoothPlastic)
	for i=0,1 do
		b:part("Block",V(.17,1.04,1.07),ANG(0,i*math.pi/2,0),gold,M.Metal)
		local s=i*2-1
		b:part("Egg",V(.44,.19,.23),CF(s*.21,.65,0)*ANG(0,0,s*.45),gold,M.Metal)
	end
	b:part("Ball",V(.23,.23,.23),CF(0,.61,0),gold,M.Metal)
end

CRATES.Common = function(b, r)
	b:crateBox(WOOD, M.WoodPlanks, rgb(105, 70, 40))
	b:braces(rgb(120, 82, 48))
end

CRATES.Uncommon = function(b, r)
	b:crateBox(r.Color:Lerp(WOOD, 0.45), M.WoodPlanks, rgb(90, 95, 100), M.Metal)
	b:braces(r.Color:Lerp(WOOD, 0.6))
end

CRATES.Rare = function(b, r)
	b:crateBox(r.Color:Lerp(WOOD, 0.4), M.WoodPlanks, rgb(170, 175, 185), M.SmoothPlastic, { Reflectance = 0.2 })
	b:sides(function(cf) -- a blue gem stud on each side
		b:part("Block", V(0.22, 0.22, 0.06), cf * ANG(0, 0, DEG(45)), r.Color, M.Glass, { Reflectance = 0.2 })
	end)
end

CRATES.Epic = function(b, r)
	b:crateBox(r.Color:Lerp(WOOD, 0.35), M.WoodPlanks, rgb(60, 30, 90), M.SmoothPlastic)
	b:sides(function(cf)
		b:pyramid(cf * ANG(DEG(90), DEG(45), 0), 0.26, 0.1, r.Color:Lerp(WHITE, 0.2), M.Glass, { Reflectance = 0.2 })
	end)
	for _, x in ipairs({ -0.5, 0.5 }) do -- corner caps
		for _, z in ipairs({ -0.5, 0.5 }) do
			b:part("Block", V(0.18, 0.18, 0.18), CF(x, 0.5, z), rgb(230, 190, 80), M.SmoothPlastic, { Reflectance = 0.2 })
		end
	end
end

CRATES.Legendary = function(b, r)
	-- a treasure chest look: gold trim and a big lock
	local gold = rgb(255, 200, 60)
	b:crateBox(rgb(130, 80, 40), M.WoodPlanks, gold, M.SmoothPlastic, { Reflectance = 0.25 })
	b:part("Block", V(1.0, 0.08, 1.0), CF(0, 0.12, 0), gold, M.SmoothPlastic, { Reflectance = 0.25 }) -- lid line
	b:sides(function(cf)
		b:part("Block", V(0.2, 0.26, 0.06), cf * CF(0, 0.05, 0.01), gold, M.SmoothPlastic, { Reflectance = 0.25 })
		b:part("Block", V(0.05, 0.08, 0.02), cf * CF(0, 0.02, 0.05), rgb(60, 40, 20), M.SmoothPlastic)
	end)
	b:part("Block", V(0.22, 0.22, 0.22), CF(0, 0.55, 0) * ANG(DEG(35), DEG(45), 0), rgb(200, 245, 255), M.Glass, { Reflectance = 0.3 })
end

CRATES.Mythic = function(b, r)
	b:crateBox(rgb(60, 25, 50), M.WoodPlanks, r.Color, M.Neon)
	for _, k in ipairs({ { -0.32, -0.3, 0.32, 15 }, { 0.3, 0.32, 0.26, -20 }, { 0.05, -0.05, 0.4, 5 } }) do -- crystals on top
		b:crystal(CF(k[1], 0.48, k[2]) * ANG(DEG(k[4]), DEG(45), DEG(-k[4])), 0.14, k[3] * 0.6, 0.14, r.Color, M.Glass, { Reflectance = 0.2 })
	end
end

CRATES["Blood Moon"] = function(b, r)
	b:crateBox(rgb(100, 20, 25), M.WoodPlanks, rgb(230, 220, 195), M.SmoothPlastic)
	b:sides(function(cf) -- red moon emblem
		b:part("Cylinder", V(0.05, 0.36, 0.36), cf * ANG(0, DEG(90), 0), rgb(255, 40, 40), M.Neon)
		b:part("Cylinder", V(0.06, 0.3, 0.3), cf * CF(0.07, 0.05, 0.005) * ANG(0, DEG(90), 0), rgb(100, 20, 25), M.WoodPlanks)
	end)
end

CRATES.Snow = function(b, r)
	b:crateBox(rgb(200, 220, 235), M.WoodPlanks, rgb(140, 190, 230), M.Ice)
	-- snow cap with icicles hanging off the edges
	b:part("Block", V(1.08, 0.14, 1.08), CF(0, 0.55, 0), WHITE, M.Snow)
	b:part("Block", V(0.8, 0.1, 0.8), CF(0, 0.64, 0), WHITE, M.Snow)
	b:sides(function(cf)
		for _, x in ipairs({ -0.3, 0.05, 0.32 }) do
			b:pyramid(cf * CF(x, 0.48, 0.04) * ANG(math.pi, DEG(45), 0), 0.08, 0.12 + math.abs(x) * 0.15, rgb(200, 235, 255), M.Ice, { Transparency = 0.1 })
		end
	end)
end

CRATES.Celestial = function(b, r)
	b:crateBox(rgb(35, 30, 80), M.SmoothPlastic, rgb(130, 170, 255), M.Neon)
	b:sides(function(cf) -- star emblem
		b:star(cf * CF(0, 0, 0.01), 5, 0.12, 0.1, 0.04, rgb(255, 240, 170), M.Neon)
	end)
end

CRATES["High Noon"] = function(b, r)
	b:crateBox(rgb(200, 150, 95), M.WoodPlanks, rgb(130, 85, 45))
	b:part("Block", V(1.03, 0.07, 1.03), CF(0, 0.15, 0), rgb(190, 160, 110), M.Fabric) -- rope band
	b:part("Block", V(1.03, 0.07, 1.03), CF(0, -0.15, 0), rgb(190, 160, 110), M.Fabric)
	b:sides(function(cf) -- sheriff star
		b:star(cf * CF(0, 0, 0.01), 5, 0.1, 0.09, 0.04, rgb(240, 200, 80), M.SmoothPlastic, { Reflectance = 0.2 })
	end)
end

CRATES.Ancient = function(b, r)
	-- a carved stone block with glowing gold runes
	b:crateBox(rgb(185, 160, 115), M.Sandstone, rgb(125, 105, 75), M.Slate)
	b:part("Block", V(1.06, 0.12, 1.06), CF(0, 0.52, 0), rgb(150, 128, 92), M.Slate) -- stone lid
	b:sides(function(cf)
		local gold = rgb(255, 200, 70)
		-- sun disc over a little stepped pyramid
		b:part("Cylinder", V(0.04, 0.2, 0.2), cf * CF(0, 0.14, 0.01) * ANG(0, DEG(90), 0), gold, M.Neon)
		b:part("Block", V(0.42, 0.05, 0.03), cf * CF(0, -0.04, 0.01), gold, M.Neon)
		b:part("Block", V(0.28, 0.05, 0.03), cf * CF(0, -0.12, 0.01), gold, M.Neon)
		b:part("Block", V(0.14, 0.05, 0.03), cf * CF(0, -0.2, 0.01), gold, M.Neon)
	end)
end

CRATES.Divine = function(b, r)
	-- white and gold, with little wings and a halo
	local gold = rgb(255, 210, 90)
	b:crateBox(rgb(250, 248, 242), M.SmoothPlastic, gold, M.SmoothPlastic, { Reflectance = 0.25 })
	for _, s in ipairs({ -1, 1 }) do -- wings sticking out of both sides, angled up
		for i = 0, 2 do
			local len = 0.5 - i * 0.1
			b:part("Block", V(len, 0.12, 0.05), CF(s * 0.5, 0.2 - i * 0.13, 0) * ANG(0, 0, DEG(s * (30 - i * 8))) * CF(s * len / 2, 0, 0), WHITE, M.SmoothPlastic)
		end
	end
	b:ring(CF(0, 0.78, 0) * ANG(DEG(90), 0, 0), 0.3, 0.05, 14, gold, M.Neon)
end

do
	local gold,coal,amethyst=rgb(221,169,80),rgb(27,24,39),rgb(175,97,255)
	local function cub(b,cf,x,y,z,c,m,t)
		b:part("Block",V(x,y,z),cf,c,m,t and {Tint=true})
	end
	local function cache(b,r)
		local gilded=r.Name=="Golden Collector’s Cache"
		local body=gilded and rgb(164,99,29) or rgb(56,36,73)
		local metal=gilded and rgb(255,215,100) or gold
		local shine=gilded and rgb(255,242,135) or amethyst
		cub(b,CF(0,-.139,0),.97,.59,.78,body,M.WoodPlanks)
		cub(b,CF(0,.224,0),.99,.23,.8,body,M.WoodPlanks)
		cub(b,CF(0,.375,0),.97,.111,.62,body,M.WoodPlanks)
		cub(b,CF(0,.446,0),.97,.055,.38,body,M.WoodPlanks)
		for _,y in ipairs({-.414,.103}) do
			cub(b,CF(0,y,0),1.02,.087,.844,coal,M.Metal)
			cub(b,CF(0,y+.045,0),1.025,.024,.848,metal,M.Metal)
		end
		for _,s in ipairs({-1,1}) do
			cub(b,CF(.372*s,.02,0),.1,.895,.826,metal,M.Metal)
			cub(b,CF(.372*s,.45,0),.109,.068,.49,metal,M.Metal)
			for _,t in ipairs({-1,1}) do
				cub(b,CF(s*.373,-.287,t*.414),.057,.06,.039,coal)
				cub(b,CF(0,.068,.439*t)*ANG(0,0,.785),.333,.333,.047,metal,M.Metal)
				cub(b,CF(0,.068,.472*t)*ANG(0,0,.785),.258,.258,.047,coal,M.Metal)
				cub(b,CF(0,.068,.501*t)*ANG(0,0,.785),.145,.145,.055,shine,M.Neon)
			end
		end
		b:pyramid(CF(0,.476,0)*ANG(0,.785,0),.24,.122,shine,M.Neon)
	end
	CRATES["Collector’s Cache"]=cache
	CRATES["Golden Collector’s Cache"]=cache
	local function ring(b,base,r,c)
		for i=1,12 do
			local a=i*math.pi/6
			cub(b,base*ANG(0,a,0)*CF(r,0,0),.032,.04,.54*r,c,M.Metal)
		end
	end
	local function crystal(b,cf,w,c)
		b:pyramid(cf,w,w*.88,c,M.Glass,{Tint=true})
		b:pyramid(cf*ANG(math.pi,0,0),w,w*1.14,c,M.SmoothPlastic,{Tint=true})
		cub(b,cf,w*1.02,.035,w*1.02,gold,M.Metal)
	end
	MODELS.Prestigium=function(b,c)
		crystal(b,ANG(0,.785,0),.445,c)
		b.orbit=0.59
		ring(b,ANG(.29,0,.35),.472,gold)
		for i=1,4 do
			local cf=ANG(.29,0,.35)*ANG(0,i*math.pi/2,0)*CF(.47,0,0)
			crystal(b,cf,.107,c)
		end
	end
	MODELS.BrokenCompass=function(b,c)
		local cf=ANG(1.13,0,0)
		b:part("Cylinder",V(.135,.88,.88),cf*ANG(0,0,1.57),gold,M.Metal)
		b:part("Cylinder",V(.15,.769,.769),cf*ANG(0,0,1.57),coal)
		for _,s in ipairs({-1,1}) do b:pyramid(cf*CF(0,.11,0)*ANG(0,0,s*1.2),.135,.35,s==1 and c or gold) end
	end
	MODELS.CollectorCoin=function(b,c)
		for i=0,2 do
			local cf=CF((i-1)*.075,i*.19-.19,0)*ANG(0,0,1.57)
			b:part("Cylinder",V(.16,.76,.76),cf,c,M.Metal,{Tint=true})
		end
		cub(b,CF(0,.31,0)*ANG(0,.785,0),.31,.08,.31,coal)
	end
	MODELS.JadeScarab=function(b,c)
		b:part("Egg",V(.64,.61,.8),CF(),c,M.Glass,{Tint=true})
		cub(b,CF(),.046,.65,.854,gold)
		for _,s in ipairs({-1,1}) do for i=-1,1 do
			cub(b,CF(.33*s,-.09,.24*i)*ANG(0,.36*i*s,.36*s),.335,.07,.07,gold)
		end end
	end
	MODELS.RoyalSeal=function(b,c)
		cub(b,CF(0,-.21,0),.72,.24,.68,gold,M.Metal)
		b:part("Cylinder",V(.46,.29,.29),CF(0,.08,0)*ANG(0,0,1.57),coal)
		crystal(b,CF(0,.34,0),.235,c)
	end
	MODELS.EnchantedHourglass=function(b,c)
		for _,s in ipairs({-1,1}) do
			cub(b,CF(0,.43*s,0),.71,.095,.71,gold,M.Metal)
			b:pyramid(CF(0,-s*.382,0)*ANG(s==1 and 0 or math.pi,0,0),.51,.413,c,M.Glass,{Tint=true})
			for _,t in ipairs({-1,1}) do cub(b,CF(.298*s,0,.298*t),.047,.84,.047,coal) end
		end
	end
	MODELS.LostCrown=function(b,c)
		ring(b,CF(0,-.24,0),.375,gold)
		for i=1,8 do
			local cf=ANG(0,i*.7854,0)*CF(.375,-.125,0)
			cub(b,cf,.095,.24,.315,gold,M.Metal)
			b:pyramid(cf*CF(0,.112,0),.204,i%2==0 and .412 or .237,c,M.Glass,{Tint=true})
		end
	end
	MODELS.EyeOfEternity=function(b,c)
		b:ring(CF(),.455,.044,18,gold,M.Metal)
		b:part("Egg",V(.79,.47,.42),CF(),rgb(57,36,98),M.SmoothPlastic)
		for _,s in ipairs({-1,1}) do
			local face=ANG(0,s==1 and 0 or math.pi,0)
			b:part("Egg",V(.47,.383,.119),face*CF(0,0,.165),c,M.Glass,{Tint=true})
			b:part("Egg",V(.295,.295,.052),face*CF(0,0,.209),rgb(208,162,255),M.Neon,{Tint=true})
			b:part("Egg",V(.137,.226,.041),face*CF(0,0,.224),rgb(44,23,76),M.SmoothPlastic)
			b:part("Ball",V(.048,.048,.048),face*CF(-.046,.065,.233),WHITE,M.Neon)
			b:pyramid(CF(0,.29*s,0)*ANG(s==1 and 0 or math.pi,0,0),.12,.104,gold,M.Metal)
		end
	end
	MODELS.CollectorsDiamond=function(b,c) crystal(b,ANG(0,.785,0),.54,c) end
	MODELS.HeartOfTime=function(b,c)
		crystal(b,ANG(0,.785,0),.37,c)
		b.orbit=-0.54
		for _,s in ipairs({-1,1}) do ring(b,ANG(.9,0,s*.86),.478,gold) end
	end
	MODELS.TheFirstGem=function(b,c)
		crystal(b,ANG(0,.785,0),.41,c)
		b.orbit=0.4
		for i=1,6 do
			local cf=ANG(0,i*1.047,0)*CF(.42,0,0)
			crystal(b,cf,.105,amethyst)
			cub(b,cf,.044,.77,.044,gold,M.Neon)
		end
	end
end
function GemModels.ApplyCrate(root, rarity)
	local build = CRATES[rarity.Name]
	if not build then return false end
	local b = setmetatable({ root = root, o = root.CFrame, s = root.Size.X, rng = Random.new(hash(rarity.Name)) }, B)
	local ok, err = pcall(build, b, rarity)
	if not ok then
		warn("[GemModels] crate " .. rarity.Name .. ": " .. tostring(err))
		for _, d in ipairs(root:GetChildren()) do
			if d.Name == "GemPiece" then d:Destroy() end
		end
		return false
	end
	root.Transparency = 1
	for _, d in ipairs(root:GetChildren()) do
		if d:IsA("SurfaceGui") then d:Destroy() end
	end
	return true
end

------------------------------------------------------------------
-- Three display drops, normalized to the same unit box as the existing gem collection.
do
	local function box(b,at,x,y,z,c,m,tint)
		b:part("Block",V(x,y,z),at,c,m,tint and {Tint=true})
	end
	local function tilt(a) return ANG(0,0,DEG(a)) end
	local iron=rgb(57,53,56)
	local dark=rgb(22,16,30)
	local oak=rgb(153,89,44)
	local rim=rgb(90,47,27)
	MODELS.WreckedCrate=function(b,c)
		local function plank(cf,x,y,z,col) box(b,cf,x,y,z,col,M.Wood) end
		plank(CF(0,-.37,0),.96,.14,.83,rim)
		for _,s in ipairs({-1,1}) do
			plank(CF(s*.418,-.095,0)*tilt(-s*5),.09,.51,.77,oak)
			plank(CF(s*.41,-.04,.36),.128,.72,.125,rim)
			plank(CF(s*.41,-.12,-.36),.13,.53,.125,rim)
		end
		for i=0,2 do
			plank(CF(0,-.22+i*.187,-.355),.78,.168,.075,oak)
			if i==0 then plank(CF(0,-.22,.354),.79,.16,.08,oak)
			else
				for _,s in ipairs({-1,1}) do
					local w=(s==1 and .285 or .225)-(i-1)*.09
					plank(CF(s*(.39-w/2),-.048+(i-1)*.16,.355)*tilt(s*9),w,.14,.075,oak)
				end
			end
		end
		plank(CF(-.245,-.095,.44)*tilt(-48),.632,.096,.06,rim)
		plank(CF(.32,-.205,.44)*tilt(42),.34,.1,.062,rim)
		plank(CF(-.155,.287,-.165)*tilt(-17),.82,.095,.35,rgb(185,114,60))
		plank(CF(.186,.175,.064)*ANG(DEG(-17),DEG(8),DEG(25)),.74,.073,.15,rim)
		for _,s in ipairs({-1,1}) do
			box(b,CF(s*.39,-.335,.434),.17,.145,.055,iron,M.Metal)
			box(b,CF(s*.39,-.335,.47),.051,.051,.02,rgb(180,172,160),M.Metal)
		end
		b:crystal(CF(.02,-.26,.162)*tilt(-18),.11,.26,.1,c,M.Neon,{Tint=true})
	end
	MODELS.Mimic=function(b,c)
		local lid=CF(0,.02,-.36)*ANG(DEG(-19),0,0)*CF(0,.072,.36)
		box(b,CF(0,-.262,0),.91,.32,.76,oak,M.WoodPlanks)
		box(b,CF(0,-.03,-.078),.849,.21,.56,dark)
		box(b,CF(0,-.098,.214),.83,.078,.405,rgb(99,21,41))
		box(b,lid,.92,.19,.76,oak,M.WoodPlanks)
		box(b,lid*CF(0,-.106,0),.95,.064,.8,iron,M.Metal)
		box(b,CF(0,-.134,0),.969,.082,.798,iron,M.Metal)
		box(b,CF(0,-.414,0),.955,.076,.79,iron,M.Metal)
		for _,s in ipairs({-1,1}) do
			box(b,lid*CF(.346*s,.014,0),.101,.206,.805,iron,M.Metal)
			box(b,CF(.346*s,-.279,0),.102,.22,.805,iron,M.Metal)
			box(b,CF(.346*s,-.27,.418),.047,.047,.03,rgb(205,150,76),M.Metal)
			box(b,lid*CF(s*.169,.012,.39)*tilt(s*14),.211,.05,.04,c,M.Neon,true)
		end
		local bone=rgb(255,230,177)
		for i=-2,2 do
			b:pyramid(lid*CF(i*.168,-.128,.316)*tilt(180),.114,math.abs(i)==2 and .197 or .115,bone)
		end
		for _,x in ipairs({-.257,-.088,.257}) do b:pyramid(CF(x,-.1,.344),.09,.108,bone) end
		box(b,CF(.085,-.067,.415)*ANG(DEG(13),0,0),.156,.067,.211,rgb(189,41,66))
		box(b,CF(.085,-.144,.522)*ANG(DEG(62),0,0),.153,.068,.148,rgb(202,48,68))
	end
	MODELS.SuspiciousCrate=function(b,c)
		local purple=rgb(64,39,85)
		local gold=rgb(220,154,65)
		box(b,CF(),.84,.77,.84,purple,M.WoodPlanks)
		for _,s in ipairs({-1,1}) do
			box(b,CF(0,s*.394,0),.95,.105,.95,dark,M.Metal)
			box(b,CF(0,s*.335,0),.875,.026,.875,c,M.Neon,true)
			for _,t in ipairs({-1,1}) do
				box(b,CF(s*.4,0,t*.4),.117,.77,.117,dark,M.Metal)
				for _,u in ipairs({-1,1}) do
					box(b,CF(s*.391,u*.394,t*.391),.184,.134,.184,gold,M.Metal)
				end
			end
		end
		for i=0,3 do
			local f=ANG(0,i*math.pi/2,0)
			for _,s in ipairs({-1,1}) do
				box(b,f*CF(0,0,.441)*tilt(s*44),.901,.074,.04,dark,M.Metal)
			end
			box(b,f*CF(0,0,.457)*tilt(45),.357,.357,.066,gold,M.Metal)
			box(b,f*CF(0,0,.495)*tilt(45),.305,.305,.029,dark,M.Metal)
			box(b,f*CF(0,0,.516)*tilt(45),.176,.176,.022,c,M.Neon,true)
			box(b,f*CF(0,0,.532),.044,.17,.02,dark)
		end
		box(b,CF(0,.456,0)*ANG(0,DEG(45),0),.382,.042,.382,gold,M.Metal)
		b:pyramid(CF(0,.48,0)*ANG(0,DEG(45),0),.267,.154,c,M.Neon,{Tint=true})
	end
end
function GemModels.Has(id)
	return MODELS[id] ~= nil
end

function GemModels.Apply(root, id, scale)
	local build = MODELS[id]
	if not build then return false end
	local b = setmetatable({
		root = root,
		o = CF(root.Position), -- built upright
		s = root.Size.X * (scale or 1.05),
		rng = Random.new(hash(id)),
	}, B)
	root.CFrame = b.o
	local ok, err = pcall(build, b, root.Color)
	if not ok then
		warn("[GemModels] " .. id .. ": " .. tostring(err))
		for _, d in ipairs(root:GetChildren()) do
			if d.Name == "GemPiece" then d:Destroy() end
		end
		return false
	end
	root.Transparency = 1
	local core = root:FindFirstChild("GemCore")
	if core then core:Destroy() end
	return true
end

-- Non-interactive backdrop and plaza inlay. Original terrain handles movement,
-- and the spawn raycasts still see the same surface.
function GemModels.Landscape(world)
	local group=Instance.new("Folder")
	group.Name="IslandScenery"
	local function tile(name,cf,size,color,material,shape)
		local p=Instance.new(shape=="peak" and "CornerWedgePart" or "Part")
		if shape=="disc" then p.Shape=Enum.PartType.Cylinder end
		p.Name=name
		p.Anchored=true
		p.CanCollide=false
		p.CanTouch=false
		p.CanQuery=false
		p.CastShadow=false
		p.Size=size
		p.CFrame=cf
		p.Material=material or M.SmoothPlastic
		p.Color=color
		p.Parent=group
	end
	local function disc(name,r,y,color,mat,height)
		local h=height or .05
		tile(name,CF(0,y-h/2,0)*ANG(0,0,DEG(90)),V(h,r*2,r*2),color,mat,"disc")
	end
	local function peak(cf,w,h,color,material,name)
		for _,q in ipairs(QUADS) do
			tile(name or "Peak",cf*CF(q[1]*w/4,h/2,q[2]*w/4)*ANG(0,DEG(q[3]),0),V(w/2,h,w/2),color,material,"peak")
		end
	end
	-- Overlapping ridges break up the skyline. Only Christmas covers the summits.
	disc("Sea",1020,-16,rgb(42,136,188),M.SmoothPlastic,2)
	disc("Lagoon",343,-15.7,rgb(47,183,199))
	disc("Shallows",279,-15.45,rgb(106,220,218))
	disc("Cliff",249,-3.9,rgb(85,104,135),M.Slate,14)
	local rng=Random.new(20261226)
	for i=0,17 do
		local az=ANG(0,DEG(20*i+5),0)
		local cliff=az*CF(0,-11,-246)*ANG(0,.05,.024)
		tile("Shore",cliff,V(86,12,16),rgb(102,127,148),M.Rock)
		local mountain=az*CF(0,-20,-rng:NextInteger(408,570))*ANG(0,rng:NextNumber(),0)
		local w,h=rng:NextInteger(122,224),rng:NextInteger(70,154)
		peak(mountain,w,h,i%2==0 and rgb(61,131,112) or rgb(56,112,108),M.Grass)
		peak(mountain*CF(w*.29,0,w*.15)*ANG(0,.52,0),w*.82,h*.63,rgb(72,141,111),M.Grass)
		peak(mountain*CF(0,h*.68,0),w*.335,h*.335,rgb(99,114,128),M.Slate,"Summit")
	end
	local gold=rgb(255,215,119)
	local slate=rgb(52,68,101)
	disc("Plaza rim",22,.43,slate,M.Slate)
	disc("Brass",21.45,.46,gold,M.Metal)
	disc("Paving",21.1,.49,rgb(156,180,201),M.Cobblestone)
	disc("Medallion",10.4,.52,slate,M.Slate)
	disc("Gold edge",9.8,.55,gold,M.Metal)
	disc("Inlay",9.45,.58,rgb(33,60,92))
	local hues={rgb(72,235,216),rgb(101,176,255),rgb(175,133,255),rgb(255,123,167),rgb(255,185,69),rgb(91,225,136)}
	for i=0,5 do
		local az=ANG(0,DEG(i*60+30),0)
		local color=hues[i+1]
		for _,r in ipairs({13,16,19}) do
			local w=r==16 and 2.45 or 1.15
			local cf=az*CF(0,.524,-r)*ANG(0,DEG(45),0)
			tile("Path inlay",cf,V(w,.06,w),slate)
			tile("Gemstone",cf*CF(0,.045,0),V(w*.72,.05,w*.72),color)
		end
		tile("Petal",az*CF(0,.61,-5.7)*ANG(0,DEG(45),0),V(4.5,.04,4.5),color)
		-- The Collector sets up at radius 175 in any of these six gaps.
		local base=ANG(0,DEG(i*60),0)*CF(0,0,-191)
		for j=-1,1 do
			local h=j==0 and 11 or 6
			local cf=base*CF(j*3,-1,math.abs(j)*1.6)*ANG(0,.4,-j*.42)
			tile("Quartz",cf*CF(0,h/2,0),V(3.2,h,3.2),color,M.Ice)
			peak(cf*CF(0,h,0),3.2,3.9,color:Lerp(WHITE,.28),M.SmoothPlastic)
		end
	end
	disc("Hub",3.9,.65,gold,M.Metal)
	disc("Core",3.55,.68,slate)
	tile("Diamond",CF(0,.72,0)*ANG(0,DEG(45),0),V(4.2,.06,4.2),rgb(126,251,242))
	group.Parent=world
	return group
end

function GemModels.WinterPeaks(world,active)
	local scenery=world:FindFirstChild("IslandScenery")
	if not scenery then return end
	for _,p in ipairs(scenery:GetChildren()) do
		if p.Name=="Summit" then
			p.Color=active and rgb(224,243,255) or rgb(99,114,128)
			p.Material=active and M.Snow or M.Slate
		end
	end
end

-- Lightweight anchored scenery. Only the elf's prompt anchor is interactive.
function GemModels.ChristmasScene(folder)
	local red,green,gold=rgb(217,28,57),rgb(18,144,91),rgb(255,204,67)

	local function part(name,cf,size,color,material,shape)
		local p=Instance.new("Part")
		p.Name=name
		p.Anchored=true
		p.CanCollide=false
		p.CanTouch=false
		p.CanQuery=false
		p.CastShadow=false
		p.CFrame=cf
		p.Size=size
		p.Material=material or M.SmoothPlastic
		p.Color=color
		if shape then p.Shape=shape end
		p.Parent=folder
		return p
	end
	local function present(cf,s,color)
		local center=cf*CF(0,s*.5,0)
		part("Present",center,V(s,s,s),color)
		part("Lid",center*CF(0,s*.4,0),V(s*1.05,s*.2,s*1.05),color:Lerp(WHITE,.16))
		for i=0,1 do
			part("Ribbon",center*ANG(0,i*math.pi/2,0),V(.16,1.03,1.07)*s,gold,M.Metal)
		end
	end
	local function cane(cf)
		-- Cylinders meet at rounded joints so the stripe faces never overlap.
		local function stick(a,b,color)
			local d=b-a
			local angle=math.atan2(d.Y,d.X)
			part("Peppermint",cf*CF((a+b)*.5)*ANG(0,0,angle),V(d.Magnitude,1.1,1.1),color,M.SmoothPlastic,Enum.PartType.Cylinder)
		end
		local last=V(0,0,0)
		for i=1,8 do
			local tip=V(0,i*1.1,0)
			stick(last,tip,i%2==1 and red or WHITE)
			last=tip
		end
		for i=1,9 do
			local a=math.min(i,8)*math.pi/8
			local tip=V(1.75-1.75*math.cos(a),8.8+1.75*math.sin(a)-(i==9 and 1.15 or 0),0)
			local color=i%2==1 and red or WHITE
			stick(last,tip,color)
			part("Candy arch",cf*CF(tip),V(1.1,1.1,1.1),color,M.SmoothPlastic,Enum.PartType.Ball)
			last=tip
		end
	end
	local function tree(cf)
		part("Trunk",cf*CF(0,1,0),V(1.4,2,1.4),rgb(113,64,43),M.Wood)
		for i=0,3 do
			local w=7.6-1.55*i
			local base=cf*CF(0,2.4+i*2,0)*ANG(0,i*.44,0)
			part("Fir",base,V(w,2.5,w),i%2==0 and rgb(12,101,72) or green)
			part("Snow",base*CF(0,1.25,0),V(w+.12,.35,w+.12),WHITE,M.Snow)
			for j=0,3 do
				part("Bauble",base*ANG(0,j*math.pi/2,0)*CF(w*.25,0,-w*.5),V(.66,.66,.66),
					({red,gold,rgb(92,181,255),WHITE})[(j+i)%4+1],M.Neon,Enum.PartType.Ball)
			end
		end
		for i=0,1 do part("Star",cf*CF(0,10.5,0)*ANG(0,0,DEG(45*i)),V(1.6,1.6,.32),gold,M.Neon) end
	end
	-- Local -Z already points between two paths. Repeat at 60-degree intervals.
	for i=0,5 do
		local cf=ANG(0,DEG(i*60),0)*CF(0,0,-54)
		cane(cf)
		present(cf*CF(-2.2,0,0)*ANG(0,.3,0),2.6,i%2==0 and green or red)
		present(cf*CF(.5,0,1.6),1.75,rgb(57,115,214))
		tree(cf*CF(0,0,-38))
	end
	-- Face spawn from the plaza, just in front of Codes.
	local base=CF(0,.5,16)
	present(base*CF(-3.2,0,0)*ANG(0,.28,0),2.3,red)
	present(base*CF(3,0,.2)*ANG(0,-.38,0),1.9,green)
	-- Keep the prompt usable while Roblox resolves the outfit.
	local anchor=part("HollyPrompt",base*CF(0,2.8,0),V(1,1,1),green)
	anchor.Transparency=1
	task.spawn(function()
		local desc=Instance.new("HumanoidDescription")
		desc.HatAccessory="332744533,19704809" -- Super Happy Elf Hat and Elf Ears
		desc.Shirt=15514541848
		desc.Pants=7903408920
		for _,limb in ipairs({"Head","Torso","LeftArm","RightArm","LeftLeg","RightLeg"}) do
			desc[limb.."Color"]=rgb(255,204,153)
		end
		local ok,npc
		for attempt=1,3 do
			ok,npc=pcall(function()
				return game:GetService("Players"):CreateHumanoidModelFromDescriptionAsync(desc,Enum.HumanoidRigType.R15)
			end)
			if ok or not anchor.Parent then break end
			task.wait(attempt*2)
		end
		desc:Destroy()
		if not ok then warn("Holly outfit unavailable",npc) return end
		if not anchor.Parent then npc:Destroy() return end
		npc.Name="Holly"
		local root=npc.HumanoidRootPart
		local hum=npc.Humanoid
		hum.DisplayDistanceType=Enum.HumanoidDisplayDistanceType.None
		hum.AutoRotate=false
		root.Anchored=true
		for _,p in ipairs(npc:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide=false p.CanTouch=false p.CanQuery=false end
		end
		npc:PivotTo(base*CF(0,hum.HipHeight+root.Size.Y/2+.1,0))
		npc.Parent=folder
	end)
	return anchor
end
return GemModels
