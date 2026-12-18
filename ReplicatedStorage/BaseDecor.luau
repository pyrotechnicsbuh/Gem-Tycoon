-- Shared geometry for the base shop previews and the server's plots.
local Decor = {}
local CF, V, M, hex = CFrame.new, Vector3.new, Enum.Material, Color3.fromHex
local function turn(degrees)
	return CFrame.Angles(0,0,math.rad(degrees))
end
local function part(parent,name,cf,size,mat,color)
	local p=Instance.new("Part")
	p.Name=name
	p.Anchored=true
	p.CanCollide=false
	p.CanTouch=false
	p.CanQuery=false
	p.CastShadow=false
	p.Size=size
	p.CFrame=cf
	p.Material=mat
	p.Color=color
	p.Parent=parent
	return p
end

Decor.Events={
	BloodMoonEndsAt="Lamp_Skull", SnowstormEndsAt="Lamp_Frost",
	HighNoonEndsAt="Lamp_Sun", RainEndsAt="Lamp_Storm", GraveyardEndsAt="Lamp_Ghost",
}
function Decor.resolve(id)
	if id=="Lamp_Auto" then
		for attr,shape in pairs(Decor.Events) do
			if workspace:GetAttribute(attr) then return shape end
		end
	end
	return id
end

function Decor.head(parent,cf,id,color,tints)
	local metal,ink=hex("303249"),hex("171326")
	local function block(name,at,size,mat,fixed)
		local p=part(parent,name,cf*at,size,mat or M.Neon,fixed or color)
		if not fixed then table.insert(tints,p) end
		return p
	end
	local function trim(at,size)
		return block("Frame",at,size,M.Metal,metal)
	end
	local function face(at,size)
		return block("Inset",at,size,M.SmoothPlastic,ink)
	end
	if id=="Lamp_Auto" then
		block("Lamp",CF(),V(1.4,1.4,1.4))
		return
	end
	trim(CF(0,-.98,0),V(1.26,.24,1.26))
	if id=="Lamp_Orbit" then
		local center=CF(0,.35,0)
		trim(CF(0,-.6,0),V(.3,.72,.3))
		block("Planet",center,V(1.65,1.65,1.65)).Shape=Enum.PartType.Ball
		local axis=center*turn(65)
		block("Ring",axis,V(.12,2.85,2.85),M.Metal,hex("F3B857")).Shape=Enum.PartType.Cylinder
		block("Moon",axis*CF(0,1.49,0),V(.46,.46,.46),M.SmoothPlastic,hex("FFF6D6")).Shape=Enum.PartType.Ball
	elseif id=="Lamp_Candy" then
		for i=0,6 do
			block("Peppermint",CF(0,-.7+i*.36,0),V(.5,.37,.5),M.SmoothPlastic,i%2==0 and hex("E72B43") or hex("FFFBEC"))
		end
		for i=1,6 do
			local a=i*math.pi/6
			block("Hook",CF(.62-.62*math.cos(a),1.46+.62*math.sin(a),0)*CFrame.Angles(0,0,-a),V(.5,.47,.5),M.SmoothPlastic,i%2==0 and hex("E72B43") or hex("FFFBEC"))
		end
		block("Light",CF(1.24,.92,0),V(.78,.78,.78)).Shape=Enum.PartType.Ball
	elseif id=="Lamp_Skull" then
		block("Glass skull",CF(0,.44,0),V(2.65,2.1,1.96),M.Glass).Transparency=.27
		block("Glow",CF(0,.44,0),V(2.36,1.86,1.7))
		block("Crown",CF(0,1.5,0),V(1.95,.32,1.5),M.Glass)
		for _,s in ipairs({-1,1}) do
			face(CF(s*.66,.45,0)*turn(12*s),V(.68,.68,2.02))
		end
		face(CF(0,-.14,0)*turn(45),V(.32,.32,2.03))
		for i=-1,1 do block("Tooth",CF(i*.53,-.78,0),V(.44,.55,1.56),M.SmoothPlastic) end
	elseif id=="Lamp_Ghost" then
		block("Spirit",CF(0,.32,0),V(2.34,2,1.8))
		block("Dome",CF(0,1.22,0),V(1.64,.65,1.35))
		for _,s in ipairs({-1,1}) do
			face(CF(.52*s,.58,0),V(.3,.65,1.87))
			block("Wisp",CF(s*.91,-.76,0)*turn(s*18),V(.54,.65,1.24))
		end
		face(CF(0,.01,0),V(.32,.38,1.88))
	elseif id=="Lamp_Frost" then
		for i=-1,1 do
			local base=CF(0,-.78,0)*turn(i*31)
			local h=i==0 and 2.45 or 1.53
			block("Shard",base*CF(0,h/2,0),V(.65,h,.75),M.Ice)
			block("Tip",base*CF(0,h,0)*turn(45),V(.46,.46,.74))
		end
	elseif id=="Lamp_Sun" then
		block("Sun",CF(0,.46,0),V(1.88,1.88,1.88)).Shape=Enum.PartType.Ball
		for i=1,8 do
			block("Ray",CF(0,.46,0)*turn(i*45)*CF(0,1.32,0),V(.21,.56,.27))
		end
	elseif id=="Lamp_Collector" then
		local gold=hex("D8AD62")
		block("Veiled light",CF(0,.39,0)*turn(45),V(1.19,1.19,.91))
		for _,s in ipairs({-1,1}) do
			trim(CF(0,.39+s*.99,0),V(1.88,.21,1.28))
			block("Gold",CF(0,.39+s*1.14,0),V(1.47,.12,1.08),M.Metal,gold)
			for _,t in ipairs({-1,1}) do
				block("Filigree",CF(s*.56,.39+t*.56,0)*turn(-s*t*45),V(1.65,.105,.28),M.Metal,gold)
			end
		end
		trim(CF(0,1.7,0),V(.85,.31,.81))
		block("Finial",CF(0,2.01,0)*turn(45),V(.36,.36,.36))
	elseif id=="Lamp_Storm" then
		for i=-1,1 do
			block("Cloud",CF(i*.78,1.06-math.abs(i)*.27,0),V(1.44,1.44,1.44),M.SmoothPlastic,hex("69728C")).Shape=Enum.PartType.Ball
		end
		for _,s in ipairs({-1,1}) do block("Bolt",CF(-s*.14,s*.33,0)*turn(-32),V(.42,1.15,.42)) end
		block("Flash",CF(),V(1.06,.31,.43))
	else
		block("Light",CF(0,.22,0),V(1.48,1.98,1.48))
		for _,s in ipairs({-1,1}) do
			trim(CF(0,.22+s*1.04,0),V(2,.19,2))
			for _,t in ipairs({-1,1}) do trim(CF(s*.78,.22,t*.78),V(.13,2,.13)) end
		end
		trim(CF(0,1.48,0),V(1.28,.26,1.28))
		block("Finial",CF(0,1.78,0)*turn(45),V(.38,.38,.38))
	end
