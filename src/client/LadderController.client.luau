--!strict
-- Deterministic Minecraft-Style VoxelLadder Controller (Client-Side)
-- Uses PlatformStand + LinearVelocity + upright yaw lock so Humanoid ground-snap never fights climbing,
-- locking climb speed to 8.5 studs/sec and smoothly mantling over the top edge.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local ParkourConfig = require(ReplicatedStorage:WaitForChild("ParkourConfig"))

local player = Players.LocalPlayer
local BLOCK_SIZE = ParkourConfig.BLOCK_STUDS or 3.5

local CLIMB_UP_SPEED = 8.5
local CLIMB_DOWN_SPEED = -7.5
local MAX_WALL_DIST = 2.65
local MAX_LATERAL_OFFSET = 2.15
local MANTLE_TRIGGER_OFFSET = 0.4 * BLOCK_SIZE
local MANTLE_DURATION = 0.16

local ladders: { BasePart } = {}

local function refreshLadders()
	table.clear(ladders)
	for _, inst in ipairs(CollectionService:GetTagged("VoxelLadder")) do
		if inst:IsA("BasePart") then
			table.insert(ladders, inst)
		end
	end
end

refreshLadders()
CollectionService:GetInstanceAddedSignal("VoxelLadder"):Connect(function(inst)
	if inst:IsA("BasePart") then
		table.insert(ladders, inst)
	end
end)
CollectionService:GetInstanceRemovedSignal("VoxelLadder"):Connect(function(inst)
	local idx = table.find(ladders, inst :: BasePart)
	if idx then
		table.remove(ladders, idx)
	end
end)

local function getLadderNormal(lad: BasePart): Vector3
	local nAttr = lad:GetAttribute("ClimbNormal")
	if typeof(nAttr) == "Vector3" and nAttr.Magnitude > 0.1 then
		return nAttr.Unit
	end
	local wx = (lad:GetAttribute("WallNormalX") :: number?) or 0
	local wz = (lad:GetAttribute("WallNormalZ") :: number?) or 0
	if wx ~= 0 or wz ~= 0 then
		return Vector3.new(wx, 0, wz).Unit
	end
	return Vector3.new(0, 0, 1)
end

local activeLadder: BasePart? = nil
local isMantling = false
local mantleT = 0
local mantleStartPos = Vector3.zero
local mantleEndPos = Vector3.zero
local climbCooldownUntil = 0

local currentChar: Model? = nil
local currentHum: Humanoid? = nil
local currentHrp: BasePart? = nil
local climbAttachment: Attachment? = nil
local climbLinearVel: LinearVelocity? = nil

local function ensureVelocityMover(hrp: BasePart): LinearVelocity
	if climbLinearVel and climbLinearVel.Parent == hrp then
		return climbLinearVel
	end
	if climbLinearVel then climbLinearVel:Destroy() end
	if climbAttachment then climbAttachment:Destroy() end

	local att = Instance.new("Attachment")
	att.Name = "VoxelClimbAttachment"
	att.Parent = hrp
	climbAttachment = att

	local lv = Instance.new("LinearVelocity")
	lv.Name = "VoxelClimbVelocity"
	lv.Attachment0 = att
	lv.RelativeTo = Enum.ActuatorRelativeTo.World
	lv.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
	lv.MaxForce = 60000
	lv.Enabled = false
	lv.VectorVelocity = Vector3.zero
	lv.Parent = hrp
	climbLinearVel = lv
	return lv
end

local function setVelocityMoverEnabled(enabled: boolean, vel: Vector3)
	if climbLinearVel and climbLinearVel.Parent then
		climbLinearVel.Enabled = enabled
		if enabled then
			climbLinearVel.VectorVelocity = vel
		else
			climbLinearVel.VectorVelocity = Vector3.zero
		end
	end
end

local function bindCharacter(char: Model)
	currentChar = char
	local hum = char:WaitForChild("Humanoid") :: Humanoid
	local hrp = char:WaitForChild("HumanoidRootPart") :: BasePart
	currentHum = hum
	currentHrp = hrp
	activeLadder = nil
	isMantling = false
	climbCooldownUntil = 0
	ensureVelocityMover(hrp)
	pcall(function()
		hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	end)
	player:SetAttribute("IsVoxelClimbing", false)
	player:SetAttribute("VoxelClimbVelY", 0)
end

if player.Character then
	task.spawn(bindCharacter, player.Character)
end
player.CharacterAdded:Connect(bindCharacter)

