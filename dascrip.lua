-- evilware by 6vi1 / vamp
-- playground v45 extras: misc lighting/fps, client unlock, real desync

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local UserSettings = UserSettings()

local repo = "https://raw.githubusercontent.com/deividcomsono/Obsidian/main/"
local Library = loadstring(game:HttpGet(repo .. "Library.lua"))()
local ThemeManager = loadstring(game:HttpGet(repo .. "addons/ThemeManager.lua"))()
local SaveManager = loadstring(game:HttpGet(repo .. "addons/SaveManager.lua"))()

local LocalPlayer = Players.LocalPlayer
local Character = LocalPlayer.Character or LocalPlayer.CharacterAdded:Wait()
local Humanoid = Character:WaitForChild("Humanoid")
local RootPart = Character:WaitForChild("HumanoidRootPart")

local Options = Library.Options
local Toggles = Library.Toggles

Library.ForceCheckbox = false
Library.ShowToggleFrameInKeybinds = true

-- State
local walkspeedLoopConnection = nil
local walkspeedPropertyConnections = {}
local silentVisionConnection = nil
local silentVisionInputConnections = {}
local silentVisionHolding = false
local silentVisionCleared = false -- idle overlap consumed; waiting for real green
local silentVisionReleased = false
local silentVisionStarted = false
local silentVisionShotAt = 0
local silentVisionIdleSize = nil
local silentVisionIdlePos = nil
local silentVisionDebugAt = 0
local SILENT_VISION_MIN_DELAY = 0.12 -- skip stored idle Bar/green overlap
local meterColorConn = nil
local roleLogoConn = nil
local activeDribbleTween = nil
local noclipConn = nil
local ovrSpoofLoopConn = nil
local l3FireConnection = nil
local desyncActive = false
local desyncGhostModel = nil
local desyncHeartbeatConnection = nil
local desyncRenderConnection = nil
local desyncFrozenCF = nil
local desyncLocalCF = nil
local desyncSleepCounter = 0
local guardSpeedHolding = false
local fpsBoostConn = nil
local unlockPersistConn = nil
local wornUnlocks = {}
local lightingSnapshot = nil

local Assets = ReplicatedStorage:FindFirstChild("Assets")
local UNLOCK_CATEGORIES = { "Shirts", "Pants", "Hats", "Facewear", "Accessories", "Hairs", "Shoes", "FacePaint", "VFX", "Banners" }

local _sethiddenprop = (typeof(sethiddenproperty) == "function" and sethiddenproperty) or nil
local _setfflag = (typeof(setfflag) == "function" and setfflag) or nil

-- Window
local Window = Library:CreateWindow({
	Title = "vampware",
	Footer = "version: 2.1 | 6vi1 / vamp",
	Icon = nil,
	NotifySide = "Right",
	ShowCustomCursor = true,
})

local Tabs = {
	Movement = Window:AddTab("Movement", "move"),
	Cheats = Window:AddTab("Cheats", "zap"),
	Unlock = Window:AddTab("Unlock", "shirt"),
	Misc = Window:AddTab("Misc", "sparkles"),
	["OVR Spoof"] = Window:AddTab("OVR Spoof", "award"),
	Credits = Window:AddTab("Credits", "heart"),
	["UI Settings"] = Window:AddTab("UI Settings", "settings"),
}

-- ============================
-- MOVEMENT TAB
-- ============================

local MovementGroup = Tabs.Movement:AddLeftGroupbox("Movement")

MovementGroup:AddToggle("WalkspeedEnabled", {
	Text = "Walkspeed",
	Default = false,
	Tooltip = "Loops and applies walkspeed every frame",
})

MovementGroup:AddSlider("Walkspeed", {
	Text = "Walkspeed",
	Default = 16,
	Min = 1,
	Max = 200,
	Rounding = 1,
	Suffix = " studs/s",
})

MovementGroup:AddDivider()

MovementGroup:AddToggle("DribbleEnabled", {
	Text = "Dribble",
	Default = false,
	Tooltip = "X=Back | Z=Left | C=Right | DPad: Left/Right/Down",
})

MovementGroup:AddSlider("DribbleDistance", {
	Text = "Dribble Distance",
	Default = 15,
	Min = 1,
	Max = 30,
	Rounding = 1,
	Suffix = " studs",
	Tooltip = "How far you tween in the dribble direction",
})

MovementGroup:AddSlider("DribbleDelay", {
	Text = "Dribble Delay",
	Default = 0.2,
	Min = 0,
	Max = 1,
	Rounding = 2,
	Suffix = "s",
	Tooltip = "Delay before movement (lets animation play first)",
})

MovementGroup:AddSlider("DribbleDuration", {
	Text = "Dribble Duration",
	Default = 0.5,
	Min = 0.35,
	Max = 1.2,
	Rounding = 2,
	Suffix = "s",
	Tooltip = "How long the movement takes (smoother = higher)",
})

MovementGroup:AddDivider()

MovementGroup:AddToggle("GuardSpeedEnabled", {
	Text = "Guard Speed",
	Default = false,
	Tooltip = "While holding F (keyboard) or L2 (controller), move at the set speed.",
})

MovementGroup:AddSlider("GuardSpeed", {
	Text = "Guard Speed",
	Default = 24,
	Min = 1,
	Max = 200,
	Rounding = 1,
	Suffix = " studs/s",
})

-- ============================
-- WALKSPEED LOGIC
-- ============================

local function applyWalkspeed(humanoid)
	if not humanoid then return end
	if guardSpeedHolding and Toggles.GuardSpeedEnabled.Value then
		humanoid.WalkSpeed = Options.GuardSpeed.Value
	elseif Toggles.WalkspeedEnabled.Value then
		humanoid.WalkSpeed = Options.Walkspeed.Value
	end
end

local function setupWalkspeedHook(char)
	for _, c in ipairs(walkspeedPropertyConnections) do c:Disconnect() end
	walkspeedPropertyConnections = {}
	local hum = char:FindFirstChild("Humanoid")
	if not hum then return end
	table.insert(walkspeedPropertyConnections, hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		if Toggles.WalkspeedEnabled.Value and hum.WalkSpeed ~= Options.Walkspeed.Value then
			hum.WalkSpeed = Options.Walkspeed.Value
		end
	end))
	applyWalkspeed(hum)
end

local function startMovementSpeedLoop()
	if walkspeedLoopConnection then walkspeedLoopConnection:Disconnect() end
	walkspeedLoopConnection = RunService.RenderStepped:Connect(function()
		if Library.Unloaded then return end
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChild("Humanoid")
		if not hum then return end
		if guardSpeedHolding and Toggles.GuardSpeedEnabled.Value then
			hum.WalkSpeed = Options.GuardSpeed.Value
		elseif Toggles.WalkspeedEnabled.Value then
			hum.WalkSpeed = Options.Walkspeed.Value
		end
	end)
end

Toggles.WalkspeedEnabled:OnChanged(function(enabled)
	for _, c in ipairs(walkspeedPropertyConnections) do c:Disconnect() end
	walkspeedPropertyConnections = {}
	if enabled then
		local char = LocalPlayer.Character
		if char then setupWalkspeedHook(char) end
		startMovementSpeedLoop()
	elseif not Toggles.GuardSpeedEnabled.Value then
		if walkspeedLoopConnection then
			walkspeedLoopConnection:Disconnect()
			walkspeedLoopConnection = nil
		end
	end
end)

Toggles.GuardSpeedEnabled:OnChanged(function(enabled)
	if not enabled then guardSpeedHolding = false end
	if enabled then
		startMovementSpeedLoop()
	elseif not Toggles.WalkspeedEnabled.Value then
		if walkspeedLoopConnection then
			walkspeedLoopConnection:Disconnect()
			walkspeedLoopConnection = nil
		end
	end
end)

Options.GuardSpeed:OnChanged(function()
	if guardSpeedHolding and Toggles.GuardSpeedEnabled.Value then
		applyWalkspeed(LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid"))
	end
end)

Options.Walkspeed:OnChanged(function()
	applyWalkspeed(LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("Humanoid"))
end)

-- Guard speed input
UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe or Library.Unloaded then return end
	if not Toggles.GuardSpeedEnabled.Value then return end
	if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonL2 then
		guardSpeedHolding = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.F or input.KeyCode == Enum.KeyCode.ButtonL2 then
		guardSpeedHolding = false
	end
end)

-- ============================
-- DRIBBLE LOGIC
-- ============================

local DRIBBLE_COMBO_WINDOW = 0.2
local lastDribbleSide = nil
local lastDribbleBackTime = nil
local lastDribbleSideTime = nil

local dribbleKeys = {
	[Enum.KeyCode.X] = Vector3.new(0, 0, 1),
	[Enum.KeyCode.Z] = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.C] = Vector3.new(1, 0, 0),
}

local dribbleGamepad = {
	[Enum.KeyCode.DPadLeft]  = Vector3.new(-1, 0, 0),
	[Enum.KeyCode.DPadRight] = Vector3.new(1, 0, 0),
	[Enum.KeyCode.DPadDown]  = Vector3.new(0, 0, 1),
}

local function getDribbleInputType(keyCode)
	if keyCode == Enum.KeyCode.X or keyCode == Enum.KeyCode.DPadDown then return "back" end
	if keyCode == Enum.KeyCode.Z or keyCode == Enum.KeyCode.DPadLeft then return "left" end
	if keyCode == Enum.KeyCode.C or keyCode == Enum.KeyCode.DPadRight then return "right" end
	return nil
end

