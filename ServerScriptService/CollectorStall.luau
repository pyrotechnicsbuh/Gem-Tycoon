-- The Collector. The local front of the wagon points toward -Z.
local Stall={}
local C,A,V,H=CFrame.new,CFrame.Angles,Vector3.new,Color3.fromHex
local M=Enum.Material
local black,trim,wood,edge,plum,gold,light,ink="171722","353340","342831","59433D","392443","B68A49","C093FF","0C0D16"
function Stall.build(parent,origin)
	local model=Instance.new("Model")
	model.Name="TheCollector"
	local function part(name,cf,x,y,z,color,mat,solid)
		local p=Instance.new("Part")
		p.Name=name p.Anchored=true p.CanCollide=solid or false p.CanTouch=false p.CanQuery=solid or false
		p.Material=mat or M.SmoothPlastic p.Color=H(color) p.Size=V(x,y,z) p.CFrame=origin*cf p.Parent=model
		p.TopSurface=Enum.SurfaceType.Smooth p.BottomSurface=Enum.SurfaceType.Smooth
		return p
	end
	local function box(cf,x,y,z,color,mat) return part("Detail",cf,x,y,z,color,mat) end
	local function disc(cf,d,t,color,mat)
		local p=box(cf,t,d,d,color,mat)
		p.Shape=Enum.PartType.Cylinder return p
	end
	local function jewel(cf,d,col)
		box(cf*A(0,0,.7854),d,d,d*.48,gold,M.Metal)
		box(cf*C(0,0,-.045)*A(0,0,.7854),d*.69,d*.69,d*.58,col or light,M.Neon)
	end
	local function text(p,str,col)
		local gui=Instance.new("SurfaceGui")
		gui.Face=Enum.NormalId.Front gui.LightInfluence=0 gui.CanvasSize=Vector2.new(900,100)
		gui.Parent=p
		local t=Instance.new("TextLabel")
		t.BackgroundTransparency=1 t.Size=UDim2.fromScale(1,1) t.Font=Enum.Font.GothamBlack
		t.TextScaled=true t.TextColor3=H(col) t.Text=str t.Parent=gui
		return t
	end
	part("Wagon",C(0,.82,0),14,1.52,6,wood,M.WoodPlanks,true)
	part("Counter",C(0,2.1,-2.14),14.2,2.1,1.9,wood,M.Wood,true)
	box(C(0,3.19,-2.14),14.7,.24,2.18,edge,M.Wood)
	box(C(0,3.06,-3.22),14.66,.08,.08,gold,M.Metal)
	box(C(0,1.34,-3.14),14.25,.17,.22,black)
	box(C(0,2.18,-3.14),5.7,1.61,.12,plum,M.Fabric)
	for _,s in ipairs({-1,1}) do
		box(C(s*2.7,2.14,-3.22),.09,1.53,.06,gold)
		for j=0,2 do jewel(C(s*(.87+j*.47),2.22,-3.26),.23-j*.042,j==0 and light or "967448") end
		for _,z in ipairs({-2.37,2.37}) do
			part("Post",C(s*6.53,4.52,z),.38,7.88,.38,black,M.Wood,true)
			for _,y in ipairs({3.6,6.51,7.92}) do box(C(s*6.53,y,z),.47,.19,.47,gold,M.Metal) end
		end
		local hub=C(5.15*s,1.28,-3.32)*A(0,math.pi/2,0)
		disc(hub,2.56,.4,black,M.Wood)
		disc(hub*C(.22,0,0),2.15,.09,edge,M.Wood)
		for i=1,4 do box(hub*C(.29,0,0)*A(i*.7854,0,0),.1,1.98,.14,wood,M.Wood) end
		disc(hub*C(.35,0,0),.63,.19,gold,M.Metal)
		disc(hub*C(.48,0,0),.37,.12,black)
		local l=C(6.53*s,5.55,-3.15)
		box(l*C(0,1,0),.09,1.25,.09,gold)
		box(l,.57,1.08,.57,"D7B5FF",M.Neon)
		for _,a in ipairs({-1,1}) do
			box(l*C(0,.58*a,0),.87,.15,.87,black)
			box(l*C(0,.7*a,0),.56,.12,.56,gold,M.Metal)
			for _,b in ipairs({-1,1}) do box(l*C(.29*a,0,.29*b),.07,1.13,.07,black) end
		end
		local lamp=Instance.new("PointLight",box(l,.05,.05,.05,light))
		lamp.Color=H(light) lamp.Range=7 lamp.Brightness=1.2
	end
	jewel(C(0,2.18,-3.27),.82)
	box(C(0,4.76,2.68),13.3,6.5,.18,black,M.WoodPlanks)
	for _,s in ipairs({-1,1}) do
		for _,y in ipairs({3.35,5.18,7.05}) do
			box(C(s*4.32,y,2),4.6,.18,1.3,edge,M.Wood)
			for j=0,3 do
				local d=C(s*(2.62+j*1.07),y+.51,1.84)
				box(d,.55,.8,.54,({"47365A","21404A","583440","312D3B"})[(j+(y>4 and 1 or 0))%4+1],M.Glass)
				box(d*C(0,.48,0),.32,.22,.32,gold)
				box(d*C(0,0,-.28),.3,.28,.03,"C7A572")
			end
		end
	end
	for i=-5,5 do
		local x=i*1.38
		local cloth=i%2==0 and "201F2D" or "312639"
		for _,s in ipairs({-1,1}) do
			part("Roof",C(x,8.97,s*1.99)*A(s*.34,0,0),1.39,.24,4.27,cloth,M.Fabric,true) -- solid: players can stand on the roof
		end
		local h=i%2==0 and .75 or .58
		box(C(x,8.27-h/2,-3.98),1.38,h,.16,cloth,M.Fabric)
		box(C(x,8.27-h,-3.98),1.38,.068,.17,gold)
	end
	part("RoofRidge",C(0,9.79,0),15.65,.18,.21,gold,M.Metal,true)
	box(C(0,8.32,-4.06),15.47,.14,.16,edge,M.Wood)
	for _,s in ipairs({-1,1}) do
		box(C(0,8.72+s*.79,-4.22),9.2,.09,.19,gold,M.Metal)
		jewel(C(s*4.63,8.72,-4.29),.72)
	end
	box(C(0,8.72,-4.16),9.44,1.56,.18,ink)
	text(box(C(0,8.73,-4.275),8.06,.96,.04,ink),"THE COLLECTOR","EFD198")
	local timeLabel=text(box(C(0,7.53,-4.19),5.66,.65,.14,black),"DEPARTS IN  12:45","E2C9FF")
	local npc=game.ServerStorage:WaitForChild("CollectorOutfit"):Clone()
	npc.Name="The Collector"
	npc:PivotTo(origin*C(0,4.22,-.43))
	npc.Parent=model
	for j=1,3 do
		local x=2.61+j*.76
		box(C(x,3.75,-2.34),.6,.8,.61,({"65D4A3","6CC6FF","C075FF"})[j],M.Glass)
		box(C(x,4.23,-2.34),.31,.27,.31,gold)
		jewel(C(x,3.76,-2.68),.22)
		for k=1,j+1 do disc(C(-2.2-j*.27,3.31+k*.096,-2.81)*A(0,0,math.pi/2),.4,.09,gold,M.Metal) end
	end
	local chest=part("Showcase",C(-4.42,4.24,-2.2)*A(0,.32,0),1.89,1.89,1.89,light)
	require(game.ServerScriptService.GemModels).ApplyCrate(chest,{Name="Collector’s Cache"})
	local target=part("Browse",C(0,3.38,-3.75),.2,.2,.2,black)
	target.Transparency=1
	model.Parent=parent
	return model,target,timeLabel
end
return Stall