local function getClimbAxes(): (number, boolean, boolean)
	local autoIn = player:GetAttribute("AutoTestClimbInput")
	if typeof(autoIn) == "number" and autoIn ~= 0 then
		return math.clamp(autoIn, -1, 1), false, false
	end

	local fwd = 0
	if UserInputService:IsKeyDown(Enum.KeyCode.W) or UserInputService:IsKeyDown(Enum.KeyCode.Up) then
		fwd += 1
	end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) or UserInputService:IsKeyDown(Enum.KeyCode.Down) then
		fwd -= 1
	end

	if fwd == 0 and currentHum and currentHum.MoveDirection.Magnitude > 0.15 and workspace.CurrentCamera then
		local camLookXZ = Vector3.new(workspace.CurrentCamera.CFrame.LookVector.X, 0, workspace.CurrentCamera.CFrame.LookVector.Z)
		if camLookXZ.Magnitude > 0.01 then
			local d = currentHum.MoveDirection:Dot(camLookXZ.Unit)
			if d > 0.35 then
				fwd = 1
			elseif d < -0.35 then
				fwd = -1
			end
		end
	end

	local holdingShift = UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
	local jumpHeld = UserInputService:IsKeyDown(Enum.KeyCode.Space)
	return fwd, holdingShift, jumpHeld
end

local function findBestLadder(hrpPos: Vector3, footY: number): (BasePart?, Vector3, number, number)
	local best: BasePart? = nil
	local bestDist = math.huge
	local bestNormal = Vector3.new(0, 0, 1)
	local bestBottomY = 0
	local bestTopY = 0

	for _, lad in ipairs(ladders) do
		local normal = getLadderNormal(lad)
		local bottomY = (lad:GetAttribute("LadderBottomY") :: number?) or (lad.Position.Y - lad.Size.Y * 0.5)
		local topY = (lad:GetAttribute("LadderTopY") :: number?) or (lad.Position.Y + lad.Size.Y * 0.5)

		if footY >= (bottomY - 1.6) and footY <= (topY - 0.15) then
			local delta = hrpPos - lad.Position
			local distOut = delta.X * normal.X + delta.Z * normal.Z
			local tangent = Vector3.new(-normal.Z, 0, normal.X)
			local distLat = math.abs(delta.X * tangent.X + delta.Z * tangent.Z)

			if distOut >= -0.35 and distOut <= MAX_WALL_DIST and distLat <= MAX_LATERAL_OFFSET then
				local score = math.abs(distOut - 1.2) + distLat * 0.5
				if score < bestDist then
					bestDist = score
					best = lad
					bestNormal = normal
					bestBottomY = bottomY
					bestTopY = topY
				end
			end
		end
	end

	return best, bestNormal, bestBottomY, bestTopY
end

local function detachLadder(cooldown: number)
	activeLadder = nil
	isMantling = false
	climbCooldownUntil = os.clock() + cooldown
	setVelocityMoverEnabled(false, Vector3.zero)
	player:SetAttribute("IsVoxelClimbing", false)
	player:SetAttribute("VoxelClimbVelY", 0)
	if currentHum then
		currentHum.PlatformStand = false
	end
end

