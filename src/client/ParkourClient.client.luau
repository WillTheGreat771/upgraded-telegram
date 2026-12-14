--!strict
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local StarterGui = game:GetService("StarterGui")
local SoundService = game:GetService("SoundService")
local TextChatService = game:GetService("TextChatService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))
local BSLLightingSetup = require(ReplicatedStorage:WaitForChild("BSLLightingSetup"))
local ParkourUI = require(script.Parent:WaitForChild("ParkourUI"))
local ViewmodelController = require(script.Parent:WaitForChild("ViewmodelController"))

local remotes = ReplicatedStorage:WaitForChild("ParkourRemotes")
local ResetToCheckpoint = remotes:WaitForChild("ResetToCheckpoint") :: RemoteEvent
local CheckpointEvent = remotes:WaitForChild("CheckpointEvent") :: RemoteEvent
local ProfileSync = remotes:WaitForChild("ProfileSync") :: RemoteEvent
local RescuePromptEvent = remotes:WaitForChild("RescuePromptEvent") :: RemoteEvent
local ServerBroadcast = remotes:WaitForChild("ServerBroadcast") :: RemoteEvent
local ShopAction = remotes:WaitForChild("ShopAction") :: RemoteFunction
local RebirthRequest = remotes:WaitForChild("RebirthRequest") :: RemoteFunction
local RequestRescue = remotes:WaitForChild("RequestRescue") :: RemoteFunction

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

-- Clean default HUD (no hearts / health bar, no default backpack clutter, zero crosshair)
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Health, false)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
end)
UserInputService.MouseIconEnabled = false
player.CameraMode = Enum.CameraMode.LockFirstPerson

-- Index Parkour Lights once for ultra-fast distance culling & shader scaling
type LightEntry = { part: BasePart, light: PointLight, base: number, range: number, seed: number, isFire: boolean, pos: Vector3 }
local allLights: { LightEntry } = {}
do
	local lightsRoot = workspace:FindFirstChild("ParkourLights")
	if lightsRoot then
		for i, desc in ipairs(lightsRoot:GetDescendants()) do
			if desc:IsA("PointLight") and desc.Parent and desc.Parent:IsA("BasePart") then
				local p = desc.Parent :: BasePart
				local baseBr = desc.Brightness > 0 and desc.Brightness or 1.4
				local isFire = string.find(p.Name, "Campfire") ~= nil
				if not isFire then
					desc.Enabled = false
					desc.Shadows = false
				end
				table.insert(allLights, {
					part = p,
					light = desc,
					base = baseBr,
					range = desc.Range > 0 and desc.Range or 18,
					seed = i * 1.73,
					isFire = isFire,
					pos = p.Position,
				})
			end
		end
	end
end

-- Index Fast Collision Subfolders (7 Slime parts, 69 Ladders)
local collisionsRoot = workspace:FindFirstChild("ParkourCollisions")
local slimeFolder = collisionsRoot and collisionsRoot:FindFirstChild("Slime")
local laddersFolder = collisionsRoot and collisionsRoot:FindFirstChild("Ladders")

local slimeParams = RaycastParams.new()
slimeParams.FilterType = Enum.RaycastFilterType.Include
slimeParams.FilterDescendantsInstances = slimeFolder and { slimeFolder } or {}

local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = collisionsRoot and { collisionsRoot } or {}

local ladderParams = RaycastParams.new()
ladderParams.FilterType = Enum.RaycastFilterType.Include
ladderParams.FilterDescendantsInstances = laddersFolder and { laddersFolder } or {}

-- Smooth Player-Attached Warm Torch Glow Refs + Jump Assist + Snowfall Anchor
local currentInnerGlow: PointLight? = nil
local currentOuterAura: PointLight? = nil
local lastJumpAt = 0
local lastGroundedAt = 0
local jumpBufferUntil = 0
local jumpedSinceGrounded = false
local lastAppliedAltT = -999
local lastAppliedQ01 = -999
local lastAppliedShaderId = ""

local snowAnchor = Instance.new("Part")
snowAnchor.Name = "ClientSnowEmitter"
snowAnchor.Anchored = true
snowAnchor.CanCollide = false
snowAnchor.CanQuery = false
snowAnchor.CanTouch = false
snowAnchor.Transparency = 1
snowAnchor.Size = Vector3.new(88, 2, 88)
snowAnchor.Parent = workspace