local function doDribble(direction)
	if not Toggles.DribbleEnabled.Value then return end
	local char = LocalPlayer.Character
	if not char then return end
	local root = char:FindFirstChild("HumanoidRootPart")
	if not root then return end

	if activeDribbleTween then
		activeDribbleTween:Cancel()
		activeDribbleTween = nil
	end

	local delay    = Options.DribbleDelay.Value or 0.2
	local duration = math.max(Options.DribbleDuration.Value or 0.5, 0.1)
	local distance = Options.DribbleDistance.Value

	task.delay(delay, function()
		if Library.Unloaded then return end
		root = char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		local endCFrame = CFrame.new(root.Position + direction * distance) * (root.CFrame - root.CFrame.Position)
		activeDribbleTween = TweenService:Create(root, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { CFrame = endCFrame })
		activeDribbleTween:Play()
		activeDribbleTween.Completed:Once(function()
			activeDribbleTween = nil
		end)
	end)
end

UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe or Library.Unloaded then return end
	local keyDir = dribbleKeys[input.KeyCode] or dribbleGamepad[input.KeyCode]
	if not keyDir then return end

	local inputType = getDribbleInputType(input.KeyCode)
	local now = tick()
	local cam = workspace.CurrentCamera
	if not cam then return end

	local lookVec  = (cam.CFrame.LookVector  * Vector3.new(1, 0, 1)).Unit
	local rightVec = (cam.CFrame.RightVector * Vector3.new(1, 0, 1)).Unit
	local dir = keyDir

	if inputType == "back" then
		if lastDribbleSide and (now - (lastDribbleSideTime or 0)) <= DRIBBLE_COMBO_WINDOW then
			dir = lastDribbleSide == "right" and Vector3.new(-1, 0, 0) or Vector3.new(1, 0, 0)
		end
		lastDribbleBackTime = now
	elseif inputType == "left" or inputType == "right" then
		if lastDribbleBackTime and (now - lastDribbleBackTime) <= DRIBBLE_COMBO_WINDOW then
			dir = inputType == "right" and Vector3.new(-1, 0, 0) or Vector3.new(1, 0, 0)
		end
		lastDribbleSide = inputType
		lastDribbleSideTime = now
	end

	local worldDir = (rightVec * dir.X + lookVec * -dir.Z)
	if worldDir.Magnitude > 0.01 then
		worldDir = worldDir.Unit
	end
	doDribble(worldDir)
end)

-- ============================
-- CHEATS TAB
-- ============================

local CheatsGroup = Tabs.Cheats:AddLeftGroupbox("Cheats")

CheatsGroup:AddToggle("DesyncEnabled", {
	Text = "Desync",
	Default = false,
	Tooltip = "CFrame freeze: others see the red ghost. You still move locally.",
}):AddKeyPicker("DesyncKeybind", { Default = "G", NoUI = false, Text = "Desync toggle" })

CheatsGroup:AddDropdown("DesyncMode", {
	Values = { "CFrame Freeze", "Velocity", "Sleep" },
	Default = 1,
	Text = "Desync Mode",
	Tooltip = "CFrame Freeze is the real one. Sleep needs sethiddenproperty.",
})

CheatsGroup:AddToggle("SilentVision", {
	Text = "Silent Vision (V2)",
	Default = false,
	Tooltip = "Hold E / X / A. Releases when Bar re-touches green after idle overlap.",
})

CheatsGroup:AddToggle("MeterRecolor", {
	Text = "Meter Recolor",
	Default = true,
	Tooltip = "Override fill (Bar) and green (NewMeter) colors",
})

CheatsGroup:AddLabel("Fill Color"):AddColorPicker("MeterFillColor", {
	Default = Color3.fromRGB(255, 255, 255),
	Title = "Fill / Bar",
})

CheatsGroup:AddLabel("Green Color"):AddColorPicker("MeterGreenColor", {
	Default = Color3.fromRGB(18, 255, 6),
	Title = "Green window",
})

CheatsGroup:AddInput("UsernameSpoof", {
	Default = "plugged",
	Text = "Username Spoofer",
	Placeholder = "plugged",
	Tooltip = "Type a name to display (default: plugged)",
})

CheatsGroup:AddDropdown("FakeLogo", {
	Values = { "None", "Developer", "Content Creator", "Staff", "Tester" },
	Default = 1,
	Text = "Fake Head Logo",
	Tooltip = "Shows on your Nametag / above your head (client)",
})

-- ============================
-- USERNAME SPOOF LOGIC
-- ============================

local function findTopRightUsername()
	local children = LocalPlayer.PlayerGui:GetChildren()
	for _, c in ipairs(children) do
		local tr = c:FindFirstChild("TopRight")
		if tr then
			local tr2 = tr:FindFirstChild("TopRight")
			if tr2 then
				local un = tr2:FindFirstChild("Username")
				if un then return un end
			end
		end
	end
	return nil
end

local function applyUsernameSpoof(name)
	if not name or name == "" then name = "plugged" end
	pcall(function()
		local un = findTopRightUsername()
		if un then un.Text = name end
	end)
	pcall(function()
		local char = LocalPlayer.Character
		if not char then return end
		local banner = char:FindFirstChild("PlayerBanner", true)
		if banner and banner:FindFirstChild("Background") then
			local pn = banner.Background:FindFirstChild("PlayerName")
			if pn then pn.Text = name end
		end
	end)
end

CheatsGroup:AddButton({
	Text = "Apply Username Spoof",
	Func = function()
		local name = Options.UsernameSpoof.Value
		applyUsernameSpoof(name)
		Library:Notify("Username spoofed to: " .. (name ~= "" and name or "plugged"))
	end,
})

-- ============================
-- FAKE HEAD LOGOS (Nametag)
-- Character.Nametag BillboardGui holds Dev / Content Creator icons.
-- ============================

local ROLE_LOGO_INFO = {
	["Developer"] = {
		text = "DEV",
		color = Color3.fromRGB(255, 70, 70),
		image = "rbxassetid://134784797042627",
		keys = { "dev", "developer", "owner" },
	},
	["Content Creator"] = {
		text = "CC",
		color = Color3.fromRGB(170, 90, 255),
		image = "rbxassetid://89035834399870",
		keys = { "content", "creator", "cc", "influencer", "youtube", "streamer" },
	},
	["Staff"] = {
		text = "STAFF",
		color = Color3.fromRGB(80, 180, 255),
		image = "rbxassetid://103423332608876",
		keys = { "staff", "admin", "mod" },
	},
	["Tester"] = {
		text = "TESTER",
		color = Color3.fromRGB(255, 200, 60),
		image = "rbxassetid://91272622867979",
		keys = { "tester", "qa" },
	},
}

local function clearVampRoleLogo(char)
	char = char or LocalPlayer.Character
	if not char then return end
	local existing = char:FindFirstChild("VampRoleLogo")
	if existing then existing:Destroy() end
	local head = char:FindFirstChild("Head")
	if head then
		local onHead = head:FindFirstChild("VampRoleLogo")
		if onHead then onHead:Destroy() end
	end
end

local function findNametag(char)
	char = char or LocalPlayer.Character
	if not char then return nil end
	return char:FindFirstChild("Nametag") or char:FindFirstChild("NameTag") or char:FindFirstChild("Nametag", true)
end

local function tryEnableNametagLogo(nametag, roleName)
	local info = ROLE_LOGO_INFO[roleName]
	if not nametag or not info then return false end
	local matched = false
	for _, d in ipairs(nametag:GetDescendants()) do
		if d:IsA("ImageLabel") or d:IsA("ImageButton") then
			local n = string.lower(d.Name)
			local hit = false
			for _, key in ipairs(info.keys) do
				if string.find(n, key, 1, true) then
					hit = true
					break
				end
			end
			if hit then
				matched = true
				d.Visible = true
				if info.image and info.image ~= "" then
					d.Image = info.image
				end
				d.ImageTransparency = 0
			else
				-- Hide other role logos so only the selected one shows.
				for _, other in pairs(ROLE_LOGO_INFO) do
					for _, key in ipairs(other.keys) do
						if string.find(n, key, 1, true) then
							d.Visible = false
						end
					end
				end
			end
		end
	end
	return matched
end

local function createFallbackRoleLogo(char, roleName)
	local info = ROLE_LOGO_INFO[roleName]
	if not info then return end
	local head = char:FindFirstChild("Head")
	if not head then return end

	local billboard = char:FindFirstChild("VampRoleLogo")
	if billboard and billboard:GetAttribute("Role") == roleName then
		return
	end
	clearVampRoleLogo(char)

	billboard = Instance.new("BillboardGui")
	billboard.Name = "VampRoleLogo"
	billboard:SetAttribute("Role", roleName)
	billboard.Adornee = head
	billboard.Size = UDim2.fromOffset(90, 28)
	billboard.StudsOffset = Vector3.new(0, 2.6, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 120
	billboard.Parent = char

	local bg = Instance.new("Frame")
	bg.Name = "Bg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = info.color
	bg.BackgroundTransparency = 0.15
	bg.BorderSizePixel = 0
	bg.Parent = billboard

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 6)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = Color3.new(1, 1, 1)
	stroke.Transparency = 0.25
	stroke.Parent = bg

	local icon = Instance.new("ImageLabel")
	icon.Name = "Icon"
	icon.BackgroundTransparency = 1
	icon.Size = UDim2.fromScale(0.28, 0.85)
	icon.Position = UDim2.fromScale(0.06, 0.5)
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Image = info.image
	icon.ScaleType = Enum.ScaleType.Fit
	icon.Parent = bg

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.62, 1)
	label.Position = UDim2.fromScale(0.36, 0)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = info.text
	label.Parent = bg
end