end

function Decor.path(parent,cf,length,id)
	local function tile(x,z,w,d,mat,tint,angle)
		part(parent,"Inlay",cf*CF(x,.18,z)*CFrame.Angles(0,math.rad(angle or 0),0),V(w,.06,d),mat,hex(tint))
	end
	local function repeatAlong(spacing,draw)
		local count=math.max(1,math.floor(length/spacing))
		local step=length/count
		for i=1,count do draw((i-.5)*step-length/2,step,i) end
	end
	if id=="Path_Comet" then
		for _,s in ipairs({-1,1}) do
			tile(4.55*s,0,.14,length,M.Metal,"DFAEFF")
		end
		repeatAlong(10,function(z,d,i)
			local s=i%2==0 and 1 or -1
			local x=s*2.35
			tile(x,z-1.6,1.32,1.32,M.Neon,i%2==0 and "74EDFF" or "FFA2CA",45)
			tile(x,z+1.4,.29,3.8,M.SmoothPlastic,"A894FF")
			tile(x+s*.57,z+.78,.17,2.54,M.Metal,"E5CFFF")
			tile(x-s*.57,z+.35,.17,1.68,M.Metal,"88CBFF")
		end)
	elseif id=="Path_Collector" then
		for _,s in ipairs({-1,1}) do
			tile(4.62*s,0,.68,length,M.Marble,"17141E")
			tile(4.09*s,0,.13,length,M.Metal,"DAB473")
			tile(3.76*s,0,.06,length,M.Metal,"B78C49")
		end
		repeatAlong(8,function(z)
			tile(0,z,2.9,2.9,M.Metal,"B98E54",45)
			part(parent,"Onyx",cf*CF(0,.224,z)*CFrame.Angles(0,.785,0),V(2.55,.04,2.55),M.Marble,hex("1D1825"))
			part(parent,"Inlay",cf*CF(0,.26,z)*CFrame.Angles(0,.785,0),V(.86,.04,.86),M.Neon,hex("A877EB"))
		end)
	elseif id=="Path_Garden" then
		repeatAlong(4,function(z,d,i)
			local split=i%2==0 and 1.15 or -1.15
			tile(-2.2+split/2,z,4.2+split,d-.26,M.Slate,"ABA9A2")
			tile(2.2+split/2,z,4.2-split,d-.26,M.Limestone,"D4C9AD")
		end)
	elseif id=="Path_Regal" then
		for _,s in ipairs({-1,1}) do
			tile(s*4.55,0,.9,length,M.Granite,"201F36")
			tile(s*3.93,0,.23,length,M.Metal,"F5BA53")
		end
		repeatAlong(7,function(z)
			tile(0,z,2.5,2.5,M.Granite,"292840",45)
			part(parent,"Gold",cf*CF(0,.222,z)*CFrame.Angles(0,math.pi/4,0),V(1.25,.04,1.25),M.Metal,hex("F5BA53"))
		end)
	elseif id=="Path_Circuit" then
		for _,s in ipairs({-1,1}) do
			tile(s*4.64,0,.52,length,M.DiamondPlate,"616D84")
			tile(s*4.13,0,.18,length,M.Neon,"49ECFF")
			repeatAlong(5,function(z,d) tile(s*3.48,z,.45,d*.61,M.Neon,"8474FF") end)
		end
	elseif id=="Path_Timber" then
		for _,s in ipairs({-1,1}) do tile(s*4.48,0,.85,length,M.Wood,"563222") end
		repeatAlong(2.5,function(z,d,i)
			tile(0,z,7.88,d-.14,M.Wood,i%2==0 and "C48C58" or "AD7145")
		end)
	end