local snowParticles = Instance.new("ParticleEmitter")
snowParticles.Texture = ParkourConfig.SNOWFLAKE_TEXTURE
snowParticles.Color = ColorSequence.new(Color3.fromRGB(244, 250, 255))
snowParticles.Transparency = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.9),
	NumberSequenceKeypoint.new(0.2, 0.18),
	NumberSequenceKeypoint.new(0.82, 0.25),
	NumberSequenceKeypoint.new(1, 1),
})
snowParticles.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.28),
	NumberSequenceKeypoint.new(1, 0.14),
})
snowParticles.Rotation = NumberRange.new(0, 360)
snowParticles.RotSpeed = NumberRange.new(-45, 45)
snowParticles.Speed = NumberRange.new(5, 8)
snowParticles.Lifetime = NumberRange.new(5.0, 7.5)
snowParticles.Acceleration = Vector3.new(1.4, -3.6, 0.9)
snowParticles.EmissionDirection = Enum.NormalId.Bottom
snowParticles.SpreadAngle = Vector2.new(22, 22)
snowParticles.Rate = 48
snowParticles.Parent = snowAnchor

local jumpAnchor = Instance.new("Part")
jumpAnchor.Name = "ClientJumpParticles"
jumpAnchor.Anchored = true
jumpAnchor.CanCollide = false
jumpAnchor.CanQuery = false
jumpAnchor.CanTouch = false
jumpAnchor.Transparency = 1
jumpAnchor.Size = Vector3.new(2.2, 0.2, 2.2)
jumpAnchor.Parent = workspace

local jumpEmitter = Instance.new("ParticleEmitter")
jumpEmitter.Texture = ParkourConfig.BLOCK_PARTICLE_TEXTURE
jumpEmitter.Size = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.18),
	NumberSequenceKeypoint.new(0.7, 0.14),
	NumberSequenceKeypoint.new(1, 0),
})
jumpEmitter.Speed = NumberRange.new(3, 6.5)
jumpEmitter.Lifetime = NumberRange.new(0.25, 0.45)
jumpEmitter.Acceleration = Vector3.new(0, -18, 0)
jumpEmitter.SpreadAngle = Vector2.new(65, 65)
jumpEmitter.Rate = 0
jumpEmitter.Parent = jumpAnchor

-- Shader Lookup
local shaderById: { [string]: any } = {}
for _, sh in ipairs(ParkourConfig.SHADERS) do
	shaderById[sh.id] = sh
end
local packById: { [string]: any } = {}
for _, pk in ipairs(ParkourConfig.MUSIC_PACKS) do
	packById[pk.id] = pk
end

local activeShader = shaderById["bsl_afternoon"] or ParkourConfig.SHADERS[1]
local activePackId = "starter_chill"
local lanternMultiplier = 1.0

-- Modal Cursor Unlock Helper Button (guarantees mouse unlocks reliably over FirstPersonLock)
local unlockGui = Instance.new("ScreenGui")
unlockGui.Name = "ParkourCursorUnlocker"
unlockGui.ResetOnSpawn = false
unlockGui.DisplayOrder = 1
unlockGui.Parent = player:WaitForChild("PlayerGui")
local modalUnlockBtn = Instance.new("TextButton")
modalUnlockBtn.Size = UDim2.fromOffset(1, 1)
modalUnlockBtn.BackgroundTransparency = 1
modalUnlockBtn.Text = ""
modalUnlockBtn.Modal = true
modalUnlockBtn.Visible = false
modalUnlockBtn.Parent = unlockGui

-- Forward UI Controller & Music State
local ui: any = nil
local altCursorFree = false
local isSprinting = true
local runStartClient = os.clock()
local runFinished = false
local finalElapsed = 0
local trackIdx = 1
local musicPaused = false

local musicSound = Instance.new("Sound")
musicSound.Name = "ParkourMusicPlayer"
musicSound.Volume = 0.45
musicSound.Looped = false
musicSound.Parent = SoundService

local function updateCursorLock()
	local modalOpen = ui and ui.isAnyPanelOpen() or false
	local unlocked = altCursorFree or modalOpen
	modalUnlockBtn.Visible = unlocked
	if unlocked then
		player.CameraMinZoomDistance = 0.5
		player.CameraMaxZoomDistance = 0.5
		player.CameraMode = Enum.CameraMode.Classic
		UserInputService.MouseBehavior = Enum.MouseBehavior.Default
		UserInputService.MouseIconEnabled = true
	else
		UserInputService.MouseIconEnabled = false
		player.CameraMode = Enum.CameraMode.LockFirstPerson
		UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	end
	if ui then
		ui.setMouseFreeIndicator(altCursorFree)
	end
end

local function isCursorFree(): boolean
	local modalOpen = ui and ui.isAnyPanelOpen() or false
	return altCursorFree or modalOpen
end

ViewmodelController.bind(isCursorFree)