local function applyFakeLogo(roleName)
	roleName = roleName or (Options.FakeLogo and Options.FakeLogo.Value) or "None"
	local char = LocalPlayer.Character
	if not char then return end

	if roleName == "None" or roleName == "" then
		clearVampRoleLogo(char)
		local nametag = findNametag(char)
		if nametag then
			for _, d in ipairs(nametag:GetDescendants()) do
				if d:IsA("ImageLabel") or d:IsA("ImageButton") then
					local n = string.lower(d.Name)
					for _, info in pairs(ROLE_LOGO_INFO) do
						for _, key in ipairs(info.keys) do
							if string.find(n, key, 1, true) then
								d.Visible = false
							end
						end
					end
				end
			end
		end
		return
	end

	local nametag = findNametag(char)
	local usedNametag = nametag and tryEnableNametagLogo(nametag, roleName)
	if not usedNametag then
		createFallbackRoleLogo(char, roleName)
	else
		clearVampRoleLogo(char)
	end
end

local function setupFakeLogoLoop()
	if roleLogoConn then
		roleLogoConn:Disconnect()
		roleLogoConn = nil
	end
	local last = 0
	roleLogoConn = RunService.Heartbeat:Connect(function()
		if Library.Unloaded then return end
		local now = tick()
		if now - last < 0.4 then return end
		last = now
		local role = Options.FakeLogo and Options.FakeLogo.Value
		if role and role ~= "None" then
			applyFakeLogo(role)
		end
	end)
end

if Options.FakeLogo then
	Options.FakeLogo:OnChanged(function(role)
		applyFakeLogo(role)
		if role ~= "None" then
			setupFakeLogoLoop()
			Library:Notify("Logo: " .. tostring(role))
		else
			if roleLogoConn then roleLogoConn:Disconnect() roleLogoConn = nil end
			clearVampRoleLogo(LocalPlayer.Character)
			Library:Notify("Logo cleared")
		end
	end)
end

-- ============================
-- SILENT VISION LOGIC
-- ============================

local function isShootInput(input)
	return input.KeyCode == Enum.KeyCode.E
		or input.KeyCode == Enum.KeyCode.ButtonX
		or input.KeyCode == Enum.KeyCode.ButtonA
end

local function isControllerInput(input)
	return input.UserInputType == Enum.UserInputType.Gamepad1
		or input.UserInputType == Enum.UserInputType.Gamepad2
		or input.UserInputType == Enum.UserInputType.Gamepad3
		or input.UserInputType == Enum.UserInputType.Gamepad4
end

local function getActionRemote()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local server = remotes and remotes:FindFirstChild("Server")
	return server and server:FindFirstChild("Action")
end

local function fireAction(shoot)
	local action = getActionRemote()
	if not action then return end
	if shoot then
		action:FireServer({
			Shoot = true,
			Type = "Shoot",
			HoldingQ = false,
			HoldingL1 = false,
		})
	else
		action:FireServer({
			Shoot = false,
			Type = "Shoot",
		})
	end
end

local function releaseShot()
	local action = getActionRemote()
	if not action then return end
	action:FireServer({
		Shoot = false,
		Type = "Shoot",
	})
end

local function resetSilentVisionShot()
	silentVisionCleared = false
	silentVisionReleased = false
	silentVisionShotAt = 0
	silentVisionIdleSize = nil
	silentVisionIdlePos = nil
	silentVisionDebugAt = 0
end

local function setupL3Fire()
	if l3FireConnection then l3FireConnection:Disconnect() end
	l3FireConnection = UserInputService.InputBegan:Connect(function(input, gpe)
		if gpe then return end
		if isControllerInput(input) and input.KeyCode == Enum.KeyCode.ButtonL3 then
			fireAction(true)
		end
	end)
end
setupL3Fire()

local function setupSilentVisionInputTracking()
	for _, c in ipairs(silentVisionInputConnections) do pcall(function() c:Disconnect() end) end
	table.clear(silentVisionInputConnections)

	table.insert(silentVisionInputConnections, UserInputService.InputBegan:Connect(function(input, gpe)
		if not Toggles.SilentVision.Value then return end
		if not isShootInput(input) then return end
		silentVisionHolding = true
		resetSilentVisionShot()
		silentVisionStarted = false
		local action = LocalPlayer.Character and tostring(LocalPlayer.Character:GetAttribute("Action") or ""):lower() or ""
		if action:find("shoot", 1, true) == nil then
			silentVisionStarted = true
			fireAction(true)
		end
	end))
	table.insert(silentVisionInputConnections, UserInputService.InputEnded:Connect(function(input)
		if isShootInput(input) then silentVisionHolding = false end
	end))
end

local function paintMeterGui(obj, color)
	if not obj or typeof(color) ~= "Color3" then return end
	pcall(function()
		if obj:IsA("GuiObject") then
			obj.BackgroundColor3 = color
		end
		if obj:IsA("ImageLabel") or obj:IsA("ImageButton") then
			obj.ImageColor3 = color
		end
		local grad = obj:FindFirstChildWhichIsA("UIGradient")
		if grad then
			grad.Color = ColorSequence.new(color)
		end
	end)
end

local function getShotMeterParts(char)
	char = char or LocalPlayer.Character
	if not char then return nil, nil, nil, nil end
	local ui = char:FindFirstChild("ShotMeterUI")
	if not ui then
		ui = char:FindFirstChild("ShotMeterUI", true)
	end
	if not ui then return nil, nil, nil, nil end

	local holder = ui:FindFirstChild("NewMeter")
	local bar = holder and holder:FindFirstChild("Bar")
	local greenNew = holder and holder:FindFirstChild("NewMeter")

	-- Also check ShotMeterUI.NewGreen.GreenWindow
	local newGreen = ui:FindFirstChild("NewGreen")
	local greenWindow = newGreen and newGreen:FindFirstChild("GreenWindow")
	if not greenWindow then
		greenWindow = ui:FindFirstChild("GreenWindow", true)
	end

	return ui, bar, greenNew, greenWindow
end

local function applyMeterColors()
	if not (Toggles.MeterRecolor and Toggles.MeterRecolor.Value) then return end
	local _, bar, greenNew, greenWindow = getShotMeterParts(LocalPlayer.Character)
	local fill = Options.MeterFillColor and Options.MeterFillColor.Value
	local gcol = Options.MeterGreenColor and Options.MeterGreenColor.Value
	if bar and fill then paintMeterGui(bar, fill) end
	if greenNew and gcol then paintMeterGui(greenNew, gcol) end
	if greenWindow and gcol then paintMeterGui(greenWindow, gcol) end
end

-- Parent-space range on one axis. Billboard AbsolutePosition is not used.
local function guiAxisRange(obj, axis)
	if not obj or not obj:IsA("GuiObject") then
		return nil, nil, nil
	end
	local parent = obj.Parent
	local parentPx = 1
	if parent and parent:IsA("GuiObject") then
		local abs = axis == "Y" and parent.AbsoluteSize.Y or parent.AbsoluteSize.X
		local off = axis == "Y" and parent.Size.Y.Offset or parent.Size.X.Offset
		if abs > 1 then
			parentPx = abs
		elseif off > 1 then
			parentPx = off
		end
	end
	parentPx = math.max(parentPx, 1)
	local size = axis == "Y" and obj.Size.Y or obj.Size.X
	local pos = axis == "Y" and obj.Position.Y or obj.Position.X
	local anchor = axis == "Y" and obj.AnchorPoint.Y or obj.AnchorPoint.X
	local dim = size.Scale + (size.Offset / parentPx)
	local origin = pos.Scale + (pos.Offset / parentPx)
	local a0 = origin - anchor * dim
	return a0, a0 + dim, dim
end

-- Map a GuiObject's rect into an ancestor's 0-1 space. Bar lives under NewMeter
-- and GreenWindow under NewGreen, so local Size/Position cannot be compared raw.
local function rectInAncestor(obj, ancestor)
	if not obj or not obj:IsA("GuiObject") then
		return nil
	end
	local x0, x1, w = guiAxisRange(obj, "X")
	local y0, y1, h = guiAxisRange(obj, "Y")
	if not x0 or not y0 then
		return nil
	end
	w, h = x1 - x0, y1 - y0
	local node = obj.Parent
	while node and node ~= ancestor do
		if node:IsA("GuiObject") then
			local nx0, nx1, nw = guiAxisRange(node, "X")
			local ny0, ny1, nh = guiAxisRange(node, "Y")
			if not nx0 or not ny0 then
				break
			end
			nw, nh = nx1 - nx0, ny1 - ny0
			x0 = nx0 + x0 * nw
			y0 = ny0 + y0 * nh
			w = w * nw
			h = h * nh
		end
		node = node.Parent
	end
	return x0, y0, x0 + w, y0 + h, w, h
end

local function framesTouchUDim(a, b, ancestor)
	if not a or not b then
		return false
	end
	if not a:IsA("GuiObject") or not b:IsA("GuiObject") then
		return false
	end
	local ok, hit = pcall(function()
		local ax0, ay0, ax1, ay1, aw, ah
		local bx0, by0, bx1, by1, bw, bh
		if ancestor then
			ax0, ay0, ax1, ay1, aw, ah = rectInAncestor(a, ancestor)
			bx0, by0, bx1, by1, bw, bh = rectInAncestor(b, ancestor)
		else
			ax0, ax1, aw = guiAxisRange(a, "X")
			ay0, ay1, ah = guiAxisRange(a, "Y")
			bx0, bx1, bw = guiAxisRange(b, "X")
			by0, by1, bh = guiAxisRange(b, "Y")
		end
		if not ax0 or not bx0 or not ay0 or not by0 then
			return false
		end
		if (aw or 0) <= 0 or (ah or 0) <= 0 or (bw or 0) <= 0 or (bh or 0) <= 0 then
			return false
		end
		return ax0 < bx1 and bx0 < ax1 and ay0 < by1 and by0 < ay1
	end)
	return ok and hit == true