RunService.Heartbeat:Connect(function(dt: number)
	local char = currentChar
	local hum = currentHum
	local hrp = currentHrp
	if not char or not char.Parent or not hum or not hrp or hum.Health <= 0 then
		return
	end

	local footOffset = hum.HipHeight + hrp.Size.Y * 0.5
	local now = os.clock()

	if isMantling then
		setVelocityMoverEnabled(false, Vector3.zero)
		hum.PlatformStand = true
		mantleT += dt / MANTLE_DURATION
		local alpha = math.clamp(mantleT, 0, 1)
		local ease = 1 - (1 - alpha) ^ 3
		local pos = mantleStartPos:Lerp(mantleEndPos, ease)
		local _, yaw, _ = hrp.CFrame:ToOrientation()
		hrp.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
		hrp.AssemblyLinearVelocity = Vector3.zero
		if alpha >= 1 then
			isMantling = false
			activeLadder = nil
			climbCooldownUntil = now + 0.35
			player:SetAttribute("IsVoxelClimbing", false)
			player:SetAttribute("VoxelClimbVelY", 0)
			hum.PlatformStand = false
			hum:ChangeState(Enum.HumanoidStateType.Running)
		end
		return
	end

	if now < climbCooldownUntil then
		return
	end

	local hrpPos = hrp.Position
	local footY = hrpPos.Y - footOffset
	local fwdInput, holdingShift, jumpHeld = getClimbAxes()

	local cand, normal = findBestLadder(hrpPos, footY)

	if not activeLadder then
		local autoTestActive = (typeof(player:GetAttribute("AutoTestClimbInput")) == "number" and (player:GetAttribute("AutoTestClimbInput") :: number) > 0)
		if cand and (fwdInput > 0 or autoTestActive) then
			local wantsWall = autoTestActive
			if not wantsWall and workspace.CurrentCamera then
				local camLook = workspace.CurrentCamera.CFrame.LookVector
				local camFlat = Vector3.new(camLook.X, 0, camLook.Z)
				if camFlat.Magnitude > 0.01 and camFlat.Unit:Dot(-normal) > 0.2 then
					wantsWall = true
				end
			end
			if not wantsWall and hum.MoveDirection.Magnitude > 0.1 and hum.MoveDirection:Dot(-normal) > 0.2 then
				wantsWall = true
			end

			if wantsWall then
				activeLadder = cand
				player:SetAttribute("IsVoxelClimbing", true)
				-- Lift 0.35 studs immediately off floor so ground friction cannot snag frame 1
				local _, yaw, _ = hrp.CFrame:ToOrientation()
				hrp.CFrame = CFrame.new(hrpPos + Vector3.new(0, 0.35, 0)) * CFrame.Angles(0, yaw, 0)
				hum.PlatformStand = true
			end
		end
	end

	if not activeLadder then
		if player:GetAttribute("IsVoxelClimbing") then
			player:SetAttribute("IsVoxelClimbing", false)
			player:SetAttribute("VoxelClimbVelY", 0)
			setVelocityMoverEnabled(false, Vector3.zero)
			hum.PlatformStand = false
		end
		return
	end

	local actNormal = getLadderNormal(activeLadder)
	local actBottomY = (activeLadder:GetAttribute("LadderBottomY") :: number?) or (activeLadder.Position.Y - activeLadder.Size.Y * 0.5)
	local actTopY = (activeLadder:GetAttribute("LadderTopY") :: number?) or (activeLadder.Position.Y + activeLadder.Size.Y * 0.5)

	local rel = hrpPos - activeLadder.Position
	local distOut = rel.X * actNormal.X + rel.Z * actNormal.Z
	local tangent = Vector3.new(-actNormal.Z, 0, actNormal.X)
	local distLat = math.abs(rel.X * tangent.X + rel.Z * tangent.Z)

	if distOut > MAX_WALL_DIST + 0.6 or distLat > MAX_LATERAL_OFFSET + 0.4 or footY < actBottomY - 2.0 then
		detachLadder(0.18)
		return
	end

	local autoTestActive = (typeof(player:GetAttribute("AutoTestClimbInput")) == "number" and (player:GetAttribute("AutoTestClimbInput") :: number) > 0)
	if not autoTestActive and jumpHeld then
		detachLadder(0.30)
		hrp.AssemblyLinearVelocity = actNormal * 8 + Vector3.new(0, 22, 0)
		return
	end
	if not autoTestActive and fwdInput < -0.1 and footY <= actBottomY + 0.45 then
		detachLadder(0.25)
		hrp.AssemblyLinearVelocity = actNormal * 6
		return
	end

	local climbVelY = 0
	if holdingShift and not autoTestActive then
		climbVelY = 0
	elseif fwdInput > 0.1 then
		climbVelY = CLIMB_UP_SPEED
	elseif fwdInput < -0.1 then
		climbVelY = CLIMB_DOWN_SPEED
	end

	if climbVelY > 0 and footY >= (actTopY - MANTLE_TRIGGER_OFFSET) then
		local targetXZ = Vector3.new(
			activeLadder.Position.X - actNormal.X * (0.35 * BLOCK_SIZE),
			0,
			activeLadder.Position.Z - actNormal.Z * (0.35 * BLOCK_SIZE)
		)
		local targetY = actTopY + footOffset + 0.15
		local rayParams = RaycastParams.new()
		rayParams.FilterType = Enum.RaycastFilterType.Exclude
		rayParams.FilterDescendantsInstances = { char, activeLadder }
		local floorCheck = workspace:Raycast(Vector3.new(targetXZ.X, actTopY + 2.5, targetXZ.Z), Vector3.new(0, -4.0, 0), rayParams)
		if floorCheck and floorCheck.Position.Y >= actTopY - 0.5 then
			targetY = floorCheck.Position.Y + footOffset + 0.08
		end

		isMantling = true
		mantleT = 0
		mantleStartPos = hrpPos
		mantleEndPos = Vector3.new(targetXZ.X, targetY, targetXZ.Z)
		setVelocityMoverEnabled(false, Vector3.zero)
		hrp.AssemblyLinearVelocity = Vector3.zero
		player:SetAttribute("VoxelClimbVelY", CLIMB_UP_SPEED)
		return
	end

	-- Keep upright yaw and lock velocity deterministically to 8.5 studs/sec
	hum.PlatformStand = true
	player:SetAttribute("IsVoxelClimbing", true)
	player:SetAttribute("VoxelClimbVelY", climbVelY)

	local targetClimbXZ = Vector3.new(
		activeLadder.Position.X + actNormal.X * 1.45,
		hrpPos.Y,
		activeLadder.Position.Z + actNormal.Z * 1.45
	)
	local pullX = math.clamp((targetClimbXZ.X - hrpPos.X) * 12, -16, 16)
	local pullZ = math.clamp((targetClimbXZ.Z - hrpPos.Z) * 12, -16, 16)

	-- Zero rotational angular velocity and keep character upright
	local _, yaw, _ = hrp.CFrame:ToOrientation()
	hrp.CFrame = CFrame.new(hrpPos) * CFrame.Angles(0, yaw, 0)
	hrp.AssemblyAngularVelocity = Vector3.zero

	ensureVelocityMover(hrp)
	setVelocityMoverEnabled(true, Vector3.new(pullX, climbVelY, pullZ))
end)
