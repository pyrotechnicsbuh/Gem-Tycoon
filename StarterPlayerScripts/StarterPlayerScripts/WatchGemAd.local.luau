-- Availability is client-specific. Only a Marketplace receipt grants Gems.
local gui=Instance.new("ScreenGui")
gui.Name="GemAd"
gui.ResetOnSpawn=false
gui.ScreenInsets=Enum.ScreenInsets.TopbarSafeInsets
gui.Parent=game.Players.LocalPlayer:WaitForChild("PlayerGui")
local remote=game.ReplicatedStorage:WaitForChild("WatchGemAd")
local button=Instance.new("TextButton")
button.Name="WatchAd"
button.Text="Watch Ad  •  +20 Gems"
button.Font=Enum.Font.GothamBold
button.TextSize=13
button.BackgroundColor3=Color3.fromRGB(28,27,42)
button.BackgroundTransparency=.08
button.TextColor3=Color3.fromRGB(112,229,255)
button.AnchorPoint=Vector2.new(0,.5)
button.Position=UDim2.new(0,6,.5,0)
button.Size=UDim2.fromOffset(156,32)
button.Visible=false
Instance.new("UICorner",button).CornerRadius=UDim.new(1,0)
local edge=Instance.new("UIStroke")
edge.ApplyStrokeMode=Enum.ApplyStrokeMode.Border
edge.Color=Color3.fromRGB(50,165,208)
edge.Parent=button
button.Parent=gui
local available,busy=false,false
local function render()
	button.Visible=available and not busy and gui.AbsoluteSize.X>=168 and gui.AbsoluteSize.Y>=32
end
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(render)
local function check()
	local ok,info=pcall(function()
		return game:GetService("AdService"):GetAdAvailabilityNowAsync(Enum.AdFormat.RewardedVideo)
	end)
	local status=ok and info and info.AdAvailabilityResult
	available=status==Enum.AdAvailabilityResult.IsAvailable
	render()
	if not available and not tostring(status):find("Ineligible") then task.delay(120,check) end
end
button.Activated:Connect(function()
	if busy or not available then return end
	busy=true
	available=false
	render()
	remote:FireServer()
end)
remote.OnClientEvent:Connect(function(completed)
	busy=false
	task.delay(completed and 10 or 60,check)
end)
task.delay(5,check)