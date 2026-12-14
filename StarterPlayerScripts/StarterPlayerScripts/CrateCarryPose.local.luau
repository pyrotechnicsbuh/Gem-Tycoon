-- Each viewer poses nearby carriers on top of their own avatar's locomotion tracks.
local Players=game:GetService("Players")
local Run=game:GetService("RunService")
local active={}
local angles=CFrame.Angles

local function bind(character,crate,weld)
	local torso=weld.Part0
	local head=character:FindFirstChild("Head")
	if not torso or not head or not torso:IsDescendantOf(character) then return end
	local r6=torso.Name=="Torso"
	if not r6 and torso.Name~="UpperTorso" then return end
	local arms={}
	local function link(part,name)
		local j=part:FindFirstChild(name) or torso:FindFirstChild(name)
		if not j then return end
		if j:IsA("AnimationConstraint") and j.Attachment0 and j.Attachment1 then
			return {joint=j,a=j.Attachment0.CFrame,b=j.Attachment1.CFrame}
		elseif j:IsA("Motor6D") then
			return {joint=j,a=j.C0,b=j.C1}
		end
	end
	for _,side in ipairs({"Left","Right"}) do
		local upper=character:FindFirstChild(side..(r6 and " Arm" or "UpperArm"))
		local lower=character:FindFirstChild(side.."LowerArm")
		local hand=r6 and upper or character:FindFirstChild(side.."Hand")
		if not upper or not hand then return end
		local shoulder=link(upper,side..(r6 and " Shoulder" or "Shoulder"))
		local arm={sign=side=="Right" and 1 or -1,hand=hand,shoulder}
		if not shoulder then return end
		if not r6 then
			arm[2]=lower and link(lower,side.."Elbow")
			arm[3]=link(hand,side.."Wrist")
			if not arm[2] or not arm[3] then return end
		end
		table.insert(arms,arm)
	end
	return {arms=arms,torso=torso,head=head,crate=crate,weld=weld,base=weld.C0,phase=0,alpha=0,r6=r6}
end

local function restore(s)
	for _,arm in ipairs(s.arms) do
		for _,j in ipairs(arm) do
			if j.original and j.joint.Parent then j.joint.Transform=j.original end
			j.original=nil
		end
	end
end
Run.PreAnimation:Connect(function()
	for _,s in pairs(active) do restore(s) end
end)

local function pose(s,dt)
	local velocity=s.torso.AssemblyLinearVelocity
	local speed=Vector3.new(velocity.X,0,velocity.Z).Magnitude
	local moving=math.clamp(speed/12,0,1)
	s.phase+=dt*(2.5+moving*8)
	local pulse=math.sin(s.phase)
	local bend=.54+.055*pulse+.075*moving
	local floorHeight=s.torso.Size.Y*.5+s.head.Size.Y+.08
	local height=floorHeight
	for _,arm in ipairs(s.arms) do
		local side=arm.sign
		local frame=CFrame.identity
		for i,j in ipairs(arm) do
			local broad=math.clamp((s.torso.Size.X-2.05)*.4,0,.52)
			local tilt=i==1 and (s.r6 and .07+broad or -.22+broad*.48) or i==2 and bend+broad*.65 or .02
			local pitch=math.pi-(i==1 and .18 or -.08)-moving*.08
			local rot=angles(0,0,side*tilt)*angles(pitch,0,0)
			local pivot=frame*j.a
			local target=CFrame.new(pivot.Position)*rot
			j.goal=pivot:ToObjectSpace(target)*j.b.Rotation
			frame=target*CFrame.new(-j.b.Position)
		end
		arm.contact=(frame*Vector3.new(0,-arm.hand.Size.Y/2,0)).Y
		height=math.max(height,arm.contact)
	end
	for _,arm in ipairs(s.arms) do
		local shoulder=arm[1]
		local rise=math.clamp(height-arm.contact,0,.32*s.torso.Size.Y)
		shoulder.goal=shoulder.goal+shoulder.a:VectorToObjectSpace(Vector3.yAxis*rise)
		for _,j in ipairs(arm) do
			j.original=j.joint.Transform
			j.joint.Transform=j.original:Lerp(j.goal,s.alpha)
		end
	end
	local target=CFrame.new(0,height+s.crate.Size.Y*.5-.035,-.08-moving*.09)
	if s.weld.Parent then s.weld.C0=s.base:Lerp(target,s.alpha) end
end

Run.PreSimulation:Connect(function(dt)
	for _,p in ipairs(Players:GetPlayers()) do
		local char=p.Character
		local box=char and p:GetAttribute("CrateCarryMode") and char:FindFirstChild("Crate")
		local weld=box and box:FindFirstChild("CarryWeld")
		local s=active[p]
		if s and (not char or not s.torso:IsDescendantOf(char) or not s.head.Parent
			or not s.arms[1].hand.Parent or not s.arms[2].hand.Parent or (weld and weld~=s.weld)) then
			restore(s) active[p]=nil s=nil
		end
		if weld and not s then s=bind(char,box,weld) active[p]=s end
		if s then
			s.alpha=math.clamp(s.alpha+(weld and 5 or -7)*dt,0,1)
			if s.alpha==0 then restore(s) active[p]=nil
			else pose(s,dt) end
		end
	end
end)
Players.PlayerRemoving:Connect(function(p)
	if active[p] then restore(active[p]) active[p]=nil end
end)