end

-- NewMeter.NewMeter is often full-size chrome (always "touching").
-- GreenWindow is the thin green band. Prefer the smaller usable frame.
local function pickGreenTarget(greenNew, greenWindow)
	local function usable(g)
		if not g or not g:IsA("GuiObject") then
			return false
		end
		local _, _, w = guiAxisRange(g, "X")
		local _, _, h = guiAxisRange(g, "Y")
		if not w or not h then
			return false
		end
		return w < 0.92 or h < 0.92
	end
	if usable(greenWindow) then
		return greenWindow, "GreenWindow"
	end
	if usable(greenNew) then
		return greenNew, "NewMeter"
	end
	if greenWindow then
		return greenWindow, "GreenWindow"
	end
	return greenNew, greenNew and "NewMeter" or "none"
end

local function frameDebug(obj)
	if not obj then
		return "nil"
	end
	local x0, x1 = guiAxisRange(obj, "X")
	local y0, y1 = guiAxisRange(obj, "Y")
	return string.format(
		"%s class=%s parent=%s x=%.3f..%.3f y=%.3f..%.3f Size=%s Pos=%s Anchor=%s",
		obj.Name,
		obj.ClassName,
		obj.Parent and obj.Parent.Name or "nil",
		x0 or -1,
		x1 or -1,
		y0 or -1,
		y1 or -1,
		tostring(obj.Size),
		tostring(obj.Position),
		tostring(obj.AnchorPoint)
	)
end

local function setupSilentVision()
	if silentVisionConnection then
		silentVisionConnection:Disconnect()
		silentVisionConnection = nil
	end
	setupSilentVisionInputTracking()

	if not Toggles.SilentVision.Value then
		silentVisionHolding = false
		resetSilentVisionShot()
		print("[SV] disabled")
		return
	end

	resetSilentVisionShot()
	print("[SV] enabled (2D UDim touch, skip idle overlap)")

	-- Heartbeat matches the original working silent vision.
	silentVisionConnection = RunService.Heartbeat:Connect(function()
		if Library.Unloaded or not Toggles.SilentVision.Value then return end

		local char = LocalPlayer.Character
		if not char then return end

		local ui, bar, greenNew, greenWindow = getShotMeterParts(char)
		applyMeterColors()

		local action = tostring(char:GetAttribute("Action") or ""):lower()
		local shooting = silentVisionHolding or action:find("shoot", 1, true) ~= nil
		if not shooting then
			resetSilentVisionShot()
			silentVisionStarted = false
			return
		end
		if silentVisionReleased then
			return
		end

		local now = tick()
		local doPrint = (now - silentVisionDebugAt) >= 0.1
		if doPrint then
			silentVisionDebugAt = now
		end

		if ui and ui:IsA("BillboardGui") and ui.Enabled == false then
			if doPrint then print("[SV] ShotMeterUI disabled") end
			return
		end

		if not bar then
			if doPrint then print("[SV] no Bar | ui=", ui and ui:GetFullName() or "nil") end
			return
		end

		local green, greenName = pickGreenTarget(greenNew, greenWindow)
		if not green then
			if doPrint then print("[SV] no green |", frameDebug(bar)) end
			return
		end

		if silentVisionShotAt == 0 then
			silentVisionShotAt = now
			silentVisionIdleSize = bar.Size
			silentVisionIdlePos = bar.Position
			print("[SV] shot start green=", greenName, "idle Size=", tostring(bar.Size), "Pos=", tostring(bar.Position))
		end

		local touching = framesTouchUDim(bar, green, ui)
		local pastDelay = (now - silentVisionShotAt) >= SILENT_VISION_MIN_DELAY
		local moved = false
		if silentVisionIdleSize and silentVisionIdlePos then
			moved = bar.Size ~= silentVisionIdleSize or bar.Position ~= silentVisionIdlePos
		end

		-- Idle Bar/green are stored overlapping. Consume that first touch:
		-- wait a short delay, then wait until they are NOT touching (fill reset).
		if not silentVisionCleared then
			if pastDelay and not touching then
				silentVisionCleared = true
				print("[SV] idle overlap cleared via", greenName, "moved=", moved)
			elseif doPrint then
				print(string.format(
					"[SV] waiting idle clear | delay=%s touch=%s moved=%s green=%s",
					tostring(pastDelay),
					tostring(touching),
					tostring(moved),
					greenName
				))
				print("[SV] BAR", frameDebug(bar))
				print("[SV] GRN", frameDebug(green))
			end
			return
		end

		if doPrint then
			print(string.format("[SV] armed touch=%s green=%s", tostring(touching), greenName))
			print("[SV] BAR", frameDebug(bar))
			print("[SV] GRN", frameDebug(green))
		end

		if touching then
			silentVisionReleased = true
			print("[SV] RELEASE 2nd touch on", greenName)
			releaseShot()
		end
	end)
end

Toggles.SilentVision:OnChanged(setupSilentVision)

if not meterColorConn then
	meterColorConn = RunService.Heartbeat:Connect(function()
		if Library.Unloaded then return end
		if Toggles.MeterRecolor and Toggles.MeterRecolor.Value then
			applyMeterColors()
		end
	end)
end

if Options.MeterFillColor then
	Options.MeterFillColor:OnChanged(applyMeterColors)
end
if Options.MeterGreenColor then
	Options.MeterGreenColor:OnChanged(applyMeterColors)
end
if Toggles.MeterRecolor then
	Toggles.MeterRecolor:OnChanged(applyMeterColors)
end

-- ============================
-- DESYNC LOGIC (real method)
-- Heartbeat writes the frozen CFrame so the replicator samples that pose.
-- RenderStepped puts you back so you still move on your screen.
-- Red ghost = where everyone else sees you.
-- ============================

local function destroyDesyncGhost()
	if desyncGhostModel then
		desyncGhostModel:Destroy()
		desyncGhostModel = nil
	end
end

local function createDesyncGhost(character, atCF)
	destroyDesyncGhost()
	if not character then return end
	character.Archivable = true
	local clone = character:Clone()
	clone.Name = "DesyncGhost"

	for _, part in ipairs(clone:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.Anchored = true
			part.Transparency = math.max(part.Transparency, 0.55)
			part.CastShadow = false
			part.AssemblyLinearVelocity = Vector3.zero
		elseif part:IsA("Decal") or part:IsA("Texture") then
			part.Transparency = 0.55
		elseif part:IsA("Script") or part:IsA("LocalScript") or part:IsA("ModuleScript") then
			part:Destroy()
		end
	end

	local hum = clone:FindFirstChildOfClass("Humanoid")
	if hum then hum:Destroy() end

	local highlight = Instance.new("Highlight")
	highlight.FillColor = Color3.fromRGB(255, 70, 70)
	highlight.FillTransparency = 0.55
	highlight.OutlineColor = Color3.fromRGB(255, 120, 120)
	highlight.OutlineTransparency = 0.15
	highlight.Parent = clone

	if atCF then
		clone:PivotTo(atCF)
	end

	clone.Parent = workspace
	desyncGhostModel = clone
end

local function setSleepState(part, sleeping)
	if _sethiddenprop then
		pcall(_sethiddenprop, part, "NetworkIsSleeping", sleeping)
	end
end

local function stopDesyncLoops()
	if desyncHeartbeatConnection then
		desyncHeartbeatConnection:Disconnect()
		desyncHeartbeatConnection = nil
	end
	if desyncRenderConnection then
		desyncRenderConnection:Disconnect()
		desyncRenderConnection = nil
	end
end

local function setDesyncActive(on)
	desyncActive = on
	if not on then
		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if hrp and desyncLocalCF then
			hrp.CFrame = desyncLocalCF
		end
		if hrp then
			setSleepState(hrp, false)
		end
		destroyDesyncGhost()
		desyncFrozenCF = nil
		desyncLocalCF = nil
		desyncSleepCounter = 0
		Library:Notify("Desync Off")
		return
	end

	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		desyncActive = false
		return
	end

	desyncFrozenCF = hrp.CFrame
	desyncLocalCF = hrp.CFrame
	createDesyncGhost(char, desyncFrozenCF)
	Library:Notify("Desync On — red ghost is the server pose")
end

local function getDesyncKeyCode()
	local v = Options.DesyncKeybind and Options.DesyncKeybind.Value
	if type(v) == "table" and v.KeyCode then return v.KeyCode end
	if type(v) == "string" then return Enum.KeyCode[v] end
	return v
end

UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe or Library.Unloaded then return end
	if not Toggles.DesyncEnabled.Value then return end
	local kc = getDesyncKeyCode()
	if kc and input.KeyCode == kc then
		setDesyncActive(not desyncActive)
	end
end)

local function setupDesyncLoop()
	stopDesyncLoops()
	if not Toggles.DesyncEnabled.Value then
		setDesyncActive(false)
		return
	end

	desyncHeartbeatConnection = RunService.Heartbeat:Connect(function()
		if Library.Unloaded or not Toggles.DesyncEnabled.Value or not desyncActive then return end
		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp or not desyncFrozenCF then return end

		desyncLocalCF = hrp.CFrame

		local mode = Options.DesyncMode and Options.DesyncMode.Value or "CFrame Freeze"
		if mode == "Sleep" and _sethiddenprop then
			desyncSleepCounter += 1
			setSleepState(hrp, desyncSleepCounter < 3)
			if desyncSleepCounter >= 3 then desyncSleepCounter = 0 end
			hrp.CFrame = desyncFrozenCF
		elseif mode == "Velocity" then
			hrp.CFrame = desyncFrozenCF
			hrp.AssemblyLinearVelocity = Vector3.new(0, 0, 0)
			hrp.AssemblyAngularVelocity = Vector3.zero
		else
			-- CFrame freeze: replicator samples the frozen pose this frame
			hrp.CFrame = desyncFrozenCF
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
		end
	end)

	desyncRenderConnection = RunService.RenderStepped:Connect(function()
		if Library.Unloaded or not Toggles.DesyncEnabled.Value or not desyncActive then return end
		local char = LocalPlayer.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not hrp or not desyncLocalCF then return end
		hrp.CFrame = desyncLocalCF
	end)