end

local function beacon(parent,cf,h)
	for _,s in ipairs({-1,1}) do
		part(parent,"Stripe",cf*CF(0,s*h*.21,0),V(4.06,h*.16,4.06),M.Concrete,hex("D64946"))
	end
	part(parent,"Gallery",cf*CF(0,h/2-.28,0),V(5,.56,5),M.Metal,hex("25334B"))
	for i=0,3 do
		local at=cf*CFrame.Angles(0,i*math.pi/2,0)*CF(0,h*.36,-2.05)
		part(parent,"Porthole",at,V(1.4,1.4,.12),M.Metal,hex("25334B")).Shape=Enum.PartType.Ball
		part(parent,"Window",at*CF(0,0,-.07),V(.98,.98,.12),M.Neon,hex("FFE6A5")).Shape=Enum.PartType.Ball
	end
end

local function atlas(parent,cf,length)
	for _,s in ipairs({-1,1}) do
		part(parent,"Braid",cf*CF(s*2.7,.075,0),V(.13,.04,length),M.Metal,hex("EDC473"))
	end
	local count=math.max(1,math.floor(length/8))
	for i=1,count do
		local at=cf*CF(0,.075,((i-.5)/count-.5)*length)
		for j=0,1 do
			part(parent,"Star",at*CF(0,.012*j,0)*CFrame.Angles(0,j*math.pi/4,0),V(2,.04,2),M.Metal,hex("F2CC81"))
		end
		part(parent,"Sapphire",at*CF(0,.04,0)*CFrame.Angles(0,math.pi/4,0),V(1.14,.04,1.14),M.Fabric,hex("364B99"))
	end
end

function Decor.gild(plot)
	local h=plot.Beacon and plot.Towers[1].Size.Y or 0
	if h~=plot.BeaconHeight then
		plot.BeaconHeight=h
		if plot.Beacons then plot.Beacons:Destroy() plot.Beacons=nil end
		if h>0 then
			local f=Instance.new("Folder")
			f.Name="Beacons"
			for _,t in ipairs(plot.Towers) do beacon(f,t.CFrame,h) end
			f.Parent=plot.Model
			plot.Beacons=f
		end
	end
	local height=plot.Gilded and plot.Towers[1].Size.Y or 0
	if height==plot.GoldHeight then return end
	plot.GoldHeight=height
	if plot.TrimSpire then plot.TrimSpire:Destroy() plot.TrimSpire=nil end
	if height==0 then return end
	local f=Instance.new("Folder")
	f.Name="SpireDetails"
	for _,tower in ipairs(plot.Towers) do
		local cf=tower.CFrame
		for _,s in ipairs({-1,1}) do
			part(f,"Gold band",cf*CF(0,s*(height/2-.45),0),V(4.36,.44,4.36),M.Metal,hex("C99847"))
			part(f,"Eave",cf*CF(0,s*(height/2-1),0),V(4.55,.54,4.55),M.Basalt,hex("201927"))
			for _,t in ipairs({-1,1}) do
				part(f,"Edge",cf*CF(1.98*s,0,1.98*t),V(.16,height,.16),M.Metal,hex("C99847"))
			end
		end
		for i=1,4 do
			local face=cf*CFrame.Angles(0,i*math.pi/2,0)*CF(0,height/2-3.1,-2.05)*turn(45)
			part(f,"Crest",face,V(1.86,1.86,.13),M.Metal,hex("C99847"))
			part(f,"Onyx",face*CF(0,0,-.09),V(1.55,1.55,.12),M.Basalt,hex("201927"))
			part(f,"Jewel",face*CF(0,0,-.17),V(.86,.86,.12),M.Neon,hex("AC75FF"))
		end
	end
	f.Parent=plot.Model
	plot.TrimSpire=f