local function playCurrentTrack(announceBubble: boolean?)
	local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
	if not pack or #pack.tracks == 0 then return end
	if trackIdx > #pack.tracks or trackIdx < 1 then trackIdx = 1 end
	local tr = pack.tracks[trackIdx]
	musicSound.SoundId = tr.assetId
	musicSound.TimePosition = 0
	if not musicPaused then
		musicSound:Play()
	end
	if ui and announceBubble then
		ui.popAvatarBubble(player.UserId, "♫ Now Playing: " .. tr.title, Color3.fromRGB(110, 206, 255))
	end
end

musicSound.Ended:Connect(function()
	local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
	trackIdx = (trackIdx % #pack.tracks) + 1
	playCurrentTrack(true)
end)

-- Instantiate Clean Hand-Crafted UI
ui = ParkourUI.create({
	onShopAction = function(action: string, arg: any)
		local ok, res = pcall(function()
			return ShopAction:InvokeServer(action, arg)
		end)
		return ok and res or { ok = false, reason = "Request failed" }
	end,
	onRebirth = function()
		local ok, res = pcall(function()
			return RebirthRequest:InvokeServer()
		end)
		return ok and res or { ok = false, reason = "Failed" }
	end,
	onRequestRescue = function()
		local ok, res = pcall(function()
			return RequestRescue:InvokeServer()
		end)
		return ok and res or { ok = false, reason = "Failed" }
	end,
	onResetCheckpoint = function(mode: string)
		ResetToCheckpoint:FireServer(mode)
	end,
	onTogglePlayPause = function()
		musicPaused = not musicPaused
		if musicPaused then
			musicSound:Pause()
		else
			if musicSound.SoundId == "" then
				playCurrentTrack(true)
			else
				musicSound:Resume()
			end
		end
	end,
	onNextTrack = function()
		local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
		trackIdx = (trackIdx % #pack.tracks) + 1
		musicPaused = false
		playCurrentTrack(true)
	end,
	onPrevTrack = function()
		local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
		trackIdx = ((trackIdx - 2) % #pack.tracks) + 1
		musicPaused = false
		playCurrentTrack(true)
	end,
	onSettingsChanged = function(st: ParkourUI.ClientSettings)
		UserInputService.MouseDeltaSensitivity = st.sensitivity
		musicSound.Volume = (st.musicVolume / 100) * 0.65
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum then
			isSprinting = st.autoSprint
			hum.JumpHeight = st.jumpAssist and 5.20 or ParkourConfig.JUMP_HEIGHT
			local sprintSpd = st.jumpAssist and 24.5 or ParkourConfig.SPRINT_WALK_SPEED
			local walkSpd = st.jumpAssist and 19.0 or ParkourConfig.BASE_WALK_SPEED
			hum.WalkSpeed = isSprinting and sprintSpd or walkSpd
			hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		end
	end,
	onPanelStateChanged = function(_anyOpen: boolean)
		updateCursorLock()
	end,
})

playCurrentTrack(false)

-- Apply Static / Dynamic Shader Preset via BSLLightingSetup
local function applyStaticShaderParams(sh: any, altT: number, quality01: number)
	lanternMultiplier = BSLLightingSetup.applyPreset(sh, altT, quality01, ParkourConfig)
end

-- Sync Profile & Events
ProfileSync.OnClientEvent:Connect(function(payload: { [string]: any })
	ui.applyProfile(payload)
	if payload.equippedShader and shaderById[payload.equippedShader] then
		activeShader = shaderById[payload.equippedShader]
		lastAppliedShaderId = ""
	end
	if payload.equippedPack and payload.equippedPack ~= activePackId then
		activePackId = payload.equippedPack
		trackIdx = 1
		playCurrentTrack(true)
	end
end)

CheckpointEvent.OnClientEvent:Connect(function(info: { [string]: any })
	if info.restart then
		runStartClient = os.clock()
		runFinished = false
		ui.setWrongWay(false)
		ui.hideRescueOffer()
		ui.showToast(info.rebirths and string.format("REBIRTH #%d ACTIVE (%.1fx Coins)!", info.rebirths, info.coinMult or 1) or "Run Restarted at Start!", Color3.fromRGB(115, 230, 255))
	elseif info.locked then
		ui.showToast(string.format("Checkpoint %d ignored — Stage %d stays locked!", info.hitStage, info.currentStage), Color3.fromRGB(255, 195, 115))
	elseif info.finished then
		runFinished = true
		finalElapsed = info.elapsed or (os.clock() - runStartClient)
		ui.showToast(string.format("SUMMIT! %s (+%d Coins)%s", info.timeStr or "", info.coinsAwarded or 0, info.isNewBest and " ★ NEW BEST!" or ""), Color3.fromRGB(98, 240, 148))
	elseif info.label then
		ui.showToast(string.format("%s Unlocked! (+%d Coins)", info.label, info.coinsAwarded or 0), Color3.fromRGB(255, 224, 96))
	end
end)

RescuePromptEvent.OnClientEvent:Connect(function(info: { [string]: any })
	ui.triggerDeathVignette()
	ui.showRescueOffer(info.cost or 5, info.fallCount or 3)
end)

ServerBroadcast.OnClientEvent:Connect(function(info: { [string]: any })
	if info and info.text then
		ui.showBroadcast(info.text, info.kind == "Winner" and Color3.fromRGB(98, 248, 150) or Color3.fromRGB(255, 212, 92))
	end
end)

-- Chat Listener -> Pop Bubble Beside Player's Avatar on Progress Bar
pcall(function()
	TextChatService.MessageReceived:Connect(function(msg: TextChatMessage)
		local src = msg.TextSource
		if src and msg.Text and msg.Text ~= "" then
			ui.popAvatarBubble(src.UserId, msg.Text)
		end
	end)
end)

-- Keyboard Input Handling
UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.LeftAlt then
		altCursorFree = not altCursorFree
		updateCursorLock()
		return
	end
	if input.KeyCode == Enum.KeyCode.Escape and ui.isAnyPanelOpen() then
		ui.closeAllPanels()
		return
	end
	if gameProcessed then return end

	local kc = input.KeyCode
	if kc == Enum.KeyCode.LeftShift or kc == Enum.KeyCode.RightShift then
		local st = ui.getSettings()
		if not st.autoSprint then
			isSprinting = true
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum.WalkSpeed = st.jumpAssist and 24.5 or ParkourConfig.SPRINT_WALK_SPEED end
		end
	elseif kc == Enum.KeyCode.R then
		ResetToCheckpoint:FireServer("Checkpoint")
	elseif kc == Enum.KeyCode.Backspace then
		ResetToCheckpoint:FireServer("Restart")
	elseif kc == Enum.KeyCode.G then
		ui.togglePanel("Shop")
	elseif kc == Enum.KeyCode.Z then
		ui.togglePanel("Inventory")
	elseif kc == Enum.KeyCode.Q then
		ui.togglePanel("Quests")
	elseif kc == Enum.KeyCode.K then
		ui.togglePanel("Codes")
	elseif kc == Enum.KeyCode.O then
		ui.togglePanel("Settings")
	elseif kc == Enum.KeyCode.M then
		musicPaused = not musicPaused
		if musicPaused then musicSound:Pause() else musicSound:Resume() end
	elseif kc == Enum.KeyCode.N then
		local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
		trackIdx = (trackIdx % #pack.tracks) + 1
		musicPaused = false
		playCurrentTrack(true)
	elseif kc == Enum.KeyCode.B then
		local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
		trackIdx = ((trackIdx - 2) % #pack.tracks) + 1
		musicPaused = false
		playCurrentTrack(true)
	end
end)

UserInputService.InputEnded:Connect(function(input: InputObject)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		local st = ui.getSettings()
		if not st.autoSprint then
			isSprinting = false
			local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			if hum then hum.WalkSpeed = st.jumpAssist and 19.0 or ParkourConfig.BASE_WALK_SPEED end
		end
	end
end)

-- Character Appearance & Viewmodel Sync (delegated to ViewmodelController)

local function registerCharDescendant(desc: Instance)
	if desc:IsA("BasePart") then
		desc.LocalTransparencyModifier = 1
	elseif desc:FindFirstAncestorOfClass("Accessory") then
		if desc:IsA("ParticleEmitter") or desc:IsA("Sparkles") or desc:IsA("Fire") or desc:IsA("Trail") or desc:IsA("Beam") then
			desc.Enabled = false
		end
	end
end

local function emitJumpParticles(char: Model)
	local hrp = char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return end
	local hit = workspace:Raycast(hrp.Position, Vector3.new(0, -4.5, 0), groundParams)
	local col = Color3.fromRGB(232, 244, 255)
	if hit and hit.Instance and hit.Instance:IsA("BasePart") then
		col = hit.Instance.Color
	end
	jumpEmitter.Color = ColorSequence.new(col)
	jumpAnchor.CFrame = CFrame.new(hrp.Position - Vector3.new(0, 2.75, 0))
	jumpEmitter:Emit(6)
end

local function performAssistedJump(hum: Humanoid, hrp: BasePart, char: Model, now: number)
	lastJumpAt = now
	jumpBufferUntil = 0
	jumpedSinceGrounded = true
	local curV = hrp.AssemblyLinearVelocity
	local jVel = math.sqrt(2 * workspace.Gravity * hum.JumpHeight)
	hrp.AssemblyLinearVelocity = Vector3.new(curV.X, math.max(curV.Y, jVel), curV.Z)
	hum:ChangeState(Enum.HumanoidStateType.Jumping)
	emitJumpParticles(char)
end

UserInputService.JumpRequest:Connect(function()
	local st = ui and ui.getSettings()
	if not st or not st.jumpAssist then return end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
	if not char or not hum or not hrp or hum.Health <= 0 then return end
	if hum:GetState() == Enum.HumanoidStateType.Climbing then return end

	local now = os.clock()
	jumpBufferUntil = now + 0.18
	if (not jumpedSinceGrounded) and ((now - lastGroundedAt) <= 0.18) and ((now - lastJumpAt) >= 0.16) then
		performAssistedJump(hum, hrp, char, now)
	end
end)

local function onCharacterAdded(char: Model)
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local hrp = char:WaitForChild("HumanoidRootPart") :: BasePart
	local st = ui.getSettings()
	hum.UseJumpPower = false
	hum.JumpHeight = st.jumpAssist and 5.20 or ParkourConfig.JUMP_HEIGHT
	local sprintSpd = st.jumpAssist and 24.5 or ParkourConfig.SPRINT_WALK_SPEED
	local walkSpd = st.jumpAssist and 19.0 or ParkourConfig.BASE_WALK_SPEED
	hum.WalkSpeed = st.autoSprint and sprintSpd or walkSpd
	hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
	lastJumpAt = 0
	lastGroundedAt = os.clock()
	jumpBufferUntil = 0
	jumpedSinceGrounded = false

	for _, desc in ipairs(char:GetDescendants()) do
		registerCharDescendant(desc)
	end
	char.DescendantAdded:Connect(registerCharDescendant)
	char.ChildAdded:Connect(function(ch)
		if ch:IsA("Tool") or ch:IsA("BodyColors") or ch.Name == "RightHand" or ch.Name == "RightUpperArm" then
			ViewmodelController.syncCharacter(char)
		end
	end)
	char.ChildRemoved:Connect(function(ch)
		if ch:IsA("Tool") then
			ViewmodelController.syncCharacter(char)
		end
	end)

	task.delay(0.15, function()
		if char.Parent then
			ViewmodelController.syncCharacter(char)
		end
	end)

	hum.StateChanged:Connect(function(_oldState, newState)
		if newState == Enum.HumanoidStateType.Jumping then
			lastJumpAt = os.clock()
			jumpedSinceGrounded = true
			jumpBufferUntil = 0
			emitJumpParticles(char)
		elseif newState == Enum.HumanoidStateType.Landed then
			local nowT = os.clock()
			lastGroundedAt = nowT
			jumpedSinceGrounded = false
			emitJumpParticles(char)
			if ui.getSettings().jumpAssist and nowT <= jumpBufferUntil and (nowT - lastJumpAt) >= 0.16 then
				performAssistedJump(hum, hrp, char, nowT)
			end
		end
	end)
	local existingGlow = hrp:FindFirstChild("PlayerTorchGlowAttachment")
	if existingGlow then
		existingGlow:Destroy()
	end

	local glowAtt = Instance.new("Attachment")
	glowAtt.Name = "PlayerTorchGlowAttachment"
	glowAtt.Position = Vector3.new(0, 0.9, -0.35)
	glowAtt.Parent = hrp

	local innerGlow = Instance.new("PointLight")
	innerGlow.Name = "InnerTorchGlow"
	innerGlow.Color = Color3.fromRGB(255, 206, 142)
	innerGlow.Range = 26
	innerGlow.Brightness = 1.15
	innerGlow.Shadows = false
	innerGlow.Parent = glowAtt

	local outerAura = Instance.new("PointLight")
	outerAura.Name = "OuterAmbientAura"
	outerAura.Color = Color3.fromRGB(255, 222, 174)
	outerAura.Range = 46
	outerAura.Brightness = 0.32
	outerAura.Shadows = false
	outerAura.Parent = glowAtt

	currentInnerGlow = innerGlow
	currentOuterAura = outerAura
end

player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	task.spawn(onCharacterAdded, player.Character)
end

-- Dynamic Heart of Engine: Motion Blur, Climbing, Slime, Snowfall, Lights, FPS, Progress
local cpByStage: { [number]: ParkourConfig.CheckpointDef } = {}
for _, cp in ipairs(ParkourConfig.CHECKPOINTS) do cpByStage[cp.stage] = cp end

local lastLookVec = camera.CFrame.LookVector
local peakFallY = 0
local lastSlimeBounce = 0
local wrongWayAccum = 0
local fpsCounter = 0
local fpsTimer = 0
local measuredFPS = 60

local telemetryTick = 0
local lightTick = 0
local progressTick = 0
local otherVisTick = 0
local shaderTick = 0
local activeLightSet: { [PointLight]: boolean } = {}
local motionBlur = Lighting:FindFirstChild("ParkourMotionBlur") :: BlurEffect?

local stagePeakY = 0
local lastSeenStage = -1

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	local st = ui.getSettings()
	local quality01 = math.clamp(st.quality / 100, 0, 1)
	if player:GetAttribute("GraphicsQuality") ~= quality01 then
		player:SetAttribute("GraphicsQuality", quality01)
	end

	-- 1. Live FPS Meter
	fpsCounter += 1
	fpsTimer += dt
	if fpsTimer >= 0.4 then
		measuredFPS = math.round(fpsCounter / fpsTimer)
		fpsCounter = 0
		fpsTimer = 0
	end

	local char = player.Character
	local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local camCF = camera.CFrame
	local camPos = camCF.Position

	-- 2. Dynamic Velocity-Driven Motion Blur + Smooth Sprint FOV
	local lookVec = camCF.LookVector
	local angDelta = math.acos(math.clamp(lookVec:Dot(lastLookVec), -1, 1)) / math.max(dt, 0.004)
	lastLookVec = lookVec

	local speedMag = hrp and hrp.AssemblyLinearVelocity.Magnitude or 0
	local isMoving = hum and hum.MoveDirection.Magnitude > 0.1
	local targetFov = st.fov + ((isMoving and isSprinting) and (ParkourConfig.SPRINT_FOV_BOOST or 7) or 0)
	camera.FieldOfView += (targetFov - camera.FieldOfView) * math.min(1, dt * 12)

	if motionBlur then
		if st.motionBlur and quality01 >= 0.25 then
			local targetBlur = math.clamp((angDelta - 1.6) * 0.85 + math.max(0, speedMag - 26) * 0.09, 0, 5.5)
			motionBlur.Enabled = targetBlur > 0.15
			motionBlur.Size += (targetBlur - motionBlur.Size) * math.min(1, dt * 14)
		else
			motionBlur.Enabled = false
			motionBlur.Size = 0
		end
	end

	-- 3. Update Telemetry & Music Bar (~10 Hz to eliminate per-frame GUI churn)
	telemetryTick += dt
	if telemetryTick >= 0.10 then
		telemetryTick = 0
		local curStage0 = (player:GetAttribute("CurrentStage") :: number?) or 0
		if curStage0 ~= lastSeenStage then
			lastSeenStage = curStage0
			stagePeakY = hrp and hrp.Position.Y or (cpByStage[curStage0] and cpByStage[curStage0].pos.Y or 45)
		end
		local elapsed = runFinished and finalElapsed or (now - runStartClient)
		ui.updateTelemetry(measuredFPS, curStage0, elapsed)

		local pack = packById[activePackId] or ParkourConfig.MUSIC_PACKS[1]
		local tr = pack.tracks[trackIdx] or pack.tracks[1]
		if tr then
			local tLen = (musicSound.TimeLength > 0) and musicSound.TimeLength or tr.length
			local tPos = musicSound.TimePosition
			local pct = math.clamp(tPos / math.max(1, tLen), 0, 1)
			local tStr = string.format("%02d:%02d / %02d:%02d", math.floor(tPos / 60), math.floor(tPos % 60), math.floor(tLen / 60), math.floor(tLen % 60))
			ui.updateMusicBar(tr.title, pack.name, musicPaused, pct, tStr)
		end
	end
	local curStage = (player:GetAttribute("CurrentStage") :: number?) or 0

	-- 4. Intermittent Cadenced Snowfall Weather + Smooth Player-Attached Torch Glow
	snowAnchor.CFrame = CFrame.new(camPos + Vector3.new(0, 32, 0))
	local snowWave = ((now % 62) < 42)
	snowParticles.Enabled = st.snowfall and snowWave
	snowParticles.Rate = st.snowfall and (12 + quality01 * 48) or 0

	if currentInnerGlow and currentInnerGlow.Parent then
		local glowScale = (0.5 + 0.5 * quality01) * (1.0 + 0.03 * math.sin(now * 2.2))
		currentInnerGlow.Brightness = 1.15 * glowScale
		if currentOuterAura and currentOuterAura.Parent then
			currentOuterAura.Brightness = 0.32 * glowScale
		end
	end

	-- 5. Character Mechanics: Zero-Lag Jump Assist, Dynamic Air Control, Slime, Natural Tucked Ladder, Wrong Way
	if hrp and hum and hum.Health > 0 then
		local pos = hrp.Position
		if pos.Y > stagePeakY then stagePeakY = pos.Y end

		local curVel = hrp.AssemblyLinearVelocity
		local vy = curVel.Y
		local grounded = (hum.FloorMaterial ~= Enum.Material.Air)
		if not grounded and st.jumpAssist and vy <= 2.5 and vy >= -18 then
			local footHit = workspace:Raycast(pos, Vector3.new(0, -3.25, 0), groundParams)
			if footHit and footHit.Normal.Y > 0.55 then
				grounded = true
			end
		end

		if grounded and vy <= 2.5 then
			lastGroundedAt = now
			if (now - lastJumpAt) >= 0.12 then
				jumpedSinceGrounded = false
			end
			if st.jumpAssist and now <= jumpBufferUntil and (now - lastJumpAt) >= 0.16 then
				performAssistedJump(hum, hrp, char, now)
				vy = hrp.AssemblyLinearVelocity.Y
			end
		elseif st.jumpAssist and hum:GetState() ~= Enum.HumanoidStateType.Climbing and hum.MoveDirection.Magnitude > 0.05 then
			-- Subtle dynamic air-control responsiveness so tricky ledges feel easier without losing crisp feel
			local targetXZ = hum.MoveDirection * hum.WalkSpeed
			local curXZ = Vector3.new(curVel.X, 0, curVel.Z)
			local diff = targetXZ - curXZ
			local maxDelta = 14.0 * math.min(dt, 0.05)
			if diff.Magnitude > maxDelta and diff.Magnitude > 0.001 then
				diff = diff.Unit * maxDelta
			end
			hrp.AssemblyLinearVelocity = Vector3.new(curVel.X + diff.X, vy, curVel.Z + diff.Z)
		end

		-- Slime bounce (O(7) include raycast!)
		if vy < peakFallY then peakFallY = vy end
		if slimeFolder then
			local hit = workspace:Raycast(pos, Vector3.new(0, -4.1, 0), slimeParams)
			if hit then
				if (now - lastSlimeBounce) > 0.25 and vy <= 5 then
					lastSlimeBounce = now
					local bounceV = math.clamp(math.abs(peakFallY) * 0.85 + 22, 54, 118)
					local curV = hrp.AssemblyLinearVelocity
					hrp.AssemblyLinearVelocity = Vector3.new(curV.X, bounceV, curV.Z)
					peakFallY = 0
				end
			else
				peakFallY = 0
			end
		end

		-- Natural Tucked Ladder Alignment & Procedural Limb Motion
		local isClimbing = (hum:GetState() == Enum.HumanoidStateType.Climbing)
		if isClimbing and laddersFolder then
			local ladHit = workspace:Raycast(pos, camCF.LookVector * 4.0, ladderParams)
				or workspace:Raycast(pos, hrp.CFrame.LookVector * 4.0, ladderParams)
			if ladHit and ladHit.Instance then
				local nx = (ladHit.Instance:GetAttribute("WallNormalX") :: number?) or 0
				local nz = (ladHit.Instance:GetAttribute("WallNormalZ") :: number?) or 0
				if nx ~= 0 or nz ~= 0 then
					local lPos = ladHit.Instance.Position
					local targetXZ = Vector3.new(lPos.X + nx * 1.65, pos.Y, lPos.Z + nz * 1.65)
					local deltaXZ = Vector3.new(targetXZ.X - pos.X, 0, targetXZ.Z - pos.Z)
					if deltaXZ.Magnitude > 0.08 and deltaXZ.Magnitude < 3.5 then
						hrp.CFrame = hrp.CFrame + deltaXZ * math.min(1, dt * 10)
					end
				end
			end
		end

		-- Wrong-Way Detection (only when grounded significantly below current stage checkpoint or fallen way behind peak)
		local cpPos = cpByStage[curStage] and cpByStage[curStage].pos or Vector3.new(0, 45.5, 0)
		local wrongCond = (curStage > 0) and (hum.FloorMaterial ~= Enum.Material.Air) and (pos.Y < cpPos.Y - 12.0) and (pos.Y > ParkourConfig.VOID_RESET_Y + 6)
		if wrongCond then
			wrongWayAccum += dt
		else
			wrongWayAccum = math.max(0, wrongWayAccum - dt * 2)
		end
		ui.setWrongWay(wrongWayAccum >= 0.7)
	end

	-- 6. Periodic Shader Altitude Update (~10 Hz, skip redundant Lighting writes when steady)
	shaderTick += dt
	if shaderTick >= 0.10 then
		shaderTick = 0
		local altY = hrp and hrp.Position.Y or camPos.Y
		local altT = math.clamp((altY - ParkourConfig.PROGRESS_MIN_Y) / (ParkourConfig.PROGRESS_MAX_Y - ParkourConfig.PROGRESS_MIN_Y), 0, 1)
		if math.abs(altT - lastAppliedAltT) > 0.005 or math.abs(quality01 - lastAppliedQ01) > 0.01 or activeShader.id ~= lastAppliedShaderId then
			lastAppliedAltT = altT
			lastAppliedQ01 = quality01
			lastAppliedShaderId = activeShader.id
			applyStaticShaderParams(activeShader, altT, quality01)
		end
	end

	-- 7. Distance-Streamed Lights (~8 Hz, capped shadows for steady high FPS)
	lightTick += dt
	if lightTick >= 0.12 then
		lightTick = 0
		local maxLights = math.round(4 + quality01 * 12)
		local maxShadows = quality01 >= 0.75 and 2 or (quality01 >= 0.45 and 1 or 0)
		local nearby: { { entry: LightEntry, distSq: number } } = {}
		for _, rec in ipairs(allLights) do
			local dVec = rec.pos - camPos
			local dSq = dVec.X * dVec.X + dVec.Y * dVec.Y + dVec.Z * dVec.Z
			if dSq <= 7500 then
				table.insert(nearby, { entry = rec, distSq = dSq })
			elseif activeLightSet[rec.light] then
				rec.light.Enabled = false
				rec.light.Shadows = false
				activeLightSet[rec.light] = nil
			end
		end
		table.sort(nearby, function(a, b) return a.distSq < b.distSq end)

		local nextSet: { [PointLight]: boolean } = {}
		local lim = math.min(#nearby, maxLights)
		for i = 1, lim do
			local rec = nearby[i].entry
			local wave = rec.isFire
				and (0.86 + 0.16 * math.sin(now * 9.5 + rec.seed))
				or  (0.95 + 0.05 * math.sin(now * 3.0 + rec.seed))
			rec.light.Enabled = true
			rec.light.Shadows = (i <= maxShadows)
			rec.light.Brightness = rec.base * lanternMultiplier * wave
			nextSet[rec.light] = true
		end
		for lightObj, _ in pairs(activeLightSet) do
			if not nextSet[lightObj] then
				lightObj.Enabled = false
				lightObj.Shadows = false
			end
		end
		activeLightSet = nextSet
	end

	-- 8. Right-Side Vertical Progress Bar Update (~8 Hz)
	progressTick += dt
	if progressTick >= 0.12 then
		progressTick = 0
		local entries: { { userId: number, pct: number, isLocal: boolean } } = {}
		for _, pl in ipairs(Players:GetPlayers()) do
			local c = pl.Character
			local r = c and (c:FindFirstChild("HumanoidRootPart") :: BasePart?)
			local py = r and r.Position.Y or ParkourConfig.PROGRESS_MIN_Y
			local pct = math.clamp((py - ParkourConfig.PROGRESS_MIN_Y) / (ParkourConfig.PROGRESS_MAX_Y - ParkourConfig.PROGRESS_MIN_Y), 0, 1)
			table.insert(entries, {
				userId = pl.UserId,
				pct = pct,
				isLocal = (pl == player),
			})
		end
		ui.updateProgressPlayers(entries)
	end

	-- 10. Show/Hide Other Players (~4 Hz)
	otherVisTick += dt
	if otherVisTick >= 0.25 then
		otherVisTick = 0
		local targetTrans = st.showPlayers and 0 or 1
		for _, pl in ipairs(Players:GetPlayers()) do
			if pl ~= player and pl.Character then
				for _, desc in ipairs(pl.Character:GetDescendants()) do
					if desc:IsA("BasePart") or desc:IsA("Decal") then
						(desc :: any).LocalTransparencyModifier = targetTrans
					end
				end
			end
		end
	end
end)

-- Studio Test Verification Bridge (only created inside Roblox Studio playtests)
if game:GetService("RunService"):IsStudio() then
	local bridge = Instance.new("BindableFunction")
	bridge.Name = "ParkourTestBridge"
	bridge.OnInvoke = function(cmd: string, arg1: any, arg2: any)
		if cmd == "TogglePanel" then
			ui.togglePanel(arg1, arg2)
			return ui.isAnyPanelOpen()
		elseif cmd == "ClosePanels" then
			ui.closeAllPanels()
			return true
		elseif cmd == "ApplySettings" and type(arg1) == "table" then
			ui.applySettings(arg1)
			return ui.getSettings()
		elseif cmd == "PopBubble" then
			ui.popAvatarBubble(arg1 or player.UserId, arg2 or "Hello!")
			return true
		elseif cmd == "TriggerWrongWay" then
			ui.setWrongWay(arg1 == true)
			return true
		end
		return nil
	end
	bridge.Parent = player:WaitForChild("PlayerScripts")
end