end

Toggles.DesyncEnabled:OnChanged(function(enabled)
	if not enabled then
		setDesyncActive(false)
	end
	setupDesyncLoop()
end)
setupDesyncLoop()

-- ============================
-- UNLOCK (inventory spoof)
-- Game inventory only lists PlayerData.Slots[slot].Inventory[cat].Owned
-- Stamp every Assets item as Owned, then you equip from the real inventory UI.
-- Equip still FireServers; if you don't own it, we wear it locally.
-- ============================

local inventoryUnlockOn = false
local spoofedEquipped = {}
local addItemsWrapped = false
local inventoryHooksInstalled = false

local INV_DATA_KEY = {
	Shirts = "Shirts",
	Pants = "Pants",
	Hats = "Hats",
	Facewear = "Facewear",
	Accessories = "Accessories",
	Hairs = "Hairs",
	Shoes = "Shoes",
	FacePaint = "FacePaint",
	Mascots = "Mascots",
	VFX = "GreenVFX",
	Banners = "Banners",
}

local function getUnlockFolder(category)
	if not Assets then return nil end
	return Assets:FindFirstChild(category)
end

local function listUnlockItems(category, filter)
	local folder = getUnlockFolder(category)
	if not folder then return { "(none)" } end
	local names = {}
	local needle = string.lower(filter or "")
	for _, child in ipairs(folder:GetChildren()) do
		if needle == "" or string.find(string.lower(child.Name), needle, 1, true) then
			table.insert(names, child.Name)
		end
	end
	table.sort(names)
	if #names == 0 then
		return { "(none)" }
	end
	return names
end

local function gameGlobal()
	local ok, renv = pcall(function()
		return getrenv()
	end)
	if ok and type(renv) == "table" and type(renv._G) == "table" then
		return renv._G
	end
	return _G
end

local function getSlotFromData(data)
	if type(data) ~= "table" or type(data.Slots) ~= "table" then
		return nil
	end
	local cur = data.CurrentSlot
	local slot = data.Slots[tostring(cur)] or data.Slots[cur]
	if type(slot) == "table" then
		if data.Slots[tostring(cur)] == nil then
			data.Slots[tostring(cur)] = slot
		end
		return slot
	end
	return nil
end

local function getSlotInventory(data)
	local slot = getSlotFromData(data)
	return slot and slot.Inventory or nil
end

local function ensurePlayerData()
	local g = gameGlobal()
	if type(g.PlayerData) == "table" then
		return g.PlayerData
	end
	if type(_G.PlayerData) == "table" then
		g.PlayerData = _G.PlayerData
		return _G.PlayerData
	end
	pcall(function()
		local getData = ReplicatedStorage:FindFirstChild("GetData")
		if getData then
			local pd = getData:InvokeServer()
			g.PlayerData = pd
			_G.PlayerData = pd
		end
	end)
	return g.PlayerData or _G.PlayerData
end

local function injectOwnedIntoData(data)
	data = data or ensurePlayerData()
	local inv = getSlotInventory(data)
	if type(inv) ~= "table" then
		return 0
	end

	local stamped = 0
	for folderName, dataKey in pairs(INV_DATA_KEY) do
		local folder = getUnlockFolder(folderName)
		local bucket = inv[dataKey]
		if folder and type(bucket) == "table" then
			if type(bucket.Owned) ~= "table" then
				bucket.Owned = {}
			end
			for _, item in ipairs(folder:GetChildren()) do
				if bucket.Owned[item.Name] ~= true then
					stamped += 1
				end
				bucket.Owned[item.Name] = true
			end
		end
	end
	for cat, asset in pairs(spoofedEquipped) do
		local key = INV_DATA_KEY[cat] or cat
		if inv[key] and type(asset) == "string" then
			inv[key].Equipped = asset
		end
	end
	return stamped
end

local originalAddItems = nil
local addItemsWrapper = nil
local inventoryKeepAlive = nil

local function clearUnlockTagged(char, category)
	if not char then return end
	for _, inst in ipairs(char:GetDescendants()) do
		if inst:GetAttribute("VampUnlock") == category then
			inst:Destroy()
		end
	end
	for _, inst in ipairs(char:GetChildren()) do
		if inst:GetAttribute("VampUnlock") == category then
			inst:Destroy()
		end
	end
end

local function applyShirtOrPants(char, category, src)
	local className = src.ClassName
	for _, inst in ipairs(char:GetChildren()) do
		if inst:IsA(className) then
			inst:Destroy()
		end
	end
	src.Archivable = true
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", category)
	clone.Name = src.Name
	clone.Parent = char
end

local function applyAccessory(char, category, src)
	clearUnlockTagged(char, category)
	src.Archivable = true
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", category)
	clone.Parent = char
end

local function applyFacePaint(char, src)
	clearUnlockTagged(char, "FacePaint")
	local head = char:FindFirstChild("Head")
	if not head then return end
	for _, d in ipairs(head:GetChildren()) do
		if d:IsA("Decal") and (d.Name == "face" or d.Name == "Face" or d:GetAttribute("VampUnlock") == "FacePaint") then
			d.Transparency = 1
		end
	end
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", "FacePaint")
	clone.Parent = head
	clone.Face = Enum.NormalId.Front
end

local function findBannerGui(char)
	char = char or LocalPlayer.Character
	if char then
		local banner = char:FindFirstChild("PlayerBanner", true)
		if banner then
			return banner
		end
	end
	for _, gui in ipairs(LocalPlayer.PlayerGui:GetDescendants()) do
		if gui.Name == "PlayerBanner" then
			return gui
		end
	end
	return nil
end

local function applyBanner(char, src)
	if not src or not src:IsA("ImageLabel") then
		return
	end
	local banner = findBannerGui(char)
	if not banner then
		return
	end
	local function paint(obj)
		if obj and (obj:IsA("ImageLabel") or obj:IsA("ImageButton")) then
			obj.Image = src.Image
			if src.ImageColor3 then
				obj.ImageColor3 = src.ImageColor3
			end
		end
	end
	paint(banner)
	local bg = banner:FindFirstChild("Background")
	paint(bg)
	if bg then
		paint(bg:FindFirstChild("Banner"))
	end
	paint(banner:FindFirstChild("Banner", true))
	local strokeColor = nil
	pcall(function()
		local gs = require(ReplicatedStorage:WaitForChild("GameSettings"))
		local info = gs and gs.Banners and gs.Banners[src.Name]
		if info then
			strokeColor = info.StrokeColor
		end
	end)
	if strokeColor then
		local stroke = (bg and bg:FindFirstChildWhichIsA("UIStroke")) or banner:FindFirstChildWhichIsA("UIStroke", true)
		if stroke then
			stroke.Color = strokeColor
		end
	end
end

local function applyShoes(char, src)
	clearUnlockTagged(char, "Shoes")
	for _, name in ipairs({ "LeftFoot", "RightFoot", "LowerTorso" }) do
		local part = char:FindFirstChild(name)
		if part then
			for _, child in ipairs(part:GetChildren()) do
				if child:GetAttribute("VampUnlock") == "Shoes" then
					child:Destroy()
				end
			end
		end
	end

	src.Archivable = true
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", "Shoes")
	clone.Name = src.Name
	if clone:IsA("BasePart") then
		clone.Anchored = false
		clone.CanCollide = false
		clone.Massless = true
	end
	clone.Parent = char

	local lower = char:FindFirstChild("LowerTorso")
	local left = char:FindFirstChild("LeftFoot")
	local attach = lower or left
	local motor = clone:FindFirstChildOfClass("Motor6D")
	if motor and attach then
		motor.Part0 = attach
		motor.Part1 = clone
		motor.Parent = clone
	elseif attach and clone:IsA("BasePart") then
		local weld = Instance.new("Weld")
		weld.Name = "ShoeWeld"
		weld.Part0 = attach
		weld.Part1 = clone
		weld.C0 = CFrame.new(0, -0.07, -0.076)
		weld.Parent = clone
	end
end

local function wearUnlockItem(category, itemName, silent)
	local char = LocalPlayer.Character
	if not char then
		if not silent then Library:Notify("No character") end
		return false
	end
	local folder = getUnlockFolder(category)
	if not folder then
		if not silent then Library:Notify("Assets." .. tostring(category) .. " missing") end
		return false
	end
	local src = folder:FindFirstChild(itemName)
	if not src then
		if not silent then Library:Notify("Item not found") end
		return false
	end

	local ok = pcall(function()
		if category == "VFX" or category == "GreenVFX" then
			clearUnlockTagged(char, "VFX")
			clearUnlockTagged(char, "GreenVFX")
			pcall(function()
				LocalPlayer:SetAttribute("RandomVFX", itemName)
			end)
			return
		end
		if category == "Banners" or category == "Banner" then
			applyBanner(char, src)
			task.spawn(function()
				for _ = 1, 8 do
					task.wait(0.35)
					if Library.Unloaded then
						return
					end
					applyBanner(LocalPlayer.Character, src)
				end
			end)
			return
		end
		if src:IsA("Shirt") or src:IsA("Pants") then
			applyShirtOrPants(char, category, src)
		elseif src:IsA("Accessory") then
			applyAccessory(char, category, src)
		elseif src:IsA("Decal") then
			applyFacePaint(char, src)
		elseif src:IsA("ImageLabel") or src:IsA("ImageButton") then
			applyBanner(char, src)
		elseif src:IsA("BasePart") then
			applyShoes(char, src)
		else
			local clone = src:Clone()
			clone:SetAttribute("VampUnlock", category)
			clone.Parent = char
		end
	end)

	if ok then
		wornUnlocks[category] = itemName
		if not silent then
			Library:Notify("Wearing " .. itemName .. " (client)")
		end
		return true
	end
	if not silent then Library:Notify("Failed to wear " .. itemName) end
	return false
