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
local offItemId = "netherite_sword"
local mainMesh: MeshPart? = nil
local offMesh: MeshPart? = nil
local mainCat = "Sword"
local offCat = "Sword"
local equipDropMain = 0
local equipDropOff = 0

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
	mp.Size = template.Size * 0.74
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

-- Exact Sword.webp framing transforms relative to Camera CFrame
local function getMainItemCF(cat: string, drawA: number, block: boolean, eatBob: number): CFrame
	if cat == "Sword" then
		if block then
			-- Iconic Minecraft 1.8 sword-block guard tilt
			return CFrame.new(0.62, -0.50, -1.42) * CFrame.Angles(math.rad(-26), math.rad(42), math.rad(34))
		end
		-- Bottom-right corner matching Sword.webp (FBX faces tip up-left at Y=0..20 deg)
		return CFrame.new(1.06, -0.78, -1.68) * CFrame.Angles(math.rad(-6), math.rad(16), math.rad(8))
	elseif cat == "Axe" or cat == "Tool" then
		return CFrame.new(1.02, -0.74, -1.62) * CFrame.Angles(math.rad(-6), math.rad(16), math.rad(8))
	elseif cat == "Shield" then
		if block then
			return CFrame.new(0.38, -0.34, -1.32) * CFrame.Angles(math.rad(-4), math.rad(8), math.rad(4))
		end
		return CFrame.new(0.96, -0.78, -1.62) * CFrame.Angles(math.rad(-4), math.rad(18), math.rad(6))
	elseif cat == "Bow" then
		local pullZ = drawA * 0.22
		local tremor = (drawA > 0.75) and math.sin(os.clock() * 48) * 0.008 or 0
		return CFrame.new(0.92 + tremor, -0.62 + tremor, -1.56 + pullZ) * CFrame.Angles(math.rad(-6 - drawA * 8), math.rad(16), math.rad(8))
	else
		return CFrame.new(0.88, -0.58 + eatBob, -1.66) * CFrame.Angles(math.rad(-4), math.rad(14), math.rad(2))
	end
end

local function getOffItemCF(cat: string, block: boolean): CFrame
	if cat == "Sword" then
		-- Bottom-left corner mirrored matching Sword.webp (tip up-right at Y=160..170 deg)
		return CFrame.new(-1.08, -0.78, -1.70) * CFrame.Angles(math.rad(-6), math.rad(164), math.rad(-8))
	elseif cat == "Axe" or cat == "Tool" then
		return CFrame.new(-1.04, -0.74, -1.64) * CFrame.Angles(math.rad(-6), math.rad(164), math.rad(-8))
	elseif cat == "Shield" then
		if block then
			return CFrame.new(-0.38, -0.34, -1.32) * CFrame.Angles(math.rad(-4), math.rad(172), math.rad(-4))
		end
		return CFrame.new(-0.98, -0.78, -1.62) * CFrame.Angles(math.rad(-4), math.rad(162), math.rad(-6))
	else
		return CFrame.new(-0.88, -0.58, -1.66) * CFrame.Angles(math.rad(-4), math.rad(166), math.rad(-2))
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
				swingCF = CFrame.new(-arc * 0.28, -arc * 0.12, -arc * 0.18)
					* CFrame.Angles(math.rad(-66 * snap), math.rad(28 * arc), math.rad(44 * arc))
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
			if mainMesh then
				local mainLocal = getMainItemCF(mainCat, bowDraw, isBlocking, eatBob)
				mainMesh.CFrame = cam.CFrame
					* commonMotion
					* CFrame.new(0, dropMainY, 0)
					* swingCF
					* mainLocal
			end
		end

		if offMesh and offMesh.Parent == vmModel then
			local offBlock = isBlocking and (offCat == "Shield" or mainCat ~= "Shield")
			local offLocal = getOffItemCF(offCat, offBlock and offCat == "Shield")
			offMesh.CFrame = cam.CFrame
				* commonMotion
				* CFrame.new(-swayPos.X * 0.25, dropOffY, 0)
				* offLocal
		end
	end)
end

return ViewmodelController
