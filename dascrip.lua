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
local silentVisionBarPositionResetDone = false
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
local UNLOCK_CATEGORIES = { "Shirts", "Pants", "Hats", "Facewear", "Accessories", "Hairs", "Shoes", "FacePaint" }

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
	Text = "Silent Vision (V1)",
	Default = false,
	Tooltip = "L3=fire shot (controller). Block when bar in green: E (kb) or ButtonX/A (controller)",
})

CheatsGroup:AddInput("UsernameSpoof", {
	Default = "plugged",
	Text = "Username Spoofer",
	Placeholder = "plugged",
	Tooltip = "Type a name to display (default: plugged)",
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

local function fireAction(shoot)
	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	if not remotes then return end
	local server = remotes:FindFirstChild("Server")
	if not server then return end
	local action = server:FindFirstChild("Action")
	if not action then return end
	if shoot then
		action:FireServer({ Shoot = true, Type = "Shoot", HoldingQ = false, HoldingL1 = false })
	else
		action:FireServer({ Shoot = false, Type = "Shoot" })
	end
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
		if isShootInput(input) then silentVisionHolding = true end
	end))
	table.insert(silentVisionInputConnections, UserInputService.InputEnded:Connect(function(input)
		if isShootInput(input) then silentVisionHolding = false end
	end))
end

local function setupSilentVision()
	if silentVisionConnection then
		silentVisionConnection:Disconnect()
		silentVisionConnection = nil
	end
	setupSilentVisionInputTracking()

	if not Toggles.SilentVision.Value then
		silentVisionHolding = false
		silentVisionBarPositionResetDone = false
		return
	end

	silentVisionBarPositionResetDone = false
	local lastBlockTime = 0
	local lastHolding = false

	silentVisionConnection = RunService.Heartbeat:Connect(function()
		if Library.Unloaded or not Toggles.SilentVision.Value then return end

		local char = LocalPlayer.Character
		if not char then return end

		local shotMeter = char:FindFirstChild("ShotMeterUI", true)
		if not shotMeter or not shotMeter.Enabled then return end

		local newMeter = shotMeter:FindFirstChild("NewMeter")
		if not newMeter then return end

		local greenWindow = newMeter:FindFirstChild("NewMeter")
		local bar = newMeter:FindFirstChild("Bar") or newMeter:FindFirstChild("Bar", true) or shotMeter:FindFirstChild("Bar", true)
		if not greenWindow or not bar then return end

		if not silentVisionHolding then
			silentVisionBarPositionResetDone = false
			pcall(function()
				if bar:IsA("GuiObject") then
					bar.Position = UDim2.new(0.5, 0, 0.996999979, 0)
				end
			end)
			return
		end

		if not silentVisionBarPositionResetDone then
			silentVisionBarPositionResetDone = true
			return
		end

		local barPos   = bar.AbsolutePosition
		local barSize  = bar.AbsoluteSize
		local gwPos    = greenWindow.AbsolutePosition
		local gwSize   = greenWindow.AbsoluteSize

		local overlaps = not (
			(barPos.X + barSize.X) < gwPos.X or
			barPos.X > (gwPos.X + gwSize.X) or
			(barPos.Y + barSize.Y) < gwPos.Y or
			barPos.Y > (gwPos.Y + gwSize.Y)
		)

		if overlaps and (not lastHolding or tick() - lastBlockTime > 0.15) then
			lastHolding = true
			lastBlockTime = tick()
			fireAction(false)
		end
	end)
end

Toggles.SilentVision:OnChanged(setupSilentVision)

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

local function getSlotInventory(data)
	data = data or _G.PlayerData
	if type(data) ~= "table" or type(data.Slots) ~= "table" then
		return nil
	end
	local slot = data.Slots[tostring(data.CurrentSlot)] or data.Slots[data.CurrentSlot]
	return slot and slot.Inventory or nil
end

local function injectOwnedIntoData(data)
	local inv = getSlotInventory(data)
	if not inv then return 0 end
	local stamped = 0
	for folderName, dataKey in pairs(INV_DATA_KEY) do
		local folder = getUnlockFolder(folderName)
		local bucket = inv[dataKey] or inv[folderName]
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
			local eq = spoofedEquipped[folderName] or spoofedEquipped[dataKey]
			if eq then
				bucket.Equipped = eq
			end
		end
	end
	return stamped
end

local function currentInventoryCategory()
	local ok, name = pcall(function()
		local gui = LocalPlayer.PlayerGui:FindFirstChild("InventoryGUI")
		local frame = gui and gui:FindFirstChild("Inventory") and gui.Inventory:FindFirstChild("Frame")
		local header = frame and frame:FindFirstChild("Header")
		return header and header.Text or nil
	end)
	if ok and type(name) == "string" and name ~= "" and INV_DATA_KEY[name] then
		return name
	end
	return "Shirts"
end

local function refreshInventoryUi(category)
	category = category or currentInventoryCategory()
	if type(_G.AddItems) == "function" then
		pcall(_G.AddItems, category)
	end
end

local function openGameInventory()
	local gui = LocalPlayer.PlayerGui:FindFirstChild("InventoryGUI")
	if not gui then
		Library:Notify("InventoryGUI not loaded yet")
		return
	end
	if gui:IsA("LayerCollector") then
		gui.Enabled = true
	end
end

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
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", category)
	clone.Parent = char
end

local function applyAccessory(char, category, src)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	if category == "Hats" or category == "Hairs" or category == "Facewear" then
		clearUnlockTagged(char, category)
		-- also strip same accessory type already on the character
		for _, acc in ipairs(char:GetChildren()) do
			if acc:IsA("Accessory") then
				local aType = acc.AccessoryType
				if category == "Hats" and (aType == Enum.AccessoryType.Hat or aType == Enum.AccessoryType.Hair) then
					-- keep hair if we are swapping hats only
				end
			end
		end
	end
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", category)
	pcall(function()
		hum:AddAccessory(clone)
	end)
	if not clone.Parent then
		clone.Parent = char
	end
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

