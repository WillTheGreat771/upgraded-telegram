--!strict
-- Classic Minecraft Single Right-Arm Blocky First-Person Viewmodel
-- Features: LockFirstPerson camera lock, spring-damped mouse sway, figure-8 walk bobbing,
-- jump/fall/land dip, climb motion, and crisp LMB swing/place arc.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ParkourToolBuilder = require(ReplicatedStorage:WaitForChild("ParkourToolBuilder"))

local ViewmodelController = {}

local player = Players.LocalPlayer
local vmModel = Instance.new("Model")
vmModel.Name = "ParkourSingleArmViewmodel"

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

local vmItem: Model? = nil
local vmItemId = ""
local vmItemKind = ""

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

local function syncTool(char: Model?)
	local tool = char and char:FindFirstChildOfClass("Tool") or nil
	local nextId = (tool and tool:GetAttribute("ItemId") :: string?) or ""
	if nextId == vmItemId then return end
	if vmItem then
		vmItem:Destroy()
		vmItem = nil
	end
	vmItemId = nextId
	vmItemKind = ""
	if nextId ~= "" then
		local built = ParkourToolBuilder.createViewmodelItem(nextId)
		if built then
			vmItemKind = (built:GetAttribute("ItemKind") :: string?) or "Block"
			built.Parent = vmModel
			vmItem = built
		end
	end
end

-- Spring state for mouse sway & landing dip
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
	syncTool(char)
end

function ViewmodelController.bind(isCursorFreeFn: () -> boolean)
	-- Enforce LockFirstPerson
	player.CameraMode = Enum.CameraMode.LockFirstPerson

	player.CharacterAdded:Connect(function(ch)
		rebuildBodyPartCache(ch)
	end)
	if player.Character then
		rebuildBodyPartCache(player.Character)
	end

	-- Trigger snappy Minecraft LMB swing when cursor locked
	UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
		if gameProcessed then return end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			if not isCursorFreeFn() then
				ViewmodelController.triggerSwing()
			end
		end
	end)

	-- Hide ALL cached third-person body parts locally without per-frame GetDescendants allocation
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

	-- Single Right-Arm Viewmodel RenderStep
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

		-- 1. Critically damped spring for mouse sway
		local mDelta = isCursorFreeFn() and Vector2.zero or UserInputService:GetMouseDelta()
		local targetSway = Vector2.new(
			math.clamp(-mDelta.X * 0.0028, -0.055, 0.055),
			math.clamp(mDelta.Y * 0.0028, -0.055, 0.055)
		)
		local stiffness = 190
		local damping = 26
		local force = (targetSway - swayPos) * stiffness - swayVel * damping
		swayVel += force * clampedDt
		swayPos += swayVel * clampedDt

		-- 2. Grounded Minecraft figure-8 walk/sprint bobbing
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
			bobX = math.cos(walkPhase) * 0.026 * amp
			bobY = -math.abs(math.sin(walkPhase)) * 0.032 * amp
			bobRoll = math.cos(walkPhase) * 0.035 * amp
		else
			walkPhase = 0
		end

		-- 3. Jump / Fall / Land spring dip
		local targetDip = math.clamp(-vel.Y * 0.0022, -0.055, 0.045)
		local dipForce = (targetDip - dipY) * 160 - dipVel * 22
		dipVel += dipForce * clampedDt
		dipY += dipVel * clampedDt

		-- 4. Climb subtle vertical cadence
		local climbPitch = 0
		if isClimbing and hrp then
			climbPitch = math.sin(hrp.Position.Y * 1.4) * 0.22
		end

		-- 5. Crisp Minecraft LMB swing arc
		local swingPitch, swingYaw, swingRoll, swingOffset = 0, 0, 0, Vector3.zero
		if isSwinging then
			swingAlpha += clampedDt / 0.23
			if swingAlpha >= 1 then
				swingAlpha = 0
				isSwinging = false
			else
				local arc = math.sin(swingAlpha * math.pi)
				local snap = math.sin(swingAlpha * swingAlpha * math.pi)
				swingPitch = -snap * 0.95
				swingYaw = arc * 0.45
				swingRoll = arc * 0.32
				swingOffset = Vector3.new(-arc * 0.14, -arc * 0.06, -arc * 0.12)
			end
		end

		-- Final camera-relative right-arm CFrame (bottom-right framing, ~20% screen footprint)
		local baseOffset = CFrame.new(
			0.56 + swayPos.X + bobX + swingOffset.X,
			-0.46 + swayPos.Y + bobY + dipY + swingOffset.Y,
			-0.84 + swingOffset.Z
		)
		local baseAngles = CFrame.Angles(
			math.rad(16) + climbPitch + swingPitch,
			math.rad(-14) + swingYaw,
			math.rad(6) + bobRoll + swingRoll
		)
		local armCF = cam.CFrame * baseOffset * baseAngles

		rightForearm.CFrame = armCF
		rightSleeve.CFrame = armCF * CFrame.new(0, 0, 0.46)

		if vmItem and vmItem.Parent == vmModel then
			if vmItemKind == "Block" then
				vmItem:PivotTo(armCF * CFrame.new(-0.04, 0.15, -0.26) * CFrame.Angles(math.rad(10), math.rad(30), 0))
			else
				vmItem:PivotTo(armCF * CFrame.new(-0.02, 0.15, -0.22) * CFrame.Angles(math.rad(-20), math.rad(-10), math.rad(-8)))
			end
		end
	end)
end

return ViewmodelController