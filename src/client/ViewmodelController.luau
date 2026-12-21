--!strict
-- Deproved 1K Dual-Hand First-Person Viewmodel Controller
-- Renders REAL Blender-imported 3D MeshParts from ReplicatedStorage.PvPItems
-- framed to match Sword.webp:
--   - Mainhand (bottom-right): Diamond Sword / Axe / Tool / Bow / Item sweeping up-and-left
--   - Offhand  (bottom-left):  Netherite Sword / Shield / Item mirrored sweeping up-and-right
--   - Empty slot fallback:     Clean blocky Minecraft right arm
-- Features: spring-damped mouse sway, figure-8 walk bob, jump/land dip, equip drop-raise,
-- snappy diagonal PvP slash swing (0.22s), RMB sword-block / shield guard / bow draw / eat bob.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PvPConfig = require(ReplicatedStorage:WaitForChild("PvPConfig"))
local ParkourToolBuilder = require(ReplicatedStorage:WaitForChild("ParkourToolBuilder"))
local PvPItemsFolder = ReplicatedStorage:FindFirstChild("PvPItems")

local ViewmodelController = {}

local player = Players.LocalPlayer
local vmModel = Instance.new("Model")
vmModel.Name = "ParkourDualHandViewmodel"

local function makeArmSegment(name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = vmModel
	return p
end

local DEFAULT_SKIN_COLOR = Color3.fromRGB(235, 196, 162)
local DEFAULT_SLEEVE_COLOR = Color3.fromRGB(28, 184, 186)

local rightForearm = makeArmSegment("RightArmBlock", Vector3.new(0.24, 0.24, 0.72), DEFAULT_SKIN_COLOR)
local rightSleeve = makeArmSegment("RightArmSleeve", Vector3.new(0.26, 0.26, 0.48), DEFAULT_SLEEVE_COLOR)

-- Fallback legacy cosmetic tool viewmodel (only when no PvP item occupies mainhand)
local vmCosmeticItem: Model? = nil
local vmCosmeticId = ""
local vmCosmeticKind = ""

-- Dual-hand Blender PvP MeshParts
local mainItemId = "diamond_sword"
local offItemId = ""
local mainMesh: MeshPart? = nil
local offMesh: MeshPart? = nil
local mainCat = "Sword"
local offCat = "Sword"
local equipDropMain = 0
local equipDropOff = 0

-- Exact verified Minecraft handheld.json v2 constants for the watertight Diamond Short Sword
-- Homothetic scale keeps vertices safely outside Roblox's 0.5-stud near clip plane while preserving identical perspective!
local DIAMOND_V2_K = 2.15
local DIAMOND_V2_MC_SCALE = 0.68 * DIAMOND_V2_K
local DIAMOND_V2_SIZE = Vector3.new(14 / 16, 14 / 16, 1 / 16) * DIAMOND_V2_MC_SCALE

local function clonePvPMesh(itemId: string?, tagName: string): (MeshPart?, string)
	if not itemId or itemId == "" then return nil, "" end
	local def = PvPConfig.ITEMS[itemId]
	if not def or not def.meshName then return nil, "" end
	if not PvPItemsFolder then
		PvPItemsFolder = ReplicatedStorage:FindFirstChild("PvPItems")
	end
	if not PvPItemsFolder then return nil, "" end
	local template = PvPItemsFolder:FindFirstChild(def.meshName)
	if not template or not template:IsA("MeshPart") then return nil, "" end

	local mp = template:Clone()
	mp.Name = tagName
	if itemId == "diamond_sword" then
		mp.Size = DIAMOND_V2_SIZE
	else
		mp.Size = template.Size * 0.85
	end
	mp.Anchored = true
	mp.CanCollide = false
	mp.CanQuery = false
	mp.CanTouch = false
	mp.CastShadow = false
	mp.Massless = true
	mp.LocalTransparencyModifier = 0
	mp.Parent = vmModel
	return mp, def.category
end

local function rebuildMainMesh()
	if mainMesh then
		mainMesh:Destroy()
		mainMesh = nil
	end
	mainCat = ""
	if mainItemId ~= "" then
		mainMesh, mainCat = clonePvPMesh(mainItemId, "VM_PvP_Mainhand")
	end
	equipDropMain = 1.0
end

local function rebuildOffMesh()
	if offMesh then
		offMesh:Destroy()
		offMesh = nil
	end
	offCat = ""
	if offItemId ~= "" then
		offMesh, offCat = clonePvPMesh(offItemId, "VM_PvP_Offhand")
	end
	equipDropOff = 1.0
end

function ViewmodelController.setPvPItems(newMainId: string?, newOffId: string?)
	local m = newMainId or ""
	local o = newOffId or ""
	if m ~= mainItemId then
		mainItemId = m
		rebuildMainMesh()
	end
	if o ~= offItemId then
		offItemId = o
		rebuildOffMesh()
	end
end

local isBlocking = false
local bowDraw = 0
local eatAlpha = 0
local isEating = false

function ViewmodelController.setBlocking(active: boolean)
	isBlocking = active
end

function ViewmodelController.setBowDraw(alpha: number)
	bowDraw = math.clamp(alpha, 0, 1)
end

function ViewmodelController.triggerUseAnim(kind: string)
	if kind == "Food" then
		isEating = true
		eatAlpha = 0
	end
end

local function syncColors(char: Model)
	local bodyColors = char:FindFirstChildOfClass("BodyColors")
	local skinCol = DEFAULT_SKIN_COLOR
	local rHand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
	if rHand and rHand:IsA("BasePart") then
		skinCol = rHand.Color
	elseif bodyColors then
		skinCol = bodyColors.RightArmColor3
	end
	local sleeveCol = DEFAULT_SLEEVE_COLOR
	local rUpper = char:FindFirstChild("RightUpperArm")
	if rUpper and rUpper:IsA("BasePart") and rUpper.Color ~= skinCol then
		sleeveCol = rUpper.Color
	end
	rightForearm.Color = skinCol
	rightSleeve.Color = sleeveCol
end

local function syncCosmeticTool(char: Model?)
	local tool = char and char:FindFirstChildOfClass("Tool") or nil
	local nextId = (tool and tool:GetAttribute("ItemId") :: string?) or ""
	if nextId == vmCosmeticId then return end
	if vmCosmeticItem then
		vmCosmeticItem:Destroy()
		vmCosmeticItem = nil
	end
	vmCosmeticId = nextId
	vmCosmeticKind = ""
	if nextId ~= "" then
		local built = ParkourToolBuilder.createViewmodelItem(nextId)
		if built then
			vmCosmeticKind = (built:GetAttribute("ItemKind") :: string?) or "Block"
			built.Parent = vmModel
			vmCosmeticItem = built
		end
	end
end

-- Spring state
local swayPos = Vector2.zero
local swayVel = Vector2.zero
local dipY = 0
local dipVel = 0
local walkPhase = 0
local swingAlpha = 0
local isSwinging = false
local wasGrounded = true

function ViewmodelController.triggerSwing()
	isSwinging = true
	swingAlpha = 0
end

function ViewmodelController.onLandImpact(impactSpeed: number)
	local mag = math.clamp(impactSpeed / 55, 0.15, 1.0)
	dipVel -= mag * 1.45
end

local cachedBodyParts: { BasePart } = {}
local bodyConns: { RBXScriptConnection } = {}
local lastCachedChar: Model? = nil

local function rebuildBodyPartCache(char: Model?)
	for _, c in ipairs(bodyConns) do
		c:Disconnect()
	end
	table.clear(bodyConns)
	table.clear(cachedBodyParts)
	lastCachedChar = char
	if not char then return end

	for _, desc in ipairs(char:GetDescendants()) do
		if desc:IsA("BasePart") then
			table.insert(cachedBodyParts, desc)
			desc.LocalTransparencyModifier = 1
		end
	end
	table.insert(bodyConns, char.DescendantAdded:Connect(function(desc)
		if desc:IsA("BasePart") then
			table.insert(cachedBodyParts, desc)
			desc.LocalTransparencyModifier = 1
		end
	end))
	table.insert(bodyConns, char.DescendantRemoving:Connect(function(desc)
		if desc:IsA("BasePart") then
			local idx = table.find(cachedBodyParts, desc)
			if idx then
				table.remove(cachedBodyParts, idx)
			end
		end
	end))
end

function ViewmodelController.syncCharacter(char: Model)
	if char ~= lastCachedChar then
		rebuildBodyPartCache(char)
	end
	syncColors(char)
	syncCosmeticTool(char)
end

-- Exact Sword.webp / Minecraft handheld.json right-hand framing
-- Diamond Short Sword v2 matches the exact verified Blender 5.2 first-person pose (with FOV + aspect compensation).
local function getMainItemCF(itemId: string, cat: string, drawA: number, block: boolean, eatBob: number, fovScale: number, aspectScale: number): CFrame
	if itemId == "diamond_sword" then
		local tileCF = CFrame.new(
			0.630625 * DIAMOND_V2_K * aspectScale,
			-0.320 * DIAMOND_V2_K,
			(-0.649375 * DIAMOND_V2_K) / fovScale
		)
			* CFrame.Angles(0, math.rad(-90), 0)
			* CFrame.Angles(0, 0, math.rad(25))
		if block then
			tileCF = tileCF * CFrame.new(-0.18, 0.16, -0.06) * CFrame.Angles(math.rad(-22), math.rad(38), math.rad(22))
		end
		return tileCF
			* CFrame.new(-0.0625 * DIAMOND_V2_MC_SCALE, -0.0625 * DIAMOND_V2_MC_SCALE, 0)
			* CFrame.Angles(0, math.rad(180), 0)
	elseif cat == "Sword" then
		if block then
			return CFrame.new(0.56, -0.46, -1.16) * CFrame.Angles(math.rad(-24), math.rad(46), math.rad(28))
		end
		return CFrame.new(1.06, -0.84, -1.22) * CFrame.Angles(0, math.rad(72), 0) * CFrame.Angles(0, 0, math.rad(-28))
	elseif cat == "Axe" or cat == "Tool" then
		return CFrame.new(1.04, -0.80, -1.22) * CFrame.Angles(0, math.rad(72), 0) * CFrame.Angles(0, 0, math.rad(-28))
	elseif cat == "Shield" then
		if block then
			return CFrame.new(0.36, -0.32, -1.28) * CFrame.Angles(math.rad(-4), math.rad(8), math.rad(4))
		end
		return CFrame.new(0.92, -0.76, -1.52) * CFrame.Angles(math.rad(-4), math.rad(16), math.rad(4))
	elseif cat == "Bow" then
		local pullZ = drawA * 0.22
		local tremor = (drawA > 0.75) and math.sin(os.clock() * 48) * 0.008 or 0
		return CFrame.new(0.78 + tremor, -0.52 + tremor, -1.30 + pullZ) * CFrame.Angles(0, math.rad(80), 0) * CFrame.Angles(0, 0, math.rad(-16 - drawA * 10))
	else
		return CFrame.new(0.82, -0.56 + eatBob, -1.48) * CFrame.Angles(0, math.rad(22), 0)
	end
end

local function getOffItemCF(itemId: string, cat: string, block: boolean, fovScale: number, aspectScale: number): CFrame
	if itemId == "diamond_sword" then
		local tileCF = CFrame.new(
			-0.630625 * DIAMOND_V2_K * aspectScale,
			-0.320 * DIAMOND_V2_K,
			(-0.649375 * DIAMOND_V2_K) / fovScale
		)
			* CFrame.Angles(0, math.rad(90), 0)
			* CFrame.Angles(0, 0, math.rad(-25))
		return tileCF
			* CFrame.new(0.0625 * DIAMOND_V2_MC_SCALE, -0.0625 * DIAMOND_V2_MC_SCALE, 0)
	elseif cat == "Sword" or cat == "Axe" or cat == "Tool" then
		-- Mirrored left-hand Minecraft handheld angle (only visible when player manually equips offhand via F / Inventory)
		return CFrame.new(-1.06, -0.84, -1.22) * CFrame.Angles(0, math.rad(108), 0) * CFrame.Angles(0, 0, math.rad(-28))
	elseif cat == "Shield" then
		if block then
			return CFrame.new(-0.36, -0.32, -1.28) * CFrame.Angles(math.rad(-4), math.rad(172), math.rad(-4))
		end
		return CFrame.new(-0.92, -0.76, -1.52) * CFrame.Angles(math.rad(-4), math.rad(164), math.rad(-4))
	else
		return CFrame.new(-0.82, -0.56, -1.48) * CFrame.Angles(0, math.rad(158), 0)
	end
end

function ViewmodelController.bind(isCursorFreeFn: () -> boolean)
	player.CameraMode = Enum.CameraMode.LockFirstPerson

	rebuildMainMesh()
	rebuildOffMesh()

	player.CharacterAdded:Connect(function(ch)
		rebuildBodyPartCache(ch)
	end)
	if player.Character then
		rebuildBodyPartCache(player.Character)
	end

	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not isCursorFreeFn() then
				ViewmodelController.triggerSwing()
			end
		end
	end)

	RunService:BindToRenderStep("ParkourFirstPersonHideBody", Enum.RenderPriority.Camera.Value + 8, function()
		local char = player.Character
		if not char then return end
		if char ~= lastCachedChar then
			rebuildBodyPartCache(char)
		end
		for _, part in ipairs(cachedBodyParts) do
			if part.LocalTransparencyModifier ~= 1 then
				part.LocalTransparencyModifier = 1
			end
		end
	end)

	RunService:BindToRenderStep("ParkourViewmodelStep", Enum.RenderPriority.Camera.Value + 10, function(dt: number)
		local cam = workspace.CurrentCamera
		local char = player.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local hrp = char and (char:FindFirstChild("HumanoidRootPart") :: BasePart?)
		if not cam or not char or not hum or hum.Health <= 0 then
			vmModel.Parent = nil
			return
		end
		if vmModel.Parent ~= cam then
			vmModel.Parent = cam
		end

		local clampedDt = math.min(dt, 0.05)

		-- Equip drop-and-raise ease (0.14s)
		equipDropMain = math.max(0, equipDropMain - clampedDt / 0.14)
		equipDropOff = math.max(0, equipDropOff - clampedDt / 0.14)
		local dropMainY = -equipDropMain * equipDropMain * 0.42
		local dropOffY = -equipDropOff * equipDropOff * 0.42

		-- Mouse sway spring
		local mDelta = isCursorFreeFn() and Vector2.zero or UserInputService:GetMouseDelta()
		local targetSway = Vector2.new(
			math.clamp(-mDelta.X * 0.0028, -0.055, 0.055),
			math.clamp(mDelta.Y * 0.0028, -0.055, 0.055)
		)
		local force = (targetSway - swayPos) * 190 - swayVel * 26
		swayVel += force * clampedDt
		swayPos += swayVel * clampedDt

		-- Figure-8 walk bob
		local vel = hrp and hrp.AssemblyLinearVelocity or Vector3.zero
		local hSpeed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		local isGrounded = hum.FloorMaterial ~= Enum.Material.Air
		local isClimbing = hum:GetState() == Enum.HumanoidStateType.Climbing

		if not wasGrounded and isGrounded and vel.Y < -6 then
			ViewmodelController.onLandImpact(math.abs(vel.Y))
		end
		wasGrounded = isGrounded

		local bobX, bobY, bobRoll = 0, 0, 0
		if isGrounded and hSpeed > 1.0 then
			local freq = math.clamp(hSpeed * 0.48, 7.0, 13.5)
			walkPhase += clampedDt * freq
			local amp = math.clamp(hSpeed / 22, 0.35, 1.0)
			bobX = math.cos(walkPhase) * 0.024 * amp
			bobY = -math.abs(math.sin(walkPhase)) * 0.028 * amp
			bobRoll = math.cos(walkPhase) * 0.032 * amp
		else
			walkPhase = 0
		end

		-- Jump/Fall/Land spring dip
		local targetDip = math.clamp(-vel.Y * 0.0022, -0.055, 0.045)
		local dipForce = (targetDip - dipY) * 160 - dipVel * 22
		dipVel += dipForce * clampedDt
		dipY += dipVel * clampedDt

		local climbPitch = 0
		if isClimbing and hrp then
			climbPitch = math.sin(hrp.Position.Y * 1.4) * 0.18
		end

		-- Snappy Minecraft PvP diagonal slash swing (0.22s)
		local swingCF = CFrame.new()
		if isSwinging then
			swingAlpha += clampedDt / 0.22
			if swingAlpha >= 1 then
				swingAlpha = 0
				isSwinging = false
			else
				local a = swingAlpha
				local arc = math.sin(a * math.pi)
				local snap = math.sin((a ^ 0.72) * math.pi)
				swingCF = CFrame.new(-arc * 0.34, -arc * 0.16, -arc * 0.14)
					* CFrame.Angles(math.rad(-58 * snap), math.rad(36 * arc), math.rad(32 * arc))
			end
		end

		-- Golden Apple eat bob
		local eatBob = 0
		if isEating then
			eatAlpha += clampedDt / 0.55
			if eatAlpha >= 1 then
				isEating = false
				eatAlpha = 0
			else
				eatBob = math.abs(math.sin(eatAlpha * math.pi * 5)) * 0.08 + 0.12 * math.sin(eatAlpha * math.pi)
			end
		end

		local commonMotion = CFrame.new(swayPos.X + bobX, swayPos.Y + bobY + dipY, 0)
			* CFrame.Angles(climbPitch, 0, bobRoll)

		local hasMainPvP = (mainMesh ~= nil and mainMesh.Parent == vmModel)
		local showBareArm = (not hasMainPvP)

		if showBareArm then
			rightForearm.LocalTransparencyModifier = 0
			rightSleeve.LocalTransparencyModifier = 0
			local armCF = cam.CFrame
				* commonMotion
				* CFrame.new(0.56, -0.46 + dropMainY, -0.84)
				* swingCF
				* CFrame.Angles(math.rad(16), math.rad(-14), math.rad(6))
			rightForearm.CFrame = armCF
			rightSleeve.CFrame = armCF * CFrame.new(0, 0, 0.46)
			if vmCosmeticItem and vmCosmeticItem.Parent == vmModel then
				if vmCosmeticKind == "Block" then
					vmCosmeticItem:PivotTo(armCF * CFrame.new(-0.04, 0.15, -0.26) * CFrame.Angles(math.rad(10), math.rad(30), 0))
				else
					vmCosmeticItem:PivotTo(armCF * CFrame.new(-0.02, 0.15, -0.22) * CFrame.Angles(math.rad(-20), math.rad(-10), math.rad(-8)))
				end
			end
		else
			rightForearm.LocalTransparencyModifier = 1
			rightSleeve.LocalTransparencyModifier = 1
			if vmCosmeticItem and vmCosmeticItem.Parent == vmModel then
				vmCosmeticItem:PivotTo(CFrame.new(0, -10000, 0))
			end
			local vp = cam.ViewportSize
			local aspectScale = math.clamp((vp.X / math.max(1, vp.Y)) / (1902 / 1079), 0.68, 1.0)
			local fovScale = math.tan(math.rad(cam.FieldOfView * 0.5)) / math.tan(math.rad(35.0))
			if mainMesh then
				local mainLocal = getMainItemCF(mainItemId, mainCat, bowDraw, isBlocking, eatBob, fovScale, aspectScale)
				mainMesh.CFrame = cam.CFrame
					* commonMotion
					* CFrame.new(0, dropMainY, 0)
					* swingCF
					* mainLocal
			end
		end

		if offMesh and offMesh.Parent == vmModel then
			local vp = cam.ViewportSize
			local aspectScale = math.clamp((vp.X / math.max(1, vp.Y)) / (1902 / 1079), 0.68, 1.0)
			local fovScale = math.tan(math.rad(cam.FieldOfView * 0.5)) / math.tan(math.rad(35.0))
			local offBlock = isBlocking and (offCat == "Shield" or mainCat ~= "Shield")
			local offLocal = getOffItemCF(offItemId, offCat, offBlock and offCat == "Shield", fovScale, aspectScale)
			offMesh.CFrame = cam.CFrame
				* commonMotion
				* CFrame.new(-swayPos.X * 0.25, dropOffY, 0)
				* offLocal
		end
	end)
end

return ViewmodelController