local function applyShoes(char, src)
	clearUnlockTagged(char, "Shoes")
	local clone = src:Clone()
	clone:SetAttribute("VampUnlock", "Shoes")
	clone.CanCollide = false
	clone.Massless = true
	clone.Parent = char

	local motor = clone:FindFirstChildOfClass("Motor6D")
	local left = char:FindFirstChild("LeftFoot")
	local right = char:FindFirstChild("RightFoot")
	local lower = char:FindFirstChild("LowerTorso")
	local attach = left or right or lower
	if motor and attach then
		motor.Part0 = attach
		motor.Part1 = clone
	elseif attach then
		local weld = Instance.new("Weld")
		weld.Part0 = attach
		weld.Part1 = clone
		weld.C0 = CFrame.new()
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
		if src:IsA("Shirt") or src:IsA("Pants") then
			applyShirtOrPants(char, category, src)
		elseif src:IsA("Accessory") then
			applyAccessory(char, category, src)
		elseif src:IsA("Decal") then
			applyFacePaint(char, src)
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
	spoofedEquipped[wearCat] = asset
	spoofedEquipped[category] = asset
	local inv = getSlotInventory()
	local dataKey = INV_DATA_KEY[wearCat] or category
	if inv and type(inv[dataKey]) == "table" then
		inv[dataKey].Equipped = asset
	end
	wearUnlockItem(wearCat, asset, true)
end

local function wrapAddItems()
	if addItemsWrapped then return end
	if type(_G.AddItems) ~= "function" then return end
	local original = _G.AddItems
	_G.AddItems = function(category)
		if inventoryUnlockOn then
			injectOwnedIntoData(_G.PlayerData)
		end
		return original(category)
	end
	addItemsWrapped = true
end

local function installInventoryHooks()
	if inventoryHooksInstalled then return end
	inventoryHooksInstalled = true

	local remotes = ReplicatedStorage:FindFirstChild("Remotes")
	local inventoryRemote = remotes and remotes:FindFirstChild("Server") and remotes.Server:FindFirstChild("Inventory")
	local getData = ReplicatedStorage:FindFirstChild("GetData")

	local function shouldIntercept(self)
		return inventoryUnlockOn and typeof(self) == "Instance"
	end

	pcall(function()
		if typeof(hookmetamethod) ~= "function" or typeof(getnamecallmethod) ~= "function" then
			return
		end
		local old
		local handler = function(self, ...)
			local method = getnamecallmethod()
			if shouldIntercept(self) then
				if inventoryRemote and self == inventoryRemote and method == "FireServer" then
					handleInventoryEquipPayload((...))
				elseif getData and self == getData and method == "InvokeServer" then
					local result = old(self, ...)
					if inventoryUnlockOn and typeof(result) == "table" then
						injectOwnedIntoData(result)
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
	if on then
		if type(_G.PlayerData) ~= "table" then
			pcall(function()
				_G.PlayerData = ReplicatedStorage:WaitForChild("GetData"):InvokeServer()
			end)
		end
		local stamped = injectOwnedIntoData(_G.PlayerData)
		refreshInventoryUi()
		Library:Notify("Inventory unlocked — open Inventory and equip. Stamped " .. tostring(stamped) .. " items")
	else
		Library:Notify("Inventory unlock off. Reopen inventory to see real owned items.")
	end
end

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
UnlockGroup:AddLabel("Dumps every cosmetic into your real inventory as Owned.")
UnlockGroup:AddLabel("Then equip them from the game inventory like normal.")
UnlockGroup:AddToggle("InventoryUnlock", {
	Text = "Unlock All In Inventory",
	Default = false,
	Tooltip = "Spoofs Owned on _G.PlayerData so AddItems lists everything",
})
UnlockGroup:AddToggle("UnlockPersist", {
	Text = "Reapply worn items on respawn",
	Default = true,
})
UnlockGroup:AddButton({
	Text = "Open Game Inventory",
	Func = function()
		if not inventoryUnlockOn then
			setInventoryUnlock(true)
			if Toggles.InventoryUnlock then
				pcall(function() Toggles.InventoryUnlock:SetValue(true) end)
			end
		else
			injectOwnedIntoData(_G.PlayerData)
		end
		openGameInventory()
		task.defer(function()
			refreshInventoryUi("Shirts")
		end)
	end,
})
UnlockGroup:AddButton({
	Text = "Refresh Inventory List",
	Func = function()
		injectOwnedIntoData(_G.PlayerData)
		refreshInventoryUi()
		Library:Notify("Refreshed " .. currentInventoryCategory())
	end,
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
end)

-- ============================
-- UNLOAD HANDLER
-- ============================

Library:OnUnload(function()
	if walkspeedLoopConnection then walkspeedLoopConnection:Disconnect() end
	for _, c in ipairs(walkspeedPropertyConnections) do pcall(function() c:Disconnect() end) end
	if silentVisionConnection then silentVisionConnection:Disconnect() end
	for _, c in ipairs(silentVisionInputConnections) do pcall(function() c:Disconnect() end) end
	if l3FireConnection then l3FireConnection:Disconnect() end
	if activeDribbleTween then activeDribbleTween:Cancel() end
	if noclipConn then noclipConn:Disconnect() end
	if ovrSpoofLoopConn then ovrSpoofLoopConn:Disconnect() end
	stopDesyncLoops()
	destroyDesyncGhost()
	if fpsBoostConn then fpsBoostConn:Disconnect() end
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