end

local function reapplyWornUnlocks()
	for category, itemName in pairs(wornUnlocks) do
		wearUnlockItem(category, itemName, true)
	end
end

local function handleInventoryEquipPayload(payload)
	if typeof(payload) ~= "table" or payload.Type ~= "Equip" then
		return
	end
	local category = payload.Category
	local asset = payload.Asset
	if type(category) ~= "string" or type(asset) ~= "string" then
		return
	end
	local wearCat = category == "GreenVFX" and "VFX" or category
	if wearCat == "Banner" then
		wearCat = "Banners"
	end
	spoofedEquipped[wearCat] = asset
	spoofedEquipped[category] = asset
	local inv = getSlotInventory(ensurePlayerData())
	local dataKey = INV_DATA_KEY[wearCat] or category
	if inv and type(inv[dataKey]) == "table" then
		inv[dataKey].Equipped = asset
	end
	if wearCat == "VFX" then
		wornUnlocks.VFX = asset
		pcall(function()
			LocalPlayer:SetAttribute("RandomVFX", asset)
		end)
		return
	end
	wearUnlockItem(wearCat, asset, true)
end

local function wrapAddItems()
	local g = gameGlobal()
	local current = g.AddItems
	if type(current) ~= "function" then
		current = _G.AddItems
	end
	if type(current) ~= "function" then
		return
	end
	if addItemsWrapper and current == addItemsWrapper then
		return
	end
	originalAddItems = current
	addItemsWrapper = function(category)
		if inventoryUnlockOn then
			pcall(injectOwnedIntoData, ensurePlayerData())
		end
		-- Open/Close only tweens the UI if AddItems returns. Never throw.
		pcall(originalAddItems, category)
	end
	g.AddItems = addItemsWrapper
	_G.AddItems = addItemsWrapper
	addItemsWrapped = true
end

local function installInventoryHooks()
	if inventoryHooksInstalled then return end
	inventoryHooksInstalled = true

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local inventoryRemote = remotes and remotes:FindFirstChild("Server") and remotes.Server:FindFirstChild("Inventory")
	local getData = ReplicatedStorage:FindFirstChild("GetData")

	pcall(function()
		if typeof(hookmetamethod) ~= "function" or typeof(getnamecallmethod) ~= "function" then
			return
		end
		local old
		local handler = function(self, ...)
			local method = getnamecallmethod()
			if inventoryUnlockOn and typeof(self) == "Instance" then
				if inventoryRemote and self == inventoryRemote and method == "FireServer" then
					handleInventoryEquipPayload((...))
				elseif getData and self == getData and method == "InvokeServer" then
					local result = old(self, ...)
					if inventoryUnlockOn and typeof(result) == "table" then
						injectOwnedIntoData(result)
						local g = gameGlobal()
						g.PlayerData = result
						_G.PlayerData = result
					end
					return result
				end
			end
			return old(self, ...)
		end
		if typeof(newcclosure) == "function" then
			handler = newcclosure(handler)
		end
		old = hookmetamethod(game, "__namecall", handler)
	end)
end

local function setInventoryUnlock(on)
	inventoryUnlockOn = on
	wrapAddItems()
	installInventoryHooks()
	if inventoryKeepAlive then
		pcall(task.cancel, inventoryKeepAlive)
		inventoryKeepAlive = nil
	end
	if on then
		ensurePlayerData()
		local stamped = injectOwnedIntoData(_G.PlayerData)
		inventoryKeepAlive = task.spawn(function()
			while inventoryUnlockOn and not Library.Unloaded do
				wrapAddItems()
				injectOwnedIntoData(_G.PlayerData)
				task.wait(1)
			end
		end)
		Library:Notify("Owned spoof on (" .. tostring(stamped) .. "). Open inventory yourself.")
	else
		Library:Notify("Inventory unlock off.")
	end
end

local greenVFXOriginals = {}
local greenVFXHookedFns = {}
local greenVFXOurConn = nil
local greenVFXEvent = nil

local function getEquippedVFXName()
	local name = spoofedEquipped.VFX or spoofedEquipped.GreenVFX or wornUnlocks.VFX
	if type(name) ~= "string" or name == "" or name == "None" or name == "NONE" then
		local inv = getSlotInventory(ensurePlayerData())
		local bucket = inv and (inv.GreenVFX or inv.VFX)
		name = bucket and bucket.Equipped
	end
	if type(name) ~= "string" or name == "" or name == "None" or name == "NONE" then
		return nil
	end
	local folder = Assets and Assets:FindFirstChild("VFX")
	if folder and not folder:FindFirstChild(name) then
		return nil
	end
	return name
end

local function rewriteGreenVFXPayload(payload)
	if typeof(payload) ~= "table" then
		return payload
	end
	local vfx = getEquippedVFXName()
	if not vfx then
		return payload
	end
	local copy = {}
	for k, v in pairs(payload) do
		copy[k] = v
	end
	copy.PlayerData = vfx
	return copy
end

local function dispatchGreenVFX(payload)
	local vfx = getEquippedVFXName()
	local data = rewriteGreenVFXPayload(payload)
	if #greenVFXOriginals > 0 then
		for _, fn in ipairs(greenVFXOriginals) do
			pcall(fn, data)
		end
		return
	end
	if vfx and typeof(firesignal) == "function" and greenVFXEvent then
		if typeof(payload) == "table" and payload.PlayerData == vfx then
			return
		end
		pcall(firesignal, greenVFXEvent.OnClientEvent, data)
	end
end

local function harvestGreenVFXConnections(ev)
	if typeof(getconnections) ~= "function" then
		return
	end
	for _, conn in ipairs(getconnections(ev.OnClientEvent)) do
		local fn = conn.Function
		if typeof(fn) == "function" and fn ~= dispatchGreenVFX and not greenVFXHookedFns[fn] then
			greenVFXHookedFns[fn] = true
			table.insert(greenVFXOriginals, fn)
			pcall(function()
				conn:Disable()
			end)
		end
	end
end

local function installGreenVFXHook()
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local client = remotes and remotes:FindFirstChild("Client")
	local ev = client and client:FindFirstChild("GreenVFX")
	if not ev then
		return
	end
	greenVFXEvent = ev
	harvestGreenVFXConnections(ev)
	if not greenVFXOurConn then
		greenVFXOurConn = ev.OnClientEvent:Connect(dispatchGreenVFX)
	end
	pcall(function()
		local mod = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("GreenVFX"))
		if type(mod) == "table" and type(mod.ActivateVFX) == "function" and not mod._vampHooked then
			local old = mod.ActivateVFX
			mod.ActivateVFX = function(self, p5, p6)
				return old(self, p5, getEquippedVFXName() or p6)
			end
			mod._vampHooked = true
		end
	end)
	pcall(function()
		local vfx = getEquippedVFXName()
		if vfx then
			LocalPlayer:SetAttribute("RandomVFX", vfx)
		end
	end)
end

task.spawn(function()
	for _ = 1, 40 do
		if Library.Unloaded then
			return
		end
		installGreenVFXHook()
		task.wait(0.5)
	end
	while not Library.Unloaded do
		installGreenVFXHook()
		task.wait(2)
	end
end)

local function refreshUnlockDropdown()
	if not Options.UnlockItem then return end
	local cat = Options.UnlockCategory and Options.UnlockCategory.Value or "Shirts"
	local filter = Options.UnlockSearch and Options.UnlockSearch.Value or ""
	local values = listUnlockItems(cat, filter)
	pcall(function()
		Options.UnlockItem:SetValues(values)
	end)
end

local UnlockGroup = Tabs.Unlock:AddLeftGroupbox("Inventory Unlock")
UnlockGroup:AddLabel("Marks every cosmetic Owned in PlayerData.")
UnlockGroup:AddLabel("Open inventory yourself and equip from there.")
UnlockGroup:AddToggle("InventoryUnlock", {
	Text = "Unlock All In Inventory",
	Default = false,
	Tooltip = "Spoofs Owned only. Does not open or rebuild the inventory UI.",
})
UnlockGroup:AddToggle("UnlockPersist", {
	Text = "Reapply worn items on respawn",
	Default = true,
})

Toggles.InventoryUnlock:OnChanged(setInventoryUnlock)

local ManualGroup = Tabs.Unlock:AddRightGroupbox("Manual Wear")
ManualGroup:AddLabel("Backup if you don't want to open inventory.")
ManualGroup:AddDropdown("UnlockCategory", {
	Values = UNLOCK_CATEGORIES,
	Default = 1,
	Text = "Category",
})
ManualGroup:AddInput("UnlockSearch", {
	Default = "",
	Text = "Search",
	Placeholder = "filter name...",
})
ManualGroup:AddDropdown("UnlockItem", {
	Values = listUnlockItems("Shirts", ""),
	Default = 1,
	Text = "Item",
	Searchable = true,
})
ManualGroup:AddButton({
	Text = "Wear Selected",
	Func = function()
		wearUnlockItem(Options.UnlockCategory.Value, Options.UnlockItem.Value, false)
	end,
})
ManualGroup:AddButton({
	Text = "Clear Worn Unlocks",
	Func = function()
		local char = LocalPlayer.Character
		if char then
			for _, cat in ipairs(UNLOCK_CATEGORIES) do
				clearUnlockTagged(char, cat)
			end
		end
		table.clear(wornUnlocks)
		table.clear(spoofedEquipped)
		Library:Notify("Cleared client wears")
	end,
})