end
function Decor.apply(plot,style,tag)
	plot.Beacon=style.TowerStyle.Id=="Tower_Beacon"
	plot.Gilded=style.TowerStyle.Id=="Tower_Collector"
	Decor.gild(plot)
	if style.CarpetColor.Id=="Carpet_Stars" then
		if not plot.Atlas then
			plot.Atlas=Instance.new("Folder")
			plot.Atlas.Name="StarAtlas"
			atlas(plot.Atlas,plot.Carpet.CFrame,plot.Carpet.Size.Z)
			plot.Atlas.Parent=plot.Model
		end
	elseif plot.Atlas then
		plot.Atlas:Destroy()
		plot.Atlas=nil
	end
	local finish=style.FloorMaterial
	local function paint(p)
		if p then
			p.Material=M[finish.Material]
			p.Color=finish.Color
		end
	end
	paint(plot.Floor)
	for _,level in pairs(plot.Floors or {}) do
		paint(level.Deck)
		paint(level.Hatch)
		for _,p in ipairs(level.DeckExtras or {}) do paint(p) end
	end
	local path=plot.PathPart
	if not path then return end
	local road=style.PathStyle
	if plot.RoadId~=road.Id then
		if plot.Inlays then plot.Inlays:Destroy() end
		path.Color=road.Color
		path.Material=M[road.Material]
		local folder=Instance.new("Folder")
		folder.Name="PathDetails"
		Decor.path(folder,path.CFrame,path.Size.Z,road.Id)
		folder.Parent=path.Parent
		plot.Inlays=folder
		plot.RoadId=road.Id
	end
	local id=Decor.resolve(style.LampStyle.Id)
	local light=style.LanternColor
	if plot.HeadId~=id then
		if plot.Heads then plot.Heads:Destroy() end
		local folder=Instance.new("Folder")
		folder.Name="PathLights"
		plot.Tints={}
		plot.Secondary={}
		for i,frame in ipairs(plot.PathLamps) do
			local start=#plot.Tints+1
			Decor.head(folder,frame*CF(0,id=="Lamp_Auto" and .5 or .98,0),id,light.Color,plot.Tints)
			if i%2==0 then
				for j=start,#plot.Tints do plot.Secondary[j]=true end
			end
		end
		-- Lamp heads on real paths are solid, so players can stand on them (previews stay non-solid)
		for _,p in ipairs(folder:GetDescendants()) do
			if p:IsA("BasePart") then p.CanCollide=true p.CanQuery=true end
		end
		folder.Parent=path.Parent
		plot.Heads=folder
		plot.HeadId=id
	end
	for i,p in ipairs(plot.Tints) do
		p.Color=(plot.Secondary[i] and light.Accent) or light.Color
		tag(p,plot.Owner~=nil and light.Animated=="Rainbow")
	end
end

function Decor.preview(swatch,item,color)
	local viewport=Instance.new("ViewportFrame")
	if item.Event then
		viewport.Position=UDim2.fromScale(.5,0)
		viewport.Size=UDim2.fromScale(.5,1)
	else
		viewport.Size=UDim2.fromScale(1,1)
	end
	viewport.BackgroundTransparency=1
	viewport.Ambient=hex("CCCCDE")
	viewport.LightColor=hex("FFF8E3")
	viewport.LightDirection=V(-.5,-1,.6)
	local camera=Instance.new("Camera")
	camera.FieldOfView=32
	camera.Parent=viewport
	viewport.CurrentCamera=camera
	if item.Slot=="LampStyle" then
		Decor.head(viewport,CF(),Decor.resolve(item.Id),color,{})
		camera.CFrame=CFrame.lookAt(V(2.6,1.8,-7),V(0,.35,0))
	elseif item.Id=="Tower_Beacon" then
		part(viewport,"Tower",CF(),V(4,15,4),M.Concrete,hex(item.Color))
		beacon(viewport,CF(),15)
		part(viewport,"Lamp",CF(0,8.5,0),V(2,2,2),M.Neon,color)
		camera.CFrame=CFrame.lookAt(V(14,9,-30),V(0,1,0))
	elseif item.Id=="Carpet_Stars" then
		part(viewport,"Runner",CF(),V(6,.1,17),M.Fabric,hex(item.Color))
		atlas(viewport,CF(),17)
		camera.CFrame=CFrame.lookAt(V(19,22,-9),V())
	else
		part(viewport,"Sample",CF(),V(10,.3,13),M[item.Material],Color3.fromHex(item.Color))
		Decor.path(viewport,CF(),13,item.Id)
		camera.CFrame=CFrame.lookAt(V(10,19,-16),V())
	end
	swatch.BackgroundColor3=hex("201B2B")
	viewport.Parent=swatch
end
return Decor