if Options.UnlockCategory then
	Options.UnlockCategory:OnChanged(refreshUnlockDropdown)
end
if Options.UnlockSearch then
	Options.UnlockSearch:OnChanged(refreshUnlockDropdown)
end

task.spawn(function()
	for _ = 1, 40 do
		if type(_G.AddItems) == "function" then
			wrapAddItems()
			break
		end
		task.wait(0.25)
	end
end)

-- ============================
-- MISC TAB
-- ============================

local function snapshotLighting()
	if lightingSnapshot then return end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	lightingSnapshot = {
		ClockTime = Lighting.ClockTime,
		Brightness = Lighting.Brightness,
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		FogEnd = Lighting.FogEnd,
		FogStart = Lighting.FogStart,
		FogColor = Lighting.FogColor,
		GlobalShadows = Lighting.GlobalShadows,
		ExposureCompensation = Lighting.ExposureCompensation,
		Effects = {},
		Sky = nil,
	}
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("PostEffect") then
			lightingSnapshot.Effects[child] = child.Enabled
		elseif child:IsA("Atmosphere") then
			lightingSnapshot.Effects[child] = { Density = child.Density, Haze = child.Haze }
		end
	end
	if sky then
		lightingSnapshot.Sky = {
			SkyboxBk = sky.SkyboxBk,
			SkyboxDn = sky.SkyboxDn,
			SkyboxFt = sky.SkyboxFt,
			SkyboxLf = sky.SkyboxLf,
			SkyboxRt = sky.SkyboxRt,
			SkyboxUp = sky.SkyboxUp,
		}
	end
end

local function restoreLightingBase()
	if not lightingSnapshot then return end
	Lighting.ClockTime = lightingSnapshot.ClockTime
	Lighting.Brightness = lightingSnapshot.Brightness
	Lighting.Ambient = lightingSnapshot.Ambient
	Lighting.OutdoorAmbient = lightingSnapshot.OutdoorAmbient
	Lighting.FogEnd = lightingSnapshot.FogEnd
	Lighting.FogStart = lightingSnapshot.FogStart
	Lighting.FogColor = lightingSnapshot.FogColor
	Lighting.GlobalShadows = lightingSnapshot.GlobalShadows
	Lighting.ExposureCompensation = lightingSnapshot.ExposureCompensation
	for inst, state in pairs(lightingSnapshot.Effects) do
		if inst.Parent then
			if inst:IsA("PostEffect") then
				inst.Enabled = state
			elseif inst:IsA("Atmosphere") and type(state) == "table" then
				inst.Density = state.Density
				inst.Haze = state.Haze
			end
		end
	end
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if sky and lightingSnapshot.Sky then
		for k, v in pairs(lightingSnapshot.Sky) do
			sky[k] = v
		end
	end
end

local SKY_PRESETS = {
	Default = nil,
	Night = {
		ClockTime = 0,
		Brightness = 0.35,
		Ambient = Color3.fromRGB(18, 20, 36),
		OutdoorAmbient = Color3.fromRGB(10, 12, 22),
		ExposureCompensation = -0.4,
	},
	Sunset = {
		ClockTime = 17.6,
		Brightness = 1.4,
		Ambient = Color3.fromRGB(70, 42, 28),
		OutdoorAmbient = Color3.fromRGB(90, 50, 30),
		ExposureCompensation = 0.15,
	},
	Noon = {
		ClockTime = 12,
		Brightness = 3,
		Ambient = Color3.fromRGB(140, 140, 140),
		OutdoorAmbient = Color3.fromRGB(128, 128, 128),
		ExposureCompensation = 0,
	},
	Void = {
		ClockTime = 0,
		Brightness = 0,
		Ambient = Color3.fromRGB(0, 0, 0),
		OutdoorAmbient = Color3.fromRGB(0, 0, 0),
		ExposureCompensation = -1,
		FogEnd = 200,
		FogColor = Color3.fromRGB(0, 0, 0),
	},
}

local function applySkyPreset(name)
	snapshotLighting()
	if name == "Default" then
		restoreLightingBase()
		-- re-apply other misc toggles after restore
		if Toggles.NightTime and Toggles.NightTime.Value then
			applySkyPreset("Night")
		end
		return
	end
	local preset = SKY_PRESETS[name]
	if not preset then return end
	for key, value in pairs(preset) do
		pcall(function()
			Lighting[key] = value
		end)
	end
end

local function setPostFxEnabled(enabled)
	for _, child in ipairs(Lighting:GetChildren()) do
		if child:IsA("PostEffect") then
			child.Enabled = enabled
		elseif child:IsA("Atmosphere") and not enabled then
			child.Density = 0
			child.Haze = 0
		end
	end
end

local function setFpsBoost(on)
	snapshotLighting()
	pcall(function()
		UserSettings.GameSettings.SavedQualityLevel = on and Enum.SavedQualitySetting.QualityLevel1 or Enum.SavedQualitySetting.Automatic
	end)
	pcall(function()
		settings().Rendering.QualityLevel = on and Enum.QualityLevel.Level01 or Enum.QualityLevel.Automatic
	end)

	if fpsBoostConn then
		fpsBoostConn:Disconnect()
		fpsBoostConn = nil
	end

	if on then
		Lighting.GlobalShadows = false
		Lighting.FogEnd = 9e9
		setPostFxEnabled(false)
		local function muteFx(d)
			if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") or d:IsA("Fire") or d:IsA("Smoke") or d:IsA("Sparkles") then
				d.Enabled = false
			end
		end
		for _, d in ipairs(workspace:GetDescendants()) do
			muteFx(d)
		end
		fpsBoostConn = workspace.DescendantAdded:Connect(muteFx)
	else
		if lightingSnapshot then
			Lighting.GlobalShadows = lightingSnapshot.GlobalShadows
			Lighting.FogEnd = lightingSnapshot.FogEnd
		end
		if not (Toggles.NoPostFx and Toggles.NoPostFx.Value) then
			setPostFxEnabled(true)
		end
	end
end

local function setFullbright(on)
	snapshotLighting()
	if on then
		Lighting.Brightness = 4
		Lighting.Ambient = Color3.fromRGB(180, 180, 180)
		Lighting.OutdoorAmbient = Color3.fromRGB(180, 180, 180)
		Lighting.ClockTime = 14
		Lighting.FogEnd = 9e9
	else
		restoreLightingBase()
		if Toggles.NightTime and Toggles.NightTime.Value then
			applySkyPreset("Night")
		elseif Options.SkyPreset and Options.SkyPreset.Value ~= "Default" then
			applySkyPreset(Options.SkyPreset.Value)
		end
	end
end

local MiscVisual = Tabs.Misc:AddLeftGroupbox("Visual / FPS")

MiscVisual:AddDropdown("SkyPreset", {
	Values = { "Default", "Night", "Sunset", "Noon", "Void" },
	Default = 1,
	Text = "Sky / Time",
	Tooltip = "Client lighting only",
})

MiscVisual:AddToggle("NightTime", {
	Text = "Night Time",
	Default = false,
	Tooltip = "ClockTime 0 + dark ambient",
})

MiscVisual:AddToggle("Fullbright", {
	Text = "Fullbright",
	Default = false,
})

MiscVisual:AddToggle("FpsBoost", {
	Text = "FPS Boost",
	Default = false,
	Tooltip = "Low quality, no shadows, no particles, no post FX",
})

MiscVisual:AddToggle("NoPostFx", {
	Text = "Disable Bloom / DOF / SunRays",
	Default = false,
})

MiscVisual:AddToggle("NoShadows", {
	Text = "No Shadows",
	Default = false,
})

MiscVisual:AddSlider("Fov", {
	Text = "FOV",
	Default = 70,
	Min = 40,
	Max = 120,
	Rounding = 0,
})

if Options.SkyPreset then
	Options.SkyPreset:OnChanged(function(value)
		snapshotLighting()
		if Toggles.NightTime then
			Toggles.NightTime:SetValue(value == "Night")
		end
		applySkyPreset(value)
	end)
end

Toggles.NightTime:OnChanged(function(on)
	snapshotLighting()
	if on then
		if Options.SkyPreset then
			pcall(function() Options.SkyPreset:SetValue("Night") end)
		end
		applySkyPreset("Night")
	else
		if not (Toggles.Fullbright and Toggles.Fullbright.Value) then
			applySkyPreset(Options.SkyPreset and Options.SkyPreset.Value or "Default")
		end
	end
end)

Toggles.Fullbright:OnChanged(setFullbright)
Toggles.FpsBoost:OnChanged(setFpsBoost)
Toggles.NoPostFx:OnChanged(function(on)
	snapshotLighting()
	setPostFxEnabled(not on)
end)
Toggles.NoShadows:OnChanged(function(on)
	snapshotLighting()
	Lighting.GlobalShadows = not on
end)

Options.Fov:OnChanged(function(value)
	local cam = workspace.CurrentCamera
	if cam then cam.FieldOfView = value end
end)

RunService.RenderStepped:Connect(function()
	if Library.Unloaded then return end
	if Options.Fov then
		local cam = workspace.CurrentCamera
		if cam then cam.FieldOfView = Options.Fov.Value end
	end
end)

local MiscGroup = Tabs.Misc:AddRightGroupbox("Misc Actions")

MiscGroup:AddButton({
	Text = "Reset Character",
	Func = function()
		local char = LocalPlayer.Character
		if char then char:BreakJoints() end
		Library:Notify("Character reset")
	end,
})

MiscGroup:AddButton({
	Text = "Refresh Username Spoof",
	Func = function()
		applyUsernameSpoof(Options.UsernameSpoof.Value)
		Library:Notify("Username spoof refreshed")
	end,
})

MiscGroup:AddToggle("Noclip", {
	Text = "Noclip",
	Default = false,
	Tooltip = "Walk through walls",
})

Toggles.Noclip:OnChanged(function(enabled)
	if noclipConn then noclipConn:Disconnect() noclipConn = nil end
	if enabled then
		noclipConn = RunService.Stepped:Connect(function()
			if Library.Unloaded then return end
			local char = LocalPlayer.Character
			if not char then return end
			for _, p in ipairs(char:GetDescendants()) do
				if p:IsA("BasePart") then p.CanCollide = false end
			end
		end)
	else
		local char = LocalPlayer.Character
		if char then
			for _, p in ipairs(char:GetDescendants()) do
				if p:IsA("BasePart") then p.CanCollide = true end
			end
		end
	end
end)

MiscGroup:AddToggle("InfiniteJump", {
	Text = "Infinite Jump",
	Default = false,
})

UserInputService.JumpRequest:Connect(function()
	if Toggles.InfiniteJump and Toggles.InfiniteJump.Value then
		local char = LocalPlayer.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then hum:ChangeState(Enum.HumanoidStateType.Jumping) end
	end
end)

-- ============================
-- OVR SPOOF TAB
-- ============================

local function findPlayerBanner()
	local char = LocalPlayer.Character
	if char then
		local banner = char:FindFirstChild("PlayerBanner", true)
		if banner then return banner end

		for _, child in ipairs({ "LegendRep", "RookieRep" }) do
			local rep = char:FindFirstChild(child, true)
			if rep then
				local p = rep.Parent
				while p and p ~= char do
					if p:FindFirstChild("OvrBackground", true) then return p end
					p = p.Parent
				end
				return rep.Parent
			end
		end
	end

	for _, gui in ipairs(LocalPlayer.PlayerGui:GetDescendants()) do
		if gui.Name == "PlayerBanner" then return gui end
	end

	local inWorkspace = workspace:FindFirstChild(LocalPlayer.Name)
	if inWorkspace then
		return inWorkspace:FindFirstChild("PlayerBanner", true)
	end

	return nil
end

local repNamesToHide = { "RookieRep", "ProRep", "SuperstarRep", "EliteRep" }

local function deepFind(parent, name)
	for _, d in ipairs(parent:GetDescendants()) do
		if d.Name == name then return d end
	end
	return nil
end

local function applyOvrSpoof()
	local banner = findPlayerBanner()
	if not banner then return end
	pcall(function()
		local legendRep = banner:FindFirstChild("LegendRep") or deepFind(banner, "LegendRep")
		for _, name in ipairs(repNamesToHide) do
			local rep = banner:FindFirstChild(name) or deepFind(banner, name)
			if rep and rep:IsA("GuiObject") then rep.Visible = false end
		end
		if legendRep and legendRep:IsA("GuiObject") then legendRep.Visible = true end

		local ovrBg = banner:FindFirstChild("OvrBackground") or deepFind(banner, "OvrBackground")
		if ovrBg then
			local ovrStroke = ovrBg:FindFirstChild("OvrStroke") or deepFind(ovrBg, "OvrStroke")
			if ovrStroke then
				local overall = ovrStroke:FindFirstChild("Overall") or deepFind(ovrStroke, "Overall")
				if overall and (overall:IsA("TextLabel") or overall:IsA("TextBox")) then
					overall.Text = "99"
				end
			end
		end
	end)
end

local OvrSpoofGroup = Tabs["OVR Spoof"]:AddLeftGroupbox("Overall Spoof")

OvrSpoofGroup:AddToggle("OvrSpoofEnabled", {
	Text = "OVR Spoof",
	Default = false,
	Tooltip = "Show LegendRep, hide Rookie/Pro/Superstar/Elite Rep, set Overall to 99",
})

local function updateOvrSpoofLoop()
	if ovrSpoofLoopConn then ovrSpoofLoopConn:Disconnect() ovrSpoofLoopConn = nil end
	if Toggles.OvrSpoofEnabled and Toggles.OvrSpoofEnabled.Value then
		ovrSpoofLoopConn = RunService.Heartbeat:Connect(function()
			if Library.Unloaded or not Toggles.OvrSpoofEnabled.Value then return end
			applyOvrSpoof()
		end)
	end
end

local function scheduleOvrSpoofRetries()
	if not (Toggles.OvrSpoofEnabled and Toggles.OvrSpoofEnabled.Value) then return end
	for _, delay in ipairs({ 0, 0.5, 1, 2 }) do
		task.delay(delay, function()
			if Library.Unloaded or not Toggles.OvrSpoofEnabled.Value then return end
			applyOvrSpoof()
		end)
	end
end

Toggles.OvrSpoofEnabled:OnChanged(function(enabled)
	if enabled then
		applyOvrSpoof()
		scheduleOvrSpoofRetries()
	end
	updateOvrSpoofLoop()
end)

-- ============================
-- CREDITS TAB
-- ============================

local CreditsGroup = Tabs.Credits:AddLeftGroupbox("evilware Credits")
CreditsGroup:AddLabel("evilware - basketball cheats & movement")
CreditsGroup:AddDivider()
CreditsGroup:AddLabel("Main Dev: 6vi1")
CreditsGroup:AddLabel("Main Dev: vamp")
CreditsGroup:AddLabel("UI: Obsidian (LinoriaLib)")
CreditsGroup:AddLabel("Inspiration: hoops")
CreditsGroup:AddLabel("Testing: the streets")
CreditsGroup:AddLabel("Vibes: immaculate")
CreditsGroup:AddDivider()
CreditsGroup:AddLabel("Special thanks to everyone who uses this")
CreditsGroup:AddLabel("— 6vi1 / vamp")

-- ============================
-- CHARACTER RESPAWN HANDLER
-- ============================

LocalPlayer.CharacterAdded:Connect(function(char)
	Character = char
	Humanoid = char:WaitForChild("Humanoid")
	RootPart = char:WaitForChild("HumanoidRootPart")

	if Toggles.WalkspeedEnabled and Toggles.WalkspeedEnabled.Value then
		setupWalkspeedHook(char)
		Humanoid.WalkSpeed = Options.Walkspeed.Value
	end

	if Toggles.OvrSpoofEnabled and Toggles.OvrSpoofEnabled.Value then
		task.defer(function()
			applyOvrSpoof()
			scheduleOvrSpoofRetries()
		end)
	end

	if desyncActive then
		setDesyncActive(false)
	end
	destroyDesyncGhost()

	if Toggles.UnlockPersist and Toggles.UnlockPersist.Value then
		task.delay(0.8, function()
			if Library.Unloaded then return end
			reapplyWornUnlocks()
		end)
	end

	task.delay(1, function()
		if Library.Unloaded then return end
		if Options.FakeLogo and Options.FakeLogo.Value ~= "None" then
			applyFakeLogo(Options.FakeLogo.Value)
			setupFakeLogoLoop()
		end
	end)
end)

-- ============================
-- UNLOAD HANDLER
-- ============================

Library:OnUnload(function()
	if walkspeedLoopConnection then walkspeedLoopConnection:Disconnect() end
	for _, c in ipairs(walkspeedPropertyConnections) do pcall(function() c:Disconnect() end) end
	if greenVFXOurConn then greenVFXOurConn:Disconnect() end
	if roleLogoConn then roleLogoConn:Disconnect() end
	clearVampRoleLogo(LocalPlayer.Character)
	if silentVisionConnection then silentVisionConnection:Disconnect() end
	for _, c in ipairs(silentVisionInputConnections) do pcall(function() c:Disconnect() end) end
	if l3FireConnection then l3FireConnection:Disconnect() end
	if activeDribbleTween then activeDribbleTween:Cancel() end
	if noclipConn then noclipConn:Disconnect() end
	if ovrSpoofLoopConn then ovrSpoofLoopConn:Disconnect() end
	stopDesyncLoops()
	destroyDesyncGhost()
	if fpsBoostConn then fpsBoostConn:Disconnect() end
	if meterColorConn then meterColorConn:Disconnect() end
	if lightingSnapshot then restoreLightingBase() end
	pcall(function()
		settings().Rendering.QualityLevel = Enum.QualityLevel.Automatic
	end)
end)

-- ============================
-- UI SETTINGS
-- ============================

local MenuGroup = Tabs["UI Settings"]:AddLeftGroupbox("Menu")
MenuGroup:AddLabel("Menu bind"):AddKeyPicker("MenuKeybind", { Default = "RightShift", NoUI = true, Text = "Menu keybind" })
MenuGroup:AddButton("Unload", function() Library:Unload() end)
Library.ToggleKeybind = Options.MenuKeybind

ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetFolder("evilware")
SaveManager:SetIgnoreIndexes({ "MenuKeybind" })
SaveManager:BuildConfigSection(Tabs["UI Settings"])
ThemeManager:ApplyToTab(Tabs["UI Settings"])
SaveManager:LoadAutoloadConfig()

task.defer(updateOvrSpoofLoop)
task.defer(refreshUnlockDropdown)

print("evilware loaded | 6vi1 / vamp | v2.1